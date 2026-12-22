// ═══════════════════════════════════════════════════════════════════════════
//  Erzurum Kampüs — sunucu tarafı (Cloud Functions, 2. nesil)
//
//  1. Bildirimler: uygulama bildirimi kendisi göndermez; Firestore'a yazılan
//     olaya bakarak burada gönderilir. OneSignal anahtarı Secret Manager'da.
//  2. Ders notları: sayaçlar, puanlar, alıcıya erişim, arama anahtarları ve
//     silinen notun dosyaları burada yönetilir. Uygulama yalnızca niyetini
//     yazar; kurallar bu alanlara istemcinin dokunmasına izin vermez.
//  3. İlan fotoğrafları: akış kartı için hafif sürümler (kucuk_resim.js).
//  4. E-posta doğrulama kodları: kayıt doğrulaması ve şifre yenileme
//     (dogrulama_kodu.js). Kod e-postası erzurumkampus@gmail.com'dan gider.
//  5. İletişim gizliliği: eski sürümle açılan hesabın e-posta ve telefonu
//     herkese açık profil belgesinden ayrılır (iletisim.js).
//
//  Yayınlamak:  firebase deploy --only functions:bildirimler
//  Kayıtlar:    firebase functions:log
// ═══════════════════════════════════════════════════════════════════════════

import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue, AggregateField } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { defineSecret } from 'firebase-functions/params';

import {
  sohbetBildirimi, notTalebiKarsilandi, notaTalepGeldi, notTalebiOnaylandi,
  notTalebiReddedildi,
} from './bildirim.js';
import {
  aramaAnahtarlari, ayniListe, yuvarla, saticiPuani, uyusmazlikOzeti,
  erisimIcerigi, talepGecisi, talepOzeti,
} from './notlar.js';
import { gonder } from './onesignal.js';
import { kucukPlani, kucukUret, ayniHarita } from './kucuk_resim.js';
import * as kodlar from './dogrulama_kodu.js';
import { tasinacaklar } from './iletisim.js';

initializeApp();
const db = getFirestore();

// Firestore eur3 (Avrupa) bölgesinde; fonksiyonlar da Avrupa'da çalışır.
// maxInstances maliyeti sınırlar; bu ölçekte ücretsiz kotanın içinde kalır.
setGlobalOptions({
  region: 'europe-west1',
  memory: '256MiB',
  timeoutSeconds: 60,
  maxInstances: 10,
});

const ONESIGNAL_ANAHTARI = defineSecret('ONESIGNAL_REST_API_KEY');

async function kullanici(uid) {
  if (!uid) return null;
  const belge = await db.doc(`users/${uid}`).get();
  return belge.exists ? belge.data() : null;
}

async function gerekirseGonder(govde) {
  // trim: anahtar yenilenirken dosyanın sonuna satır sonu kaçarsa bozulmasın.
  if (govde) await gonder(govde, ONESIGNAL_ANAHTARI.value().trim());
}

/** Yalnızca değişen alanları yazar (gereksiz yazma ve tetikleme olmasın). */
async function farkliysaGuncelle(ref, mevcut, yeni) {
  const fark = {};
  for (const [k, v] of Object.entries(yeni)) {
    if (mevcut?.[k] !== v) fark[k] = v;
  }
  if (Object.keys(fark).length) await ref.update(fark);
}

async function say(sorgu) {
  return (await sorgu.count().get()).data().count;
}

// ── Yeni hesap: e-posta ve telefon herkese açık belgede kalmasın ─────────────
// Yeni sürüm bunları oraya hiç yazmaz; bu, güncellenmemiş uygulamadan açılan
// hesaplar içindir. Hesap başına bir kez çalışır.
export const iletisimiAyir = onDocumentCreated(
  { document: 'users/{uid}' },
  async (olay) => {
    const tasinacak = tasinacaklar(olay.data?.data());
    if (!tasinacak) return;
    const ref = olay.data.ref;
    const toplu = db.batch();
    toplu.set(ref.collection('ozel').doc('iletisim'), tasinacak.ozel, { merge: true });
    toplu.update(ref, Object.fromEntries(
      tasinacak.silinecek.map((alan) => [alan, FieldValue.delete()])));
    try {
      await toplu.commit();
    } catch (e) {
      if (e.code !== 5) throw e; // hesap bu arada silindi: ikisi de yazılmaz
    }
  },
);

