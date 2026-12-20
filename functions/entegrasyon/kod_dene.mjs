// Emülatörde ilan küçük resimleri ve e-posta doğrulama kodlarının uçtan uca
// denemesi. Çalıştırmak (erzurum-kampus-flutter klasöründen):
//   firebase emulators:exec --only functions,firestore,storage,auth \
//     --project demo-kampus "node functions/entegrasyon/kod_dene.mjs"

import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { getAuth } from 'firebase-admin/auth';
import sharp from 'sharp';
import { epostaAnahtari } from '../dogrulama_kodu.js';

process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
initializeApp({ projectId: 'demo-kampus', storageBucket: 'demo-kampus.appspot.com' });
const db = getFirestore();
const kova = getStorage().bucket();
const auth = getAuth();

let gecen = 0; const sorunlar = [];
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
function sonuc(ad, tamam, ayrinti) {
  if (tamam) { gecen++; console.log('  ✓ ' + ad); } else { sorunlar.push(`${ad} (${JSON.stringify(ayrinti)})`); console.log('  ✗ ' + ad, ayrinti); }
}
async function olmali(ad, kosul, sure = 30000) {
  const bitis = Date.now() + sure;
  let son;
  while (Date.now() < bitis) {
    try { son = await kosul(); if (son === true) return sonuc(ad, true); } catch (e) { son = e.message; }
    await bekle(400);
  }
  sonuc(ad, false, son);
}
const veri = async (yol) => (await db.doc(yol).get()).data();
const dosyaVar = async (yol) => (await kova.file(yol).exists())[0];

