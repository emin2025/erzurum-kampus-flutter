import { test } from 'node:test';
import assert from 'node:assert/strict';

import { nesneYolu, kucukYolu, kucukPlani, ayniHarita } from '../kucuk_resim.js';

const B = 'https://firebasestorage.googleapis.com/v0/b/kova/o/';
const url = (yol, jeton = 't') => `${B}${encodeURIComponent(yol)}?alt=media&token=${jeton}`;
const SAHIP = 'u1';
const asil = (ad) => `post_images/${SAHIP}_ilan/${ad}`;

test('bağlantıdan depo yolu', () => {
  assert.equal(nesneYolu(url('post_images/u1_a/x_0.jpg')), 'post_images/u1_a/x_0.jpg');
  assert.equal(nesneYolu('https://lh3.googleusercontent.com/a/b'), null);
  assert.equal(nesneYolu(`${B}${encodeURIComponent('post_images/../x.jpg')}`), null);
  assert.equal(nesneYolu(42), null);
});

test('küçük yol aynı klasörde _k.jpg', () => {
  assert.equal(kucukYolu('post_images/u1_a/x_0.jpg'), 'post_images/u1_a/x_0_k.jpg');
  assert.equal(kucukYolu('post_images/u1_a/x_0.JPEG'), 'post_images/u1_a/x_0_k.jpg');
  assert.equal(kucukYolu('post_images/u1_a/x_0'), 'post_images/u1_a/x_0_k.jpg');
});

test('yeni ilan: bütün fotoğraflar üretilir', () => {
  const p = kucukPlani(null, { resimler: [url(asil('a_0.jpg')), url(asil('b_1.jpg'))] }, SAHIP);
  assert.deepEqual(p.uret.map((u) => u.ad), ['a_0.jpg', 'b_1.jpg']);
  assert.deepEqual(p.silinecek, []);
  assert.equal(p.degisti, true);
});

test('hepsi hazırsa hiçbir şey yapılmaz (kendi yazdığı tetiklemede döngü yok)', () => {
  const belge = {
    resimler: [url(asil('a_0.jpg'))],
    kucukResimler: { 'a_0.jpg': url(asil('a_0_k.jpg')) },
  };
  const p = kucukPlani(belge, belge, SAHIP);
  assert.deepEqual(p.uret, []);
  assert.deepEqual(p.silinecek, []);
  assert.equal(p.degisti, false);
});

test('düzenlemede çıkarılan fotoğrafın küçüğü silinir, sıra değişimi bir şey üretmez', () => {
  const k = { 'a_0.jpg': url(asil('a_0_k.jpg')), 'b_1.jpg': url(asil('b_1_k.jpg')) };
  const once = { resimler: [url(asil('a_0.jpg')), url(asil('b_1.jpg'))], kucukResimler: k };
  const sonra = { resimler: [url(asil('b_1.jpg'))], kucukResimler: k };
  const p = kucukPlani(once, sonra, SAHIP);
  assert.deepEqual(p.uret, []);
  assert.deepEqual(p.silinecek, [asil('a_0_k.jpg')]);
  assert.deepEqual(Object.keys(p.kalan), ['b_1.jpg']);
  assert.equal(p.degisti, true);
});

test('ilan silinince bütün küçükler silinir', () => {
  const once = {
    resimler: [url(asil('a_0.jpg'))],
    kucukResimler: { 'a_0.jpg': url(asil('a_0_k.jpg')) },
  };
  const p = kucukPlani(once, null, SAHIP);
  assert.deepEqual(p.silinecek, [asil('a_0_k.jpg')]);
});

test('başkasının dosyası ne okunur ne silinir', () => {
  const yabanci = 'post_images/baska_ilan/z_0.jpg';
  const p = kucukPlani(
    { kucukResimler: { 'z.jpg': url('post_images/baska_ilan/z_0_k.jpg'), 'p.jpg': url('profil_images/x_.jpg') } },
    { resimler: [url(yabanci)], kucukResimler: {} },
    SAHIP,
  );
  assert.deepEqual(p.uret, []);
  assert.deepEqual(p.silinecek, []);
});

test('bozuk harita değerleri yok sayılır', () => {
  const p = kucukPlani(null, { resimler: [url(asil('a_0.jpg'))], kucukResimler: { 'a_0.jpg': 5 } }, SAHIP);
  assert.deepEqual(p.uret.map((u) => u.ad), ['a_0.jpg']);
  const q = kucukPlani(null, { resimler: 'x', kucukResimler: [1] }, SAHIP);
  assert.deepEqual(q.uret, []);
  assert.equal(q.degisti, false);
});

test('aynı harita karşılaştırması', () => {
  assert.equal(ayniHarita({ a: '1' }, { a: '1' }), true);
  assert.equal(ayniHarita({ a: '1' }, { a: '2' }), false);
  assert.equal(ayniHarita({}, { a: '1' }), false);
});