// ── Yeni sohbet mesajı (kayıp eşya kartı dahil) ──────────────────────────────
export const sohbetMesajiBildirimi = onDocumentCreated(
  { document: 'chats/{sohbetId}/messages/{mesajId}', secrets: [ONESIGNAL_ANAHTARI] },
  async (olay) => {
    const mesaj = olay.data?.data();
    // Eski sürümlerin mesajları: bildirimi gönderen kendisi; okuma yapmadan çık.
    if (!mesaj || mesaj.sunucuBildirimi !== true) return;
    const [gonderen, alici] = await Promise.all([
      kullanici(mesaj.senderId),
      kullanici(mesaj.receiverId),
    ]);
    await gerekirseGonder(sohbetBildirimi({
      sohbetId: olay.params.sohbetId,
      mesajId: olay.params.mesajId,
      mesaj, gonderen, alici,
    }));
  },
);

// ── Ders notu isteği karşılandı ──────────────────────────────────────────────
export const notTalebiBildirimi = onDocumentUpdated(
  { document: 'noteRequests/{talepId}', secrets: [ONESIGNAL_ANAHTARI] },
  async (olay) => {
    const once = olay.data?.before.data();
    const sonra = olay.data?.after.data();
    if (!sonra || sonra.durum !== 'karsilandi' || once?.durum === 'karsilandi') return;
    if (sonra.sunucuBildirimi !== true) return;
    await gerekirseGonder(notTalebiKarsilandi({
      talepId: olay.params.talepId,
      once, sonra,
      talepEden: await kullanici(sonra.userId),
    }));
  },
);

// ═══════════════════════════════════════════════════════════════════════════
//  DERS NOTLARI
// ═══════════════════════════════════════════════════════════════════════════

// ── Not yazıldı: arama anahtarları / silindiyse temizlik ─────────────────────
export const notGuncellendi = onDocumentWritten(
  { document: 'notes/{notId}' },
  async (olay) => {
    const { notId } = olay.params;
    const once = olay.data?.before.exists ? olay.data.before.data() : null;
    const sonra = olay.data?.after.exists ? olay.data.after.data() : null;

    if (!sonra) {
      if (once) await notuTemizle(notId, once);
      return;
    }
    const anahtarlar = aramaAnahtarlari(sonra);
    if (!ayniListe(anahtarlar, sonra.aramaAnahtarlari)) {
      await olay.data.after.ref.update({ aramaAnahtarlari: anahtarlar });
    }
  },
);

/**
 * Silinen notun dosyaları ve alt kayıtları. Hesap silme 30 gün bekletmesi
 * sürüyorsa (silinenHesaplar/{uid}) hiçbir şeye dokunulmaz: hesap geri
 * gelirse not da dosyalarıyla geri gelebilmeli.
 */
async function notuTemizle(notId, not) {
  const sahip = not.userId;
  if (!sahip) return;
  if ((await db.doc(`silinenHesaplar/${sahip}`).get()).exists) {
    logger.info('Not hesap silme arşivinde; dosyalar korunuyor', { notId });
    return;
  }

  const notRef = db.doc(`notes/${notId}`);
  const talepler = await notRef.collection('talepler').select().get();
  const yazici = db.bulkWriter();
  for (const t of talepler.docs) {
    yazici.delete(db.doc(`users/${t.id}/notTaleplerim/${notId}`));
    yazici.delete(db.doc(`users/${t.id}/erisimNotlari/${notId}`));
  }
  yazici.delete(db.doc(`users/${sahip}/notePdfs/${notId}`));
  await yazici.close();

  await db.recursiveDelete(notRef);
  try {
    await getStorage().bucket().deleteFiles({ prefix: `notes/${sahip}/${notId}/` });
  } catch (e) {
    logger.error('Not dosyaları silinemedi', { notId, hata: String(e) });
  }
  logger.info('Silinen notun kayıtları ve dosyaları temizlendi', { notId, talep: talepler.size });
}

// ── Beğeni: sayaç beğeni belgelerinden sayılır ───────────────────────────────
export const notBegenisiDegisti = onDocumentWritten(
  { document: 'notes/{notId}/likes/{uid}' },
  async (olay) => {
    if (olay.data?.before.exists === olay.data?.after.exists) return;
    const notRef = db.doc(`notes/${olay.params.notId}`);
    const not = await notRef.get();
    if (!not.exists) return;
    const begeni = await say(notRef.collection('likes'));
    await farkliysaGuncelle(notRef, not.data(), { begeniSayisi: begeni });
  },
);

