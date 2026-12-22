// ═══════════════════════════════════════════════════════════════════════════
//  E-posta doğrulama kodları (6 haneli)
//
//  İki amaç:
//   • dogrulama : kayıttan sonra e-posta adresinin doğrulanması
//   • sifre     : "Şifremi unuttum" → kod → yeni şifre
//
//  Kod veritabanında yalnızca tuzlanmış özet olarak durur; düz hali yalnızca
//  e-postada var. Kayıt `dogrulamaKodlari/{e-postanın özeti}` belgesindedir;
//  kurallar bu koleksiyonu istemciye tamamen kapatır.
//
//  Kötüye kullanım sınırları:
//   • aynı adrese en erken 30 sn'de bir, saatte en fazla 5 kod
//   • aynı IP'den saatte en fazla 100 kod isteği (kampüs Wi-Fi'ı tek IP)
//   • kod 10 dakika geçerli, en fazla 5 yanlış deneme
// ═══════════════════════════════════════════════════════════════════════════

import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';

export const AMACLAR = ['dogrulama', 'sifre'];
export const KOD_UZUNLUGU = 6;
export const BEKLEME_SN = 30;
export const SAATLIK_GONDERIM = 5;
export const IP_SAATLIK = 100;
export const GECERLILIK_DK = 10;
export const EN_FAZLA_DENEME = 5;
export const EN_KISA_SIFRE = 6;

const SAAT_MS = 60 * 60 * 1000;

export function epostaSade(e) {
  return typeof e === 'string' ? e.trim().toLowerCase() : '';
}

export function epostaGecerli(e) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e) && e.length <= 254;
}

/** Belge kimliği: adres kendisi yazılmaz. */
export function epostaAnahtari(e) {
  return createHash('sha256').update(`kod:${epostaSade(e)}`).digest('hex');
}

/**
 * İsteği yapanın IP'si. X-Forwarded-For'un başını istemci kendisi yazabilir
 * (express'in `req.ip` değeri de oradan gelir); gerçek adresi Google listenin
 * SONUNA ekler. Baştaki kullanılsaydı IP sınırı sahte başlıkla aşılırdı.
 */
export function istemciIp(istek) {
  const baslik = istek?.headers?.['x-forwarded-for'];
  const liste = String(Array.isArray(baslik) ? baslik.join(',') : baslik ?? '')
    .split(',').map((s) => s.trim()).filter(Boolean);
  return liste.at(-1) ?? istek?.socket?.remoteAddress ?? istek?.ip ?? null;
}

export function ipAnahtari(ip) {
  return createHash('sha256').update(`ip:${ip ?? 'yok'}`).digest('hex');
}

export function kodUret() {
  return String(randomInt(0, 10 ** KOD_UZUNLUGU)).padStart(KOD_UZUNLUGU, '0');
}

export function yeniTuz() {
  return randomBytes(16).toString('hex');
}

export function kodOzeti(kod, tuz) {
  return createHash('sha256').update(`${tuz}:${kod}`).digest('hex');
}