async function cagir(ad, data) {
  const r = await fetch(`http://127.0.0.1:5001/demo-kampus/europe-west1/${ad}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ data }),
  });
  const j = await r.json();
  return j.error ? { hata: j.error.status, ayrinti: j.error.details } : j.result;
}
async function gelenKod(eposta) {
  const d = await veri(`emulatorPostalari/${epostaAnahtari(eposta)}`);
  return d?.konu?.slice(0, 6);
}
async function sifreDogru(eposta, sifre) {
  const r = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=deneme', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: eposta, password: sifre, returnSecureToken: true }),
  });
  return r.ok;
}

// ═══ 1. İlan küçük resimleri ════════════════════════════════════════════════
console.log('\nİlan küçük resimleri');
const U = 'satici1';
const klasor = `post_images/${U}_ilan1`;
const buyuk = await sharp({ create: { width: 3000, height: 4000, channels: 3, background: '#5b5ce6' } }).jpeg().toBuffer();
for (const ad of ['a_0.jpg', 'b_1.jpg']) await kova.file(`${klasor}/${ad}`).save(buyuk, { contentType: 'image/jpeg' });
const url = (yol) => `http://127.0.0.1:9199/v0/b/demo-kampus.appspot.com/o/${encodeURIComponent(yol)}?alt=media&token=t`;
// Başkasının dosyası: okunmamalı, yanına bir şey yazılmamalı.
await kova.file('post_images/baska_ilan/z_0.jpg').save(buyuk, { contentType: 'image/jpeg' });

await db.doc('Posts/ilan1').set({ userId: U, resimler: [url(`${klasor}/a_0.jpg`), url(`${klasor}/b_1.jpg`), url('post_images/baska_ilan/z_0.jpg')] });
await olmali('iki küçük resim üretildi', async () => Object.keys((await veri('Posts/ilan1')).kucukResimler ?? {}).length === 2);
const harita = (await veri('Posts/ilan1')).kucukResimler ?? {};
sonuc('harita asıl dosya adıyla', harita['a_0.jpg']?.includes('a_0_k.jpg') && harita['b_1.jpg']?.includes('b_1_k.jpg'), harita);
const [kucuk] = await kova.file(`${klasor}/a_0_k.jpg`).download().catch(() => [null]);
const boyut = kucuk ? await sharp(kucuk).metadata() : null;
sonuc('küçük resim 800 × 1067', boyut?.width === 800 && boyut?.height === 1067, boyut && [boyut.width, boyut.height]);
sonuc('başkasının dosyasına dokunulmadı', !(await dosyaVar('post_images/baska_ilan/z_0_k.jpg')));

await db.doc('Posts/ilan1').update({ resimler: [url(`${klasor}/b_1.jpg`)] });
await olmali('çıkarılan fotoğrafın küçüğü silindi', async () =>
  !(await dosyaVar(`${klasor}/a_0_k.jpg`)) && Object.keys((await veri('Posts/ilan1')).kucukResimler).join() === 'b_1.jpg');

await db.doc('Posts/ilan1').delete();
await olmali('ilan silinince küçükler silindi', async () => !(await dosyaVar(`${klasor}/b_1_k.jpg`)));

// Hesap silme bekletmesindeki ilanın küçüklerine dokunulmaz.
const D = 'silinen1';
await kova.file(`post_images/${D}_ilan/c_0.jpg`).save(buyuk, { contentType: 'image/jpeg' });
await db.doc('Posts/ilan2').set({ userId: D, resimler: [url(`post_images/${D}_ilan/c_0.jpg`)] });
await olmali('arşiv ilanının küçüğü üretildi', () => dosyaVar(`post_images/${D}_ilan/c_0_k.jpg`));
await db.doc(`silinenHesaplar/${D}`).set({ durum: 'beklemede' });
await db.doc('Posts/ilan2').delete();
await bekle(5000);
sonuc('arşivdeki ilanın küçüğü duruyor', await dosyaVar(`post_images/${D}_ilan/c_0_k.jpg`));

// ═══ 2. E-posta doğrulama ═══════════════════════════════════════════════════
console.log('\nE-posta doğrulama kodu');
const E1 = 'yeni@ornek.com';
const k1 = await auth.createUser({ email: E1, password: 'eski123', emailVerified: false });
let r = await cagir('dogrulamaKoduGonder', { eposta: ' Yeni@Ornek.com ', amac: 'dogrulama' });
sonuc('kod gönderildi', r?.gonderildi === true && r.bekle === 30, r);
const kod1 = await gelenKod(E1);
sonuc('e-posta konusunda 6 haneli kod', /^\d{6}$/.test(kod1 ?? ''), kod1);
const kayit = await veri(`dogrulamaKodlari/${epostaAnahtari(E1)}`);
sonuc('veritabanında düz kod yok', !JSON.stringify(kayit).includes(kod1), Object.keys(kayit ?? {}));

r = await cagir('dogrulamaKoduGonder', { eposta: E1, amac: 'dogrulama' });
sonuc('30 sn dolmadan ikinci kod yok', r?.hata === 'RESOURCE_EXHAUSTED' && r.ayrinti?.bekle > 0, r);

const yanlis = kod1 === '000000' ? '000001' : '000000';
r = await cagir('dogrulamaKoduKontrol', { eposta: E1, amac: 'dogrulama', kod: yanlis });
sonuc('yanlış kod: 4 hak kaldı', r?.dogru === false && r.kalan === 4, r);
r = await cagir('dogrulamaKoduKontrol', { eposta: E1, amac: 'sifre', kod: kod1 });
sonuc('başka amaçla kullanılamaz', r?.hata === 'NOT_FOUND', r);
r = await cagir('dogrulamaKoduKontrol', { eposta: E1, amac: 'dogrulama', kod: kod1 });
sonuc('doğru kod kabul edildi', r?.dogru === true, r);
sonuc('hesap doğrulandı', (await auth.getUser(k1.uid)).emailVerified === true);
r = await cagir('dogrulamaKoduKontrol', { eposta: E1, amac: 'dogrulama', kod: kod1 });
sonuc('kod ikinci kez kullanılamaz', r?.hata === 'NOT_FOUND', r);

// Beş yanlıştan sonra kilit
const E3 = 'kilit@ornek.com';
await auth.createUser({ email: E3, password: 'eski123' });
await cagir('dogrulamaKoduGonder', { eposta: E3, amac: 'dogrulama' });
const kod3 = await gelenKod(E3);
const yanlis3 = kod3 === '111111' ? '222222' : '111111';
for (let i = 0; i < 5; i++) await cagir('dogrulamaKoduKontrol', { eposta: E3, amac: 'dogrulama', kod: yanlis3 });
r = await cagir('dogrulamaKoduKontrol', { eposta: E3, amac: 'dogrulama', kod: kod3 });
sonuc('5 yanlıştan sonra doğru kod da kilitli', r?.hata === 'RESOURCE_EXHAUSTED', r);

// ═══ 3. Şifre yenileme ══════════════════════════════════════════════════════
console.log('\nŞifre yenileme');
const E2 = 'unutkan@ornek.com';
const k2 = await auth.createUser({ email: E2, password: 'eski123', emailVerified: false });
r = await cagir('dogrulamaKoduGonder', { eposta: E2, amac: 'sifre' });
const kod2 = await gelenKod(E2);
sonuc('şifre kodu gönderildi', r?.gonderildi === true && /^\d{6}$/.test(kod2 ?? ''), { r, kod2 });
r = await cagir('sifreyiYenile', { eposta: E2, kod: kod2, yeniSifre: 'yeni1234' });
sonuc('kod onaylanmadan şifre değişmez', r?.hata === 'NOT_FOUND', r);
r = await cagir('dogrulamaKoduKontrol', { eposta: E2, amac: 'sifre', kod: kod2 });
sonuc('şifre kodu doğru', r?.dogru === true, r);
r = await cagir('sifreyiYenile', { eposta: E2, kod: kod2, yeniSifre: '123' });
sonuc('kısa şifre reddedildi', r?.hata === 'INVALID_ARGUMENT', r);
r = await cagir('sifreyiYenile', { eposta: E2, kod: kod2, yeniSifre: 'yeni1234' });
sonuc('şifre yenilendi', r?.tamam === true, r);
sonuc('yeni şifreyle giriş', await sifreDogru(E2, 'yeni1234'));
sonuc('eski şifre artık geçmez', !(await sifreDogru(E2, 'eski123')));
sonuc('adres de doğrulanmış sayıldı', (await auth.getUser(k2.uid)).emailVerified === true);
r = await cagir('sifreyiYenile', { eposta: E2, kod: kod2, yeniSifre: 'baska999' });
sonuc('kod bir kez kullanılır', r?.hata === 'NOT_FOUND', r);

// Kayıtlı olmayan adres: "hesap yok" der, e-posta gitmez.
r = await cagir('dogrulamaKoduGonder', { eposta: 'yok@ornek.com', amac: 'sifre' });
sonuc('kayıtsız adres "hesap yok" der',
  r?.hata === 'FAILED_PRECONDITION' && r.ayrinti?.neden === 'hesapYok', r);
sonuc('kayıtsız adrese e-posta gitmedi', (await gelenKod('yok@ornek.com')) === undefined);
r = await cagir('dogrulamaKoduGonder', { eposta: 'bozuk', amac: 'sifre' });
sonuc('bozuk adres reddedildi', r?.hata === 'INVALID_ARGUMENT', r);

console.log(`\nGEÇEN: ${gecen}   SORUNLU: ${sorunlar.length}`);
for (const s of sorunlar) console.log('  ✗ ' + s);
process.exit(sorunlar.length ? 1 : 0);