// ── Satış talebi: sayaç, erişim, alıcının listesi, bildirim ──────────────────
export const notTalebiDegisti = onDocumentWritten(
  { document: 'notes/{notId}/talepler/{aliciUid}', secrets: [ONESIGNAL_ANAHTARI] },
  async (olay) => {
    const { notId, aliciUid } = olay.params;
    const once = olay.data?.before.exists ? olay.data.before.data() : null;
    const sonra = olay.data?.after.exists ? olay.data.after.data() : null;
    const gecis = talepGecisi(once, sonra);

    const notRef = db.doc(`notes/${notId}`);
    const notBelgesi = await notRef.get();
    if (!notBelgesi.exists) return;
    const not = notBelgesi.data();

    // 1. Alıcıya erişim ver / geri al
    if (gecis.erisimVer) {
      const [ozel, saticiKopyasi] = await Promise.all([
        notRef.collection('private').doc('dosya').get(),
        db.doc(`users/${not.userId}/notePdfs/${notId}`).get(),
      ]);
      const icerik = erisimIcerigi(ozel.data(), saticiKopyasi.data());
      const toplu = db.batch();
      toplu.set(notRef.collection('onaylananlar').doc(aliciUid),
        { ...icerik, ts: FieldValue.serverTimestamp() }, { merge: true });
      toplu.set(db.doc(`users/${aliciUid}/erisimNotlari/${notId}`),
        { ts: FieldValue.serverTimestamp() }, { merge: true });
      await toplu.commit();
    } else if (gecis.erisimiGeriAl) {
      const toplu = db.batch();
      toplu.delete(notRef.collection('onaylananlar').doc(aliciUid));
      toplu.delete(db.doc(`users/${aliciUid}/erisimNotlari/${notId}`));
      await toplu.commit();
    }

    // 2. Sayaçlar: bekleyen talep ve satış sayısı (her seferinde baştan sayılır)
    const [bekleyen, satis] = await Promise.all([
      say(notRef.collection('talepler').where('durum', '==', 'bekliyor')),
      say(notRef.collection('onaylananlar')),
    ]);
    await farkliysaGuncelle(notRef, not, { talepSayisi: bekleyen, satisSayisi: satis });

    // 3. Alıcının "Taleplerim" listesi
    const ozetRef = db.doc(`users/${aliciUid}/notTaleplerim/${notId}`);
    if (sonra) {
      await ozetRef.set({ ...talepOzeti(not, sonra, notId), guncelleme: FieldValue.serverTimestamp() });
    } else {
      await ozetRef.delete();
    }

    // 4. Bildirim
    if (!gecis.degisti || !sonra) return;
    if (sonra.durum === 'bekliyor') {
      await gerekirseGonder(notaTalepGeldi({
        notId, aliciUid, once, sonra, not, satici: await kullanici(not.userId),
      }));
    } else if (sonra.durum === 'onaylandi') {
      await gerekirseGonder(notTalebiOnaylandi({
        notId, aliciUid, once, sonra, not, alici: await kullanici(aliciUid),
      }));
    } else if (sonra.durum === 'reddedildi') {
      await gerekirseGonder(notTalebiReddedildi({
        notId, aliciUid, once, sonra, not, alici: await kullanici(aliciUid),
      }));
    }
  },
);

// ── Değerlendirme: notun ve satıcının puanı baştan hesaplanır ────────────────
export const notDegerlendirildi = onDocumentWritten(
  { document: 'notes/{notId}/degerlendirmeler/{uid}' },
  async (olay) => {
    if (olay.data?.before.exists && olay.data?.after.exists) return; // içerik düzeltmesi
    const notRef = db.doc(`notes/${olay.params.notId}`);
    const not = await notRef.get();
    if (!not.exists) return;

    const ozet = (await notRef.collection('degerlendirmeler')
      .aggregate({ sayi: AggregateField.count(), ort: AggregateField.average('yildiz') })
      .get()).data();
    await farkliysaGuncelle(notRef, not.data(), {
      degerlendirmeSayisi: ozet.sayi,
      degerlendirmeOrt: yuvarla(ozet.ort ?? 0),
    });
    await saticiPuaniniGuncelle(not.data().userId);
  },
);

