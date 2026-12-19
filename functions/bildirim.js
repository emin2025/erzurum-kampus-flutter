// ═══════════════════════════════════════════════════════════════════════════
//  Bildirim içerikleri — saf fonksiyonlar (Firestore'a dokunmaz, test edilir)
//
//  Her fonksiyon OneSignal'a gidecek gövdeyi ya da null döner. null:
//  "gönderme" demektir (alıcının bildirim adresi yok, zaten sohbette, kendi
//  kendine yazdı, eski sürümden geldi…).
// ═══════════════════════════════════════════════════════════════════════════

import { createHash } from 'node:crypto';

export const UYGULAMA_ID = '91f1b684-c228-4c9a-9fa6-14a1bf370680';

/** Kayıp eşya kartlarını gönderen "Erzurum Kampüs" destek hesabı. */
export const DESTEK_UID = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

const ICERIK_SINIRI = 180;

/** Emojiyi bölmeden kısaltır. */
export function kisalt(metin, sinir = ICERIK_SINIRI) {
  const harfler = Array.from(String(metin ?? '').trim().replace(/\s+/g, ' '));
  if (harfler.length <= sinir) return harfler.join('');
  return harfler.slice(0, sinir - 1).join('').trimEnd() + '…';
}

export function adSoyad(kullanici) {
  if (!kullanici) return '';
  const ad = `${kullanici.ad ?? ''} ${kullanici.soyad ?? ''}`.trim().replace(/\s+/g, ' ');
  return ad || String(kullanici.tamAd ?? '').trim();
}

export function ilkAd(kullanici) {
  return adSoyad(kullanici).split(' ')[0] ?? '';
}

/**
 * Aynı olay iki kez işlenirse (Cloud Functions bunu nadiren yapar) OneSignal
 * aynı bildirimi ikinci kez göndermesin: olaydan türetilen sabit bir UUID.
 */
