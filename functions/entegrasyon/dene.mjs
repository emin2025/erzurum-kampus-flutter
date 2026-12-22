// Emülatörde ders notu tetikleyicilerinin uçtan uca denemesi.


import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

initializeApp({ projectId: 'demo-kampus', storageBucket: 'demo-kampus.appspot.com' });
const db = getFirestore();
const kova = getStorage().bucket();

let gecen = 0; const sorunlar = [];
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
async function olmali(ad, kosul, sure = 20000) {
  const bitis = Date.now() + sure;
  let son;
  while (Date.now() < bitis) {
    try { son = await kosul(); if (son === true) { gecen++; console.log('  ✓ ' + ad); return; } } catch (e) { son = e.message; }
    await bekle(400);
  }
  sorunlar.push(`${ad} (son: ${JSON.stringify(son)})`); console.log('  ✗ ' + ad, son);
}
const veri = async (yol) => (await db.doc(yol).get()).data();
const var_ = async (yol) => (await db.doc(yol).get()).exists;
const dosyaVar = async (yol) => (await kova.file(yol).exists())[0];

const A = 'satici', B = 'alici', C = 'alici2', D = 'silinen', N = 'not1';
await db.doc(`users/${A}`).set({ ad: 'Satıcı', soyad: 'A' });
for (const u of [B, C, 'x1', 'x2']) await db.doc(`users/${u}`).set({ ad: u });

// 0. İletişim bilgisi: eski sürümle açılan hesap
await db.doc('users/eskiSurum').set({ ad: 'Eski', email: 'eski@ornek.edu.tr', telefon: '+905551234567', pushToken: 'p' });
await db.doc('users/yeniSurum').set({ ad: 'Yeni', telefon: '0555 000 00 00', telefonGorunur: true });
await olmali('eski sürüm hesabında e-posta ve telefon özel belgeye taşındı', async () => {
  const o = await veri('users/eskiSurum/ozel/iletisim'); const a = await veri('users/eskiSurum');
  return o?.email === 'eski@ornek.edu.tr' && o.telefon === '+905551234567'
    && !('email' in a) && !('telefon' in a) && a.ad === 'Eski' && a.pushToken === 'p'; });
await olmali('görünür yapılan numara yerinde kalır', async () =>
  (await veri('users/yeniSurum')).telefon === '0555 000 00 00' && !(await var_('users/yeniSurum/ozel/iletisim')));

// 1. Satılık fotoğraf notu
await db.doc(`notes/${N}`).set({ userId: A, userAd: 'Satıcı A', baslik: 'Fizik Final Özeti', ders: 'Fizik 1',
  paylasimTuru: 'satis', notTuru: 'metin', resimler: ['onizleme'], kilitliResimSayisi: 2, fiyat: 50,
  timestamp: FieldValue.serverTimestamp() });
await db.doc(`notes/${N}/private/dosya`).set({ resimler: ['k1', 'k2'] });
await kova.file(`notes/${A}/${N}/resim_0.jpg`).save('x');
await kova.file(`notes/${A}/${N}/kilitli/resim_1.jpg`).save('x');
await olmali('arama anahtarları yazıldı', async () => (await veri(`notes/${N}`)).aramaAnahtarlari?.includes('fiz'));

// 2. Beğeni
await db.doc(`notes/${N}/likes/${B}`).set({ ts: 1 });
await db.doc(`notes/${N}/likes/${C}`).set({ ts: 1 });
await olmali('beğeni sayısı 2', async () => (await veri(`notes/${N}`)).begeniSayisi === 2);
await db.doc(`notes/${N}/likes/${C}`).delete();
await olmali('beğeni geri alınınca 1', async () => (await veri(`notes/${N}`)).begeniSayisi === 1);

// 3. Talep → onay → erişim
await db.doc(`notes/${N}/talepler/${B}`).set({ durum: 'bekliyor', userAd: B, timestamp: FieldValue.serverTimestamp() });
await db.doc(`notes/${N}/talepler/${C}`).set({ durum: 'bekliyor', userAd: C, timestamp: FieldValue.serverTimestamp() });
await olmali('bekleyen talep 2', async () => (await veri(`notes/${N}`)).talepSayisi === 2);
await olmali('alıcının listesinde bekliyor', async () => (await veri(`users/${B}/notTaleplerim/${N}`))?.durum === 'bekliyor');
await db.doc(`notes/${N}/talepler/${B}`).update({ durum: 'onaylandi' });
await olmali('onaylanan alıcıya kilitli fotoğraflar verildi', async () =>
  JSON.stringify((await veri(`notes/${N}/onaylananlar/${B}`))?.resimler) === '["k1","k2"]');