async function saticiPuaniniGuncelle(saticiUid) {
  if (!saticiUid) return;
  const saticiRef = db.doc(`users/${saticiUid}`);
  const [satici, notlar] = await Promise.all([
    saticiRef.get(),
    db.collection('notes').where('userId', '==', saticiUid)
      .select('degerlendirmeSayisi', 'degerlendirmeOrt').get(),
  ]);
  if (!satici.exists) return;
  await farkliysaGuncelle(saticiRef, satici.data(), saticiPuani(notlar.docs.map((d) => d.data())));
}

// ── Uyuşmazlık: satıcının uyarı durumu baştan hesaplanır ─────────────────────
export const uyusmazlikDegisti = onDocumentWritten(
  { document: 'uyusmazliklar/{kayitId}' },
  async (olay) => {
    const kayit = olay.data?.after.exists ? olay.data.after.data() : olay.data?.before.data();
    const saticiUid = kayit?.sellerUid;
    if (!saticiUid) return;
    const saticiRef = db.doc(`users/${saticiUid}`);
    const [satici, kayitlar] = await Promise.all([
      saticiRef.get(),
      db.collection('uyusmazliklar').where('sellerUid', '==', saticiUid)
        .select('buyerUid', 'noteId', 'durum').get(),
    ]);
    if (!satici.exists) return;
    await farkliysaGuncelle(saticiRef, satici.data(), uyusmazlikOzeti(kayitlar.docs.map((d) => d.data())));
  },
);

// ═══════════════════════════════════════════════════════════════════════════
//  İLAN FOTOĞRAFLARI
// ═══════════════════════════════════════════════════════════════════════════

// ── Akış için hafif sürümler (bkz. kucuk_resim.js) ───────────────────────────
// Fotoğraf küçültme tek seferde birkaç yüz MB bellek isteyebilir; yalnızca bu
// fonksiyon daha büyük makinede ve tek tek çalışır.
export const ilanKucukResimleri = onDocumentWritten(
  { document: 'Posts/{ilanId}', memory: '1GiB', timeoutSeconds: 300, concurrency: 1, maxInstances: 5 },
  async (olay) => {
    const { ilanId } = olay.params;
    const once = olay.data?.before.exists ? olay.data.before.data() : null;
    const sonra = olay.data?.after.exists ? olay.data.after.data() : null;
    const sahip = (sonra ?? once)?.userId;
    if (!sahip) return;

    const plan = kucukPlani(once, sonra, sahip);

    if (!sonra) {
      if (!plan.silinecek.length) return;
      // Hesap silme arşivindeyse ilan geri gelebilir; küçükler de kalır.
      if ((await db.doc(`silinenHesaplar/${sahip}`).get()).exists) return;
      await kucukleriSil(ilanId, plan.silinecek);
      return;
    }

    if (plan.degisti) {
      const bucket = getStorage().bucket();
      const yeni = { ...plan.kalan };
      for (const { ad, yol } of plan.uret) {
        try {
          yeni[ad] = await kucukUret(bucket, yol);
        } catch (e) {
          // Uygulama küçüğü olmayan fotoğrafta aslını gösterir.
          logger.warn('Küçük resim üretilemedi', { ilanId, yol, hata: String(e) });
        }
      }
      const mevcut = sonra.kucukResimler ?? {};
      if (!ayniHarita(yeni, typeof mevcut === 'object' ? mevcut : {})) {
        try {
          await olay.data.after.ref.update({ kucukResimler: yeni });
        } catch (e) {
          // Bu arada ilan silindiyse bir sonraki tetikleme temizler.
          if (e.code !== 5) throw e;
          return;
        }
      }
      logger.info('Küçük resimler hazır', { ilanId, uretilen: plan.uret.length });
    }
    await kucukleriSil(ilanId, plan.silinecek);
  },
);

async function kucukleriSil(ilanId, yollar) {
  if (!yollar.length) return;
  const bucket = getStorage().bucket();
  await Promise.all(yollar.map((yol) => bucket.file(yol).delete({ ignoreNotFound: true })
    .catch((e) => logger.warn('Küçük resim silinemedi', { ilanId, yol, hata: String(e) }))));
}

// ═══════════════════════════════════════════════════════════════════════════
//  E-POSTA DOĞRULAMA KODLARI (bkz. dogrulama_kodu.js)
// ═══════════════════════════════════════════════════════════════════════════
//
// Gönderen adres erzurumkampus@gmail.com. Gmail "uygulama şifresi"
// Secret Manager'da durur; bir kez şu komutla girilir:
//   firebase functions:secrets:set GMAIL_UYGULAMA_SIFRESI

