// ═══════════════════════════════════════════════════════════════════════════
//  Erzurum Kampüs — sunucu tarafı (Cloud Functions, 2. nesil)
//
//  1. Bildirimler: uygulama bildirimi kendisi göndermez; Firestore'a yazılan
//     olaya bakarak burada gönderilir. OneSignal anahtarı Secret Manager'da.
//  2. Ders notları: sayaçlar, puanlar, alıcıya erişim, arama anahtarları ve
//     silinen notun dosyaları burada yönetilir. Uygulama yalnızca niyetini
//     yazar; kurallar bu alanlara istemcinin dokunmasına izin vermez.
//
//  Yayınlamak:  firebase deploy --only functions:bildirimler
//  Kayıtlar:    firebase functions:log
// ═══════════════════════════════════════════════════════════════════════════

import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue, AggregateField } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions';
import { setGlobalOptions } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from 'firebase-functions/v2/firestore';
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
