// ═══════════════════════════════════════════════════════════════════════════
//  İlan fotoğraflarının akış için hafif sürümleri
//
//  Fotoğraflar telefondan 1–10 MB olarak yükleniyor; akış kartı ise en fazla
//  ~800 piksel genişlikte gösteriyor. Her fotoğrafın kısa kenarı 800 piksel
//  olan bir kopyası (~100 KB) aynı klasöre `<ad>_k.jpg` olarak yazılır ve
//  ilan belgesine `kucukResimler: { <asıl dosya adı>: <bağlantı> }` olarak
//  eklenir. Uygulama kartta bunu, tam ekranda aslını gösterir.
//
//  Harita asıl dosya adına göre tutulur: ilan düzenlenip fotoğrafların sırası
//  değişse bile her küçük resim doğru fotoğrafa bağlı kalır.
// ═══════════════════════════════════════════════════════════════════════════

import { randomUUID } from 'node:crypto';

/** Küçük sürümün kısa kenarı (piksel) ve JPEG kalitesi. */
export const KUCUK_KENAR = 800;
export const KUCUK_KALITE = 78;

/** Firebase indirme bağlantısındaki depo yolu (`…/o/post_images%2Fa%2F1.jpg?…`). */
export function nesneYolu(url) {
  if (typeof url !== 'string') return null;
  try {
    const u = new URL(url);
    const i = u.pathname.indexOf('/o/');
    if (i < 0) return null;
    const yol = decodeURIComponent(u.pathname.slice(i + 3));
    return yol && !yol.includes('..') ? yol : null;
  } catch {
    return null;
  }
}

export const dosyaAdi = (yol) => yol.slice(yol.lastIndexOf('/') + 1);

/** `post_images/a/x_0.jpg` → `post_images/a/x_0_k.jpg` */
export const kucukYolu = (yol) => `${yol.replace(/\.[^./]*$/, '')}_k.jpg`;

/** Sahibin ilan klasörü; yalnızca buradaki dosyalar okunur ve silinir. */
const sahipKlasoru = (sahip) => `post_images/${sahip}_`;

function harita(deger) {
  if (!deger || typeof deger !== 'object' || Array.isArray(deger)) return {};
  return Object.fromEntries(
    Object.entries(deger).filter(([, v]) => typeof v === 'string' && v.startsWith('http')),
  );
}

/**
 * Belge yazıldığında ne yapılacağı.
 *  uret      : küçük sürümü olmayan fotoğraflar ({ ad, yol })
 *  kalan     : haritada kalacak geçerli girdiler
 *  silinecek : artık kullanılmayan küçük resim dosyaları
 *  degisti   : haritanın yeniden yazılması gerekiyor mu
 *
 * Başka birinin dosyasını gösteren bağlantılar yok sayılır: ilan sahibi
 * belgeye istediğini yazabilir, sunucu da her dosyayı silebilir.
 */
export function kucukPlani(once, sonra, sahip) {
  const klasor = sahipKlasoru(sahip ?? '');
  const eski = harita(once?.kucukResimler);
  const mevcut = harita(sonra?.kucukResimler);

  const istenen = new Map();
  if (sahip) {
    for (const url of Array.isArray(sonra?.resimler) ? sonra.resimler : []) {
      const yol = nesneYolu(url);
      if (yol && yol.startsWith(klasor) && !yol.endsWith('_k.jpg')) {
        istenen.set(dosyaAdi(yol), yol);
      }
    }
  }

  const kalan = Object.fromEntries(Object.entries(mevcut).filter(([ad]) => istenen.has(ad)));
  const uret = [...istenen]
    .filter(([ad]) => !kalan[ad])
    .map(([ad, yol]) => ({ ad, yol }));

  const silinecek = new Set();
  for (const [ad, url] of [...Object.entries(eski), ...Object.entries(mevcut)]) {
    if (istenen.has(ad) && kalan[ad] === url) continue;
    const yol = nesneYolu(url);
    if (sahip && yol && yol.startsWith(klasor) && yol.endsWith('_k.jpg')) silinecek.add(yol);
  }
  // Aynı adla yeniden üretilecek dosya silinmesin (yeni sürüm üzerine yazılır).
  for (const { yol } of uret) silinecek.delete(kucukYolu(yol));

  const degisti = uret.length > 0 || Object.keys(kalan).length !== Object.keys(mevcut).length;
  return { uret, kalan, silinecek: [...silinecek], degisti };
}

export function ayniHarita(a, b) {
  const ka = Object.keys(a);
  return ka.length === Object.keys(b).length && ka.every((k) => a[k] === b[k]);
}

/** Asıl fotoğrafı indirir, küçültür, yanına yazar; indirme bağlantısını döner. */
export async function kucukUret(bucket, yol) {
  const { default: sharp } = await import('sharp');
  const [veri] = await bucket.file(yol).download();
  const cikti = await sharp(veri, { failOn: 'none' })
    .rotate() // EXIF yönünü uygula; meta veriler (konum dahil) atılır
    .resize({
      width: KUCUK_KENAR,
      height: KUCUK_KENAR,
      fit: 'outside',
      withoutEnlargement: true,
    })
    .jpeg({ quality: KUCUK_KALITE, mozjpeg: true })
    .toBuffer();

  const hedef = kucukYolu(yol);
  const jeton = randomUUID();
  await bucket.file(hedef).save(cikti, {
    resumable: false,
    metadata: {
      contentType: 'image/jpeg',
      // Bağlantı her üretimde değişir; içerik hiç değişmez.
      cacheControl: 'public, max-age=31536000',
      metadata: { firebaseStorageDownloadTokens: jeton, kaynak: dosyaAdi(yol) },
    },
  });
  return `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/` +
    `${encodeURIComponent(hedef)}?alt=media&token=${jeton}`;
}