const GMAIL_SIFRESI = defineSecret('GMAIL_UYGULAMA_SIFRESI');
const GONDEREN = 'erzurumkampus@gmail.com';
const DK_MS = 60 * 1000;

let postaKanali = null;
async function postaGonder({ kime, konu, metin, html }) {
  if (process.env.FUNCTIONS_EMULATOR === 'true') {
    // Emülatörde e-posta gitmez; uçtan uca deneme kodu konudan okur.
    await db.doc(`emulatorPostalari/${kodlar.epostaAnahtari(kime)}`).set({ konu, zaman: Date.now() });
    return;
  }
  if (!postaKanali) {
    const { default: nodemailer } = await import('nodemailer');
    postaKanali = nodemailer.createTransport({
      service: 'gmail',
      // Google uygulama şifresini boşluklu gösteriyor; kopyalanınca kalabilir.
      auth: { user: GONDEREN, pass: GMAIL_SIFRESI.value().replace(/\s+/g, '') },
    });
  }
  await postaKanali.sendMail({
    from: `"Erzurum Kampüs" <${GONDEREN}>`,
    to: kime,
    subject: konu,
    text: metin,
    html,
  });
}

function kodIstegi(veri, { kodGerekli = false } = {}) {
  const amac = veri?.amac;
  const eposta = kodlar.epostaSade(veri?.eposta);
  const kod = String(veri?.kod ?? '');
  if (!kodlar.AMACLAR.includes(amac) || !kodlar.epostaGecerli(eposta) ||
      (kodGerekli && !/^\d{6}$/.test(kod))) {
    throw new HttpsError('invalid-argument', 'Geçersiz istek.');
  }
  return { amac, eposta, kod, ref: db.doc(`dogrulamaKodlari/${kodlar.epostaAnahtari(eposta)}`) };
}

// ── Kod gönder ──────────────────────────────────────────────────────────────
export const dogrulamaKoduGonder = onCall(
  { secrets: [GMAIL_SIFRESI], maxInstances: 5 },
  async (istek) => {
    const { amac, eposta, ref } = kodIstegi(istek.data);
    const simdi = Date.now();

    const ipRef = db.doc(`kodIstekleri/${kodlar.ipAnahtari(kodlar.istemciIp(istek.rawRequest))}`);
    const ipTamam = await db.runTransaction(async (tx) => {
      const r = kodlar.ipIzni((await tx.get(ipRef)).data(), simdi);
      if (r.izin) tx.set(ipRef, { anlar: r.anlar });
      return r.izin;
    });
    if (!ipTamam) throw new HttpsError('resource-exhausted', 'Çok fazla istek.', { bekle: 600 });

    let kullanici = null;
    try {
      kullanici = await getAuth().getUserByEmail(eposta);
    } catch (e) {
      if (e.code !== 'auth/user-not-found') throw e;
    }
    // Kayıtlı olmayan adrese kod ekranı açılmasın: kullanıcı gelmeyecek bir
    // kodu beklemez. (Kayıt ekranı da "bu e-posta kullanımda" diyerek aynı
    // bilgiyi verir; adres yoklamayı yukarıdaki IP sınırı yavaşlatır.)
    if (!kullanici) {
      throw new HttpsError('failed-precondition', 'Bu e-postayla kayıtlı hesap yok.', { neden: 'hesapYok' });
    }
    // Kapatılmış ya da zaten doğrulanmış hesapta aynı cevap döner, e-posta gitmez.
    const gonder = !kullanici.disabled &&
      (amac === 'sifre' || !kullanici.emailVerified);

    const kod = kodlar.kodUret();
    const tuz = kodlar.yeniTuz();
    const izin = await db.runTransaction(async (tx) => {
      const eski = (await tx.get(ref)).data();
      const iz = kodlar.gonderimIzni(eski, simdi);
      if (!iz.izin) return iz;
      tx.set(ref, {
        amac,
        tuz,
        ozet: kodlar.kodOzeti(kod, tuz),
        deneme: 0,
        onaylandi: false,
        sonKullanma: simdi + kodlar.GECERLILIK_DK * DK_MS,
        gonderimler: [...kodlar.sonSaat(eski?.gonderimler, simdi), simdi],
        uid: gonder ? kullanici.uid : null,
      });
      return iz;
    });
    if (!izin.izin) {
      throw new HttpsError('resource-exhausted', 'Biraz bekle.', { bekle: izin.bekle });
    }

    if (gonder) {
      try {
        await postaGonder({ kime: eposta, ...kodlar.epostaIcerigi(kod, amac) });
      } catch (e) {
        logger.error('Kod e-postası gönderilemedi', { amac, hata: String(e) });
        await ref.update({ ozet: FieldValue.delete() }).catch(() => {});
        throw new HttpsError('unavailable', 'E-posta gönderilemedi.');
      }
    }
    return { gonderildi: true, bekle: kodlar.BEKLEME_SN };
  },
);

