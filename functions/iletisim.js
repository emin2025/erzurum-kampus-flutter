// ═══════════════════════════════════════════════════════════════════════════
//  E-posta ve telefon: herkese açık profil belgesinde durmaz
//
//  users/{uid}                : giriş yapan herkes okuyabilir
//  users/{uid}/ozel/iletisim  : yalnızca sahibi okuyabilir (firestore.rules)
//
//  Telefon herkese açık belgede ancak `telefonGorunur: true` ise kalır.
//  Uygulamadaki karşılığı lib/services/iletisim_bilgisi.dart; ikisi aynı
//  kuralı uygular.
// ═══════════════════════════════════════════════════════════════════════════

const metin = (v) => (v === null || v === undefined ? '' : String(v).trim());

/**
 * Özel belgeye yazılacak ve açık belgeden silinecek alanlar.
 * Taşınacak bir şey yoksa null.
 */
export function tasinacaklar(profil) {
  if (!profil) return null;
  const eposta = metin(profil.email);
  const telefon = metin(profil.telefon);
  const gizliTelefon = telefon !== '' && profil.telefonGorunur !== true;
  const ozel = {};
  const silinecek = [];
  if ('email' in profil) {
    silinecek.push('email');
    if (eposta) ozel.email = eposta;
  }
  if (gizliTelefon) {
    silinecek.push('telefon');
    ozel.telefon = telefon;
  }
  return silinecek.length ? { ozel, silinecek } : null;
}
