// ═══════════════════════════════════════════════════════════════════════════
//  Ders notları — saf kurallar (Firestore'a dokunmaz, test edilir)
//
//  Sayaçlar, puanlar, erişim ve arama anahtarları sunucuda hesaplanır;
//  uygulama yalnızca niyetini yazar (beğendim, talep ettim, onayladım…).
// ═══════════════════════════════════════════════════════════════════════════

const ASCII = {
  'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u',
  'â': 'a', 'î': 'i', 'û': 'u', 'é': 'e', 'è': 'e', 'ë': 'e',
  'ä': 'a', 'á': 'a', 'à': 'a', 'í': 'i', 'ó': 'o', 'ú': 'u',
};

/**
 * Uygulamadaki Turkce.aramaAnahtari ile birebir aynı:
 * "Fizik-1 FİNAL Notları" → "fizik 1 final notlari".
 */
export function sadeMetin(metin) {
  const kucuk = String(metin ?? '')
    .replace(/I/g, 'ı').replace(/İ/g, 'i')
    .toLocaleLowerCase('tr');
  let sonuc = '';
  for (const harf of kucuk) {
    const kod = harf.codePointAt(0);
    if (kod >= 0x0300 && kod <= 0x036f) continue; // birleşik aksan
    const a = ASCII[harf] ?? harf;
    sonuc += /[a-z0-9]/.test(a) ? a : ' ';
  }
  return sonuc.trim().replace(/\s+/g, ' ');
}

const EN_KISA_ON_EK = 2;
const EN_UZUN_ON_EK = 15;
const EN_FAZLA_ANAHTAR = 200;

/**
 * Notun aranabilir anahtarları: başlık, ders, bölüm, üniversite, dönem ve
 * etiketlerdeki her kelimenin 2. harften itibaren ön ekleri ("fiz", "fizi",
 * "fizik"). Uygulama aranan metnin en uzun kelimesiyle `array-contains`
 * sorgusu yapar, kalan kelimeleri gelen sonuçlar içinde süzer.
 */
export function aramaAnahtarlari(not) {
  const kaynak = [
    not?.baslik, not?.ders, not?.bolum, not?.universite, not?.donem,
    ...(Array.isArray(not?.etiketler) ? not.etiketler : []),
  ].map(sadeMetin).join(' ');

  const kume = new Set();
  for (const kelime of kaynak.split(' ')) {
    if (!kelime) continue;
    // Tek karakterlik kelimeler (ör. "1") tam haliyle aranabilir olsun.
    if (kelime.length < EN_KISA_ON_EK) { kume.add(kelime); continue; }
    const son = Math.min(kelime.length, EN_UZUN_ON_EK);
    for (let i = EN_KISA_ON_EK; i <= son; i++) kume.add(kelime.slice(0, i));
    if (kelime.length > EN_UZUN_ON_EK) kume.add(kelime);
  }
  return [...kume].slice(0, EN_FAZLA_ANAHTAR).sort();
}

export function ayniListe(a, b) {
  if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length) return false;
  return a.every((x, i) => x === b[i]);
}

/** 1 basamağa yuvarlanmış ortalama; puan yoksa 0. */
export function yuvarla(ortalama) {
  if (!Number.isFinite(ortalama) || ortalama <= 0) return 0;
  return Math.round(ortalama * 10) / 10;
}

/**
 * Satıcının genel puanı: notlarının puanlarının ağırlıklı ortalaması.
 * notlar: [{ degerlendirmeSayisi, degerlendirmeOrt }]
 */
export function saticiPuani(notlar) {
  let toplam = 0;
  let sayi = 0;
  for (const n of notlar) {
    const s = Number(n?.degerlendirmeSayisi) || 0;
    const o = Number(n?.degerlendirmeOrt) || 0;
    if (s <= 0) continue;
    toplam += s * o;
    sayi += s;
  }
  return { degerlendirmeSayisi: sayi, degerlendirmeOrt: sayi ? yuvarla(toplam / sayi) : 0 };
}

export const UYARI_ESIGI = 3;

/**
 * Satıcı hakkındaki geçerli uyuşmazlıklar: aynı alıcının aynı not için
 * açtığı birden fazla kayıt tek sayılır; yöneticinin "gecersiz" dediği
 * kayıtlar sayılmaz. 3 farklı kayıtta satıcı uyarılı görünür.
 */
export function uyusmazlikOzeti(kayitlar) {
  const ciftler = new Set();
  for (const k of kayitlar) {
    if (!k || k.durum === 'gecersiz' || !k.buyerUid || !k.noteId) continue;
    ciftler.add(`${k.buyerUid}/${k.noteId}`);
  }
  return { uyusmazlikSayisi: ciftler.size, uyariVar: ciftler.size >= UYARI_ESIGI };
}

/**
 * Onaylanan alıcıya verilecek içerik: satış notunun PDF bağlantısı ve
 * kilitli fotoğrafları. Kaynak: notes/{id}/private/dosya; eski sürümlerin
 * notlarında PDF bağlantısı yalnızca satıcının users/{uid}/notePdfs
 * belgesinde olabilir.
 */
export function erisimIcerigi(ozel, saticiKopyasi) {
  const pdfUrl = ozel?.url || ozel?.pdfUrl || saticiKopyasi?.url || null;
  const resimler = Array.isArray(ozel?.resimler) ? ozel.resimler.filter((x) => typeof x === 'string' && x) : [];
  return {
    ...(pdfUrl ? { pdfUrl } : {}),
    ...(resimler.length ? { resimler } : {}),
  };
}

/** Talep durumu değişimi: hangi yan etkiler gerekli? */
export function talepGecisi(once, sonra) {
  const eski = once?.durum ?? null;
  const yeni = sonra?.durum ?? null;
  return {
    erisimVer: yeni === 'onaylandi' && eski !== 'onaylandi',
    erisimiGeriAl: eski === 'onaylandi' && yeni !== 'onaylandi',
    degisti: eski !== yeni,
  };
}

/** Alıcının "Taleplerim" listesindeki satır (users/{uid}/notTaleplerim). */
export function talepOzeti(not, talep, notId) {
  const kapak = not?.kapakResmiUrl
    || (Array.isArray(not?.previewResimler) && not.previewResimler[0])
    || (Array.isArray(not?.resimler) && not.resimler[0])
    || null;
  return {
    notId,
    durum: talep?.durum ?? 'bekliyor',
    baslik: String(not?.baslik ?? ''),
    ders: String(not?.ders ?? ''),
    kapak,
    notTuru: not?.notTuru === 'metin' ? 'metin' : 'pdf',
    fiyat: typeof not?.fiyat === 'number' ? not.fiyat : null,
    saticiUid: String(not?.userId ?? ''),
    saticiAd: String(not?.userAd ?? ''),
  };
}