/** Kodu kayda göre değerlendirir; yanlışsa deneme sayısını artırır. */
async function koduDegerlendir(ref, { kod, amac, sifreAdimi = false }) {
  const simdi = Date.now();
  return db.runTransaction(async (tx) => {
    const kayit = (await tx.get(ref)).data();
    const d = kodlar.kodDurumu(kayit, { kod, amac, simdi });
    if (d.durum === 'yanlis') tx.update(ref, { deneme: FieldValue.increment(1) });
    if (d.durum === 'dogru') {
      if (sifreAdimi && !kayit.onaylandi) return { durum: 'yok' };
      if (amac === 'sifre' && !sifreAdimi) {
        // Kod doğru; yeni şifre adımı için 10 dakika daha geçerli.
        tx.update(ref, { onaylandi: true, sonKullanma: simdi + kodlar.GECERLILIK_DK * DK_MS });
      } else {
        tx.delete(ref);
      }
    }
    return { ...d, uid: kayit?.uid ?? null };
  });
}

function kodHatasi(durum) {
  switch (durum) {
    case 'sure': return new HttpsError('deadline-exceeded', 'Kodun süresi doldu.', { neden: 'sure' });
    case 'kilit': return new HttpsError('resource-exhausted', 'Çok fazla yanlış deneme.');
    default: return new HttpsError('not-found', 'Bekleyen kod yok.');
  }
}

// ── Kodu kontrol et ─────────────────────────────────────────────────────────
export const dogrulamaKoduKontrol = onCall({ maxInstances: 5 }, async (istek) => {
  const { amac, kod, ref } = kodIstegi(istek.data, { kodGerekli: true });
  const sonuc = await koduDegerlendir(ref, { kod, amac });
  if (sonuc.durum === 'yanlis') return { dogru: false, kalan: sonuc.kalan };
  if (sonuc.durum !== 'dogru') throw kodHatasi(sonuc.durum);

  // Hesap yokken kod hiç gönderilmez; buraya yalnızca gerçek hesap gelir.
  if (amac === 'dogrulama' && sonuc.uid) {
    await getAuth().updateUser(sonuc.uid, { emailVerified: true });
    await db.doc(`users/${sonuc.uid}`).update({ isEmailVerified: true }).catch(() => {});
    logger.info('E-posta kodla doğrulandı', { uid: sonuc.uid });
  }
  return { dogru: true };
});

// ── Şifre yenile (kod doğrulandıktan sonra) ─────────────────────────────────
export const sifreyiYenile = onCall({ maxInstances: 5 }, async (istek) => {
  const { kod, ref } = kodIstegi({ ...istek.data, amac: 'sifre' }, { kodGerekli: true });
  const yeniSifre = istek.data?.yeniSifre;
  if (typeof yeniSifre !== 'string' || yeniSifre.length < kodlar.EN_KISA_SIFRE ||
      yeniSifre.length > 128) {
    throw new HttpsError('invalid-argument', `Şifre en az ${kodlar.EN_KISA_SIFRE} karakter olmalı.`);
  }
  const sonuc = await koduDegerlendir(ref, { kod, amac: 'sifre', sifreAdimi: true });
  if (sonuc.durum === 'yanlis') throw new HttpsError('permission-denied', 'Kod doğru değil.');
  if (sonuc.durum !== 'dogru' || !sonuc.uid) throw kodHatasi(sonuc.durum);

  // Kodu alabilmek e-postanın sahibi olmayı gösterir: adres de doğrulanmış olur.
  await getAuth().updateUser(sonuc.uid, { password: yeniSifre, emailVerified: true });
  // Eski şifreyle açık kalmış oturumlar kapansın.
  await getAuth().revokeRefreshTokens(sonuc.uid);
  logger.info('Şifre kodla yenilendi', { uid: sonuc.uid });
  return { tamam: true };
});
