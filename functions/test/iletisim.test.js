import test from 'node:test';
import assert from 'node:assert/strict';
import { tasinacaklar } from '../iletisim.js';

test('eski sürüm kaydı: e-posta ve telefon taşınır', () => {
  assert.deepEqual(
    tasinacaklar({ ad: 'Ali', email: ' ali@ornek.edu.tr ', telefon: '+905551234567' }),
    {
      ozel: { email: 'ali@ornek.edu.tr', telefon: '+905551234567' },
      silinecek: ['email', 'telefon'],
    },
  );
});

test('sahibinin görünür yaptığı numara yerinde kalır', () => {
  assert.equal(tasinacaklar({ telefon: '0555 123 45 67', telefonGorunur: true }), null);
  assert.deepEqual(
    tasinacaklar({ email: 'a@b.co', telefon: '0555 123 45 67', telefonGorunur: true }),
    { ozel: { email: 'a@b.co' }, silinecek: ['email'] },
  );
});

test('yalnızca kesin izin görünür sayılır', () => {
  for (const telefonGorunur of [undefined, false, 'true', 1, null]) {
    assert.deepEqual(tasinacaklar({ telefon: '1', telefonGorunur })?.silinecek, ['telefon']);
  }
});

test('boş alanlar: e-posta alanı silinir, boş değer taşınmaz', () => {
  assert.deepEqual(tasinacaklar({ email: null, telefon: '' }), { ozel: {}, silinecek: ['email'] });
  assert.equal(tasinacaklar({ ad: 'Ali', telefon: '' }), null);
  assert.equal(tasinacaklar({}), null);
  assert.equal(tasinacaklar(undefined), null);
});