export function tekrarAnahtari(metin) {
  const h = createHash('sha256').update(String(metin)).digest('hex');
  const varyant = (8 | (parseInt(h[16], 16) & 3)).toString(16);
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-${varyant}${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

function govde({ hedef, baslik, icerik, veri, grup, anahtar }) {
  return {
    app_id: UYGULAMA_ID,
    include_subscription_ids: [hedef],
    headings: { en: baslik, tr: baslik },
    contents: { en: icerik, tr: icerik },
    data: veri,
    // Aynı sohbetten gelen bildirimler bildirim çekmecesinde üst üste
    // yığılmaz; en yenisi öncekinin yerini alır.
    ...(grup ? { collapse_id: grup, thread_id: grup } : {}),
    idempotency_key: tekrarAnahtari(anahtar),
  };
}

function ilanRozeti(tur) {
  if (tur === 'Kayıp Eşya') return 'Kayıp Eşya';
  if (tur === 'Bağış') return 'Bağış';
  return 'Teklif';
}

// ── Sohbet mesajı ────────────────────────────────────────────────────────────

/**
 * Yeni sohbet mesajı.
 *
 * Yalnızca `sunucuBildirimi: true` taşıyan mesajlar için gönderilir: eski
 * uygulama sürümleri bildirimi kendileri gönderiyor; çift bildirim olmasın.
 */
export function sohbetBildirimi({ sohbetId, mesajId, mesaj, gonderen, alici }) {
  if (!mesaj || mesaj.sunucuBildirimi !== true) return null;
  if (mesaj.recalled === true) return null;
  if (!alici || !alici.pushToken) return null;
  if (mesaj.senderId && mesaj.senderId === mesaj.receiverId) return null;
  // Alıcı uygulamada ve tam da bu sohbetteyse gerek yok. (activeChat,
  // uygulama kapanırken temizlenemeyebilir; bu yüzden çevrimiçi de olmalı.)
  if (alici.activeChat === sohbetId && alici.isOnline === true) return null;

  const anahtar = `sohbet/${sohbetId}/${mesajId}`;
  const tur = mesaj.messageType || 'text';

  // Kart yalnızca destek hesabından geldiyse "eşyan bulundu" bildirimi olur;
  // başka birinin bu türde yazdığı mesaj sıradan mesaj gibi gösterilir.
  if (tur === 'kayipEsyaAdmin' && mesaj.senderId === DESTEK_UID) {
    if (!mesaj.postId) return null;
    const ad = ilkAd(alici);
    const baslik = 'Eşyan bulunmuş olabilir 🎉';
    return govde({
      hedef: alici.pushToken,
      baslik,
      icerik: ad
        ? `${ad}, üzerinde senin adın yazan bir eşya bulundu. Hemen ilana göz at.`
        : 'Üzerinde senin adın yazan bir eşya bulundu. Hemen ilana göz at.',
      veri: { type: 'kayipEsya', postId: mesaj.postId },
      anahtar,
    });
  }

  let icerik;
  if (tur === 'image') {
    icerik = '📷 Resim gönderdi';
  } else if (tur === 'teklif') {
    const t = mesaj.postTeklif ?? {};
    icerik = kisalt(`${ilanRozeti(t.tur)}: ${t.baslik || 'İlan'}`);
  } else {
    icerik = kisalt(mesaj.message) || 'Yeni mesaj';
  }

  return govde({
    hedef: alici.pushToken,
    baslik: kisalt(adSoyad(gonderen), 60) || 'Yeni Mesaj',
    icerik,
    veri: { type: 'chat', senderUserId: mesaj.senderId },
    grup: sohbetId,
    anahtar,
  });
}

// ── Ders notu talebi karşılandı ──────────────────────────────────────────────

export function notTalebiKarsilandi({ talepId, once, sonra, talepEden }) {
  if (!sonra || sonra.durum !== 'karsilandi') return null;
  if (once?.durum === 'karsilandi') return null;
  // Eski sürümler bu bildirimi kendileri gönderiyor.
  if (sonra.sunucuBildirimi !== true) return null;
  if (sonra.karsilayanUserId && sonra.karsilayanUserId === sonra.userId) return null;
  if (!talepEden?.pushToken) return null;

  const ders = kisalt(sonra.dersAdi || 'İstediğin ders', 60);
  return govde({
    hedef: talepEden.pushToken,
    baslik: 'Not talebin karşılandı! 🎉',
    icerik: `"${ders}" için not talebin karşılandı. Hemen göz at!`,
    veri: { type: 'noteTalep', noteId: sonra.karsilayanNoteId ?? '' },
    anahtar: `notTalebi/${talepId}/karsilandi`,
  });
}

// ── Satış notuna erişim talebi ───────────────────────────────────────────────
// Bu iki bildirim yeni: eski sürümlerde yoktu, çift gönderim riski yok.

/** Alıcı talep gönderdi → satıcıya. */
export function notaTalepGeldi({ notId, aliciUid, once, sonra, not, satici }) {
  if (!sonra || sonra.durum !== 'bekliyor') return null;
  if (once?.durum === 'bekliyor') return null;
  if (!not || !not.userId || not.userId === aliciUid) return null;
  if (!satici?.pushToken) return null;

  const kim = kisalt(sonra.userAd || 'Bir öğrenci', 40);
  const baslik = kisalt(not.baslik || 'notun', 60);
  return govde({
    hedef: satici.pushToken,
    baslik: 'Notuna yeni talep var 📚',
    icerik: `${kim}, "${baslik}" notuna erişmek istiyor.`,
    veri: { type: 'notTalebi', noteId: notId },
    // Reddedilip yeniden istenirse yeni bir bildirim olsun.
    anahtar: `notErisim/${notId}/${aliciUid}/bekliyor/${sonra.timestamp?.toMillis?.() ?? ''}`,
  });
}

/** Satıcı onaylamadı → alıcıya (nazikçe). */
export function notTalebiReddedildi({ notId, aliciUid, once, sonra, not, alici }) {
  if (!sonra || sonra.durum !== 'reddedildi') return null;
  if (once?.durum !== 'bekliyor') return null;
  if (!not || not.userId === aliciUid) return null;
  if (!alici?.pushToken) return null;

  const baslik = kisalt(not.baslik || 'Not', 60);
  return govde({
    hedef: alici.pushToken,
    baslik: 'Not talebin hakkında',
    icerik: `"${baslik}" için satıcı talebini bu sefer onaylamadı. Benzer notlara göz atabilirsin.`,
    veri: { type: 'notErisim', noteId: notId },
    anahtar: `notErisim/${notId}/${aliciUid}/reddedildi/${sonra.timestamp?.toMillis?.() ?? ''}`,
  });
}

/** Satıcı onayladı → alıcıya. */
export function notTalebiOnaylandi({ notId, aliciUid, once, sonra, not, alici }) {
  if (!sonra || sonra.durum !== 'onaylandi') return null;
  if (once?.durum === 'onaylandi') return null;
  if (!not || not.userId === aliciUid) return null;
  if (!alici?.pushToken) return null;

  const baslik = kisalt(not.baslik || 'Not', 60);
  return govde({
    hedef: alici.pushToken,
    baslik: 'Talebin onaylandı 🎉',
    icerik: `"${baslik}" notuna artık erişebilirsin.`,
    veri: { type: 'notErisim', noteId: notId },
    anahtar: `notErisim/${notId}/${aliciUid}/onaylandi`,
  });
}