export function kodEsit(kod, tuz, ozet) {
  if (typeof kod !== 'string' || typeof ozet !== 'string') return false;
  const a = Buffer.from(kodOzeti(kod, tuz), 'hex');
  const b = Buffer.from(ozet, 'hex');
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Son bir saatteki gönderim anları (ms). */
export function sonSaat(anlar, simdi) {
  return (Array.isArray(anlar) ? anlar : [])
    .filter((a) => typeof a === 'number' && simdi - a < SAAT_MS);
}

/**
 * Bu adrese şimdi kod gönderilebilir mi?
 * { izin: true } ya da { izin: false, bekle: saniye }
 */
export function gonderimIzni(kayit, simdi) {
  const anlar = sonSaat(kayit?.gonderimler, simdi);
  const son = anlar.length ? Math.max(...anlar) : null;
  if (son !== null && simdi - son < BEKLEME_SN * 1000) {
    return { izin: false, bekle: Math.ceil((BEKLEME_SN * 1000 - (simdi - son)) / 1000) };
  }
  if (anlar.length >= SAATLIK_GONDERIM) {
    const enEski = Math.min(...anlar);
    return { izin: false, bekle: Math.ceil((SAAT_MS - (simdi - enEski)) / 1000) };
  }
  return { izin: true };
}

/** IP sayacı: { izin, anlar } (anlar: yazılacak yeni liste). */
export function ipIzni(kayit, simdi) {
  const anlar = sonSaat(kayit?.anlar, simdi);
  if (anlar.length >= IP_SAATLIK) return { izin: false, anlar };
  return { izin: true, anlar: [...anlar, simdi] };
}

/**
 * Girilen kodu kayda göre değerlendirir.
 *  'yok'        : bu amaçla bekleyen kod yok
 *  'sure'       : süresi dolmuş
 *  'kilit'      : deneme hakkı bitmiş
 *  'yanlis'     : yanlış (kalan hak döner)
 *  'dogru'
 */
export function kodDurumu(kayit, { kod, amac, simdi }) {
  if (!kayit || kayit.amac !== amac || !kayit.ozet || !kayit.tuz) return { durum: 'yok' };
  if (typeof kayit.sonKullanma !== 'number' || simdi > kayit.sonKullanma) return { durum: 'sure' };
  const deneme = kayit.deneme ?? 0;
  if (deneme >= EN_FAZLA_DENEME) return { durum: 'kilit' };
  if (!/^\d{6}$/.test(kod ?? '') || !kodEsit(kod, kayit.tuz, kayit.ozet)) {
    return { durum: 'yanlis', kalan: Math.max(0, EN_FAZLA_DENEME - deneme - 1) };
  }
  return { durum: 'dogru' };
}

const kacis = (s) => s.replace(/[&<>"']/g, (c) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
}[c]));

/** E-posta konusu, düz metin ve HTML gövdesi. */
export function epostaIcerigi(kod, amac) {
  const sifre = amac === 'sifre';
  const baslik = sifre ? 'Şifre yenileme kodun' : 'E-posta doğrulama kodun';
  const aciklama = sifre
    ? 'Şifreni yenilemek için bu kodu uygulamaya yaz.'
    : 'Hesabını doğrulamak için bu kodu uygulamaya yaz.';
  const uyari = 'Bu isteği sen yapmadıysan bu e-postayı yok sayabilirsin; hesabında bir değişiklik olmaz.';
  const k = kacis(kod);
  return {
    konu: `${kod} — Erzurum Kampüs ${sifre ? 'şifre yenileme' : 'doğrulama'} kodun`,
    metin: `${baslik}: ${kod}\n\n${aciklama} Kod ${GECERLILIK_DK} dakika geçerli.\n\n${uyari}\n\nErzurum Kampüs`,
    html: `<!doctype html><html lang="tr"><body style="margin:0;padding:0;background:#f4f4fb;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f4fb;padding:32px 12px;">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:440px;background:#ffffff;border-radius:20px;padding:36px 32px;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#171a2b;">
<tr><td style="font-size:13px;font-weight:600;letter-spacing:.08em;text-transform:uppercase;color:#5b5ce6;">Erzurum Kampüs</td></tr>
<tr><td style="padding-top:18px;font-size:22px;font-weight:600;line-height:1.3;">${baslik}</td></tr>
<tr><td style="padding-top:8px;font-size:15px;line-height:1.55;color:#4a4e66;">${aciklama}</td></tr>
<tr><td style="padding:26px 0;"><div style="font-size:34px;font-weight:700;letter-spacing:.32em;text-align:center;background:#f1f0fe;border-radius:14px;padding:18px 0 18px .32em;color:#2f2fb3;">${k}</div></td></tr>
<tr><td style="font-size:13px;line-height:1.55;color:#6b6f86;">Kod ${GECERLILIK_DK} dakika geçerli. ${uyari}</td></tr>
</table>
</td></tr></table></body></html>`,
  };
}