await olmali('alıcının erişim listesi', () => var_(`users/${B}/erisimNotlari/${N}`));
await olmali('satış 1, bekleyen 1', async () => { const n = await veri(`notes/${N}`); return n.satisSayisi === 1 && n.talepSayisi === 1; });
await olmali('alıcının listesinde onaylandı + başlık', async () => {
  const o = await veri(`users/${B}/notTaleplerim/${N}`); return o?.durum === 'onaylandi' && o.baslik === 'Fizik Final Özeti' && o.kapak === 'onizleme'; });
await db.doc(`notes/${N}/talepler/${C}`).update({ durum: 'reddedildi' });
await olmali('reddedince bekleyen 0, erişim yok', async () =>
  (await veri(`notes/${N}`)).talepSayisi === 0 && !(await var_(`notes/${N}/onaylananlar/${C}`)));
await db.doc(`notes/${N}/talepler/${C}`).delete();
await olmali('geri çekilen talep alıcının listesinden düştü', async () => !(await var_(`users/${C}/notTaleplerim/${N}`)));

// 4. Değerlendirme
await db.doc(`notes/${N}/degerlendirmeler/${B}`).set({ yildiz: 4, yorum: 'iyi' });
await olmali('not puanı 4 (1 kişi)', async () => { const n = await veri(`notes/${N}`); return n.degerlendirmeOrt === 4 && n.degerlendirmeSayisi === 1; });
await olmali('satıcı puanı 4', async () => (await veri(`users/${A}`)).degerlendirmeOrt === 4);

// 5. Uyuşmazlık: aynı alıcı iki kez tek sayılır; 3 farklı kayıtta uyarı
for (const [b, n] of [[B, N], [B, N], ['x1', N]]) await db.collection('uyusmazliklar').add({ buyerUid: b, sellerUid: A, noteId: n, durum: 'acik' });
await olmali('uyuşmazlık 2, uyarı yok', async () => { const u = await veri(`users/${A}`); return u.uyusmazlikSayisi === 2 && u.uyariVar === false; });
await db.collection('uyusmazliklar').add({ buyerUid: 'x2', sellerUid: A, noteId: N, durum: 'acik' });
await olmali('3. farklı kayıtta uyarı', async () => (await veri(`users/${A}`)).uyariVar === true);

// 6. Not silinince her şey temizlenir
await db.doc(`notes/${N}`).delete();
await olmali('alt kayıtlar silindi', async () => (await db.collection(`notes/${N}/talepler`).get()).empty
  && (await db.collection(`notes/${N}/onaylananlar`).get()).empty && !(await var_(`notes/${N}/private/dosya`)));
await olmali('alıcıların listeleri temizlendi', async () => !(await var_(`users/${B}/notTaleplerim/${N}`)) && !(await var_(`users/${B}/erisimNotlari/${N}`)));
await olmali('dosyalar silindi', async () => !(await dosyaVar(`notes/${A}/${N}/resim_0.jpg`)) && !(await dosyaVar(`notes/${A}/${N}/kilitli/resim_1.jpg`)));

// 7. Hesap silme bekletmesindeki notun dosyalarına dokunulmaz
await db.doc(`silinenHesaplar/${D}`).set({ durum: 'beklemede' });
await db.doc(`notes/not2`).set({ userId: D, baslik: 'Arşiv' });
await kova.file(`notes/${D}/not2/not.pdf`).save('x');
await bekle(1500);
await db.doc(`notes/not2`).delete();
await bekle(6000);
await olmali('arşivdeki notun dosyası duruyor', () => dosyaVar(`notes/${D}/not2/not.pdf`), 2000);

console.log(`\nGEÇEN: ${gecen}   SORUNLU: ${sorunlar.length}`);
for (const s of sorunlar) console.log('  ✗ ' + s);
process.exit(sorunlar.length ? 1 : 0);
