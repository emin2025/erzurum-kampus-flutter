import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  kodUret, kodOzeti, kodEsit, gonderimIzni, ipIzni, kodDurumu, epostaIcerigi,
  epostaAnahtari, epostaGecerli, istemciIp, BEKLEME_SN, SAATLIK_GONDERIM, IP_SAATLIK, EN_FAZLA_DENEME,
} from '../dogrulama_kodu.js';

const DK = 60 * 1000;

test('kod 6 hane, baştaki sıfırlar korunur', () => {
  for (let i = 0; i < 2000; i++) assert.match(kodUret(), /^\d{6}$/);
});

test('özet tuza bağlı ve karşılaştırma doğru', () => {
  assert.notEqual(kodOzeti('123456', 'a'), kodOzeti('123456', 'b'));
  const o = kodOzeti('012345', 't');
  assert.equal(kodEsit('012345', 't', o), true);
  assert.equal(kodEsit('12345', 't', o), false);
  assert.equal(kodEsit('012346', 't', o), false);
  assert.equal(kodEsit(null, 't', o), false);
});

test('adres anahtarı büyük/küçük harf ve boşluktan bağımsız', () => {
  assert.equal(epostaAnahtari(' Ali@Ornek.com '), epostaAnahtari('ali@ornek.com'));
  assert.equal(epostaGecerli('ali@ornek.com'), true);
  assert.equal(epostaGecerli('ali@ornek'), false);
});

test('30 sn bekleme ve saatlik sınır', () => {
  const t = 10_000_000;
  assert.deepEqual(gonderimIzni(null, t), { izin: true });
  assert.deepEqual(gonderimIzni({ gonderimler: [t - 10_000] }, t), { izin: false, bekle: BEKLEME_SN - 10 });
  assert.deepEqual(gonderimIzni({ gonderimler: [t - BEKLEME_SN * 1000] }, t), { izin: true });
  const bes = Array.from({ length: SAATLIK_GONDERIM }, (_, i) => t - (50 - i * 5) * DK);
  const r = gonderimIzni({ gonderimler: bes }, t);
  assert.equal(r.izin, false);
  assert.equal(r.bekle, 10 * 60);
  // Bir saatten eski gönderimler sayılmaz.
  assert.deepEqual(gonderimIzni({ gonderimler: bes.map((a) => a - 61 * DK) }, t), { izin: true });
});

test('IP sınırı', () => {
  const t = 5_000_000;
  const dolu = Array.from({ length: IP_SAATLIK }, (_, i) => t - i * 1000);
  assert.equal(ipIzni({ anlar: dolu }, t).izin, false);
  const r = ipIzni({ anlar: dolu.slice(1) }, t);
  assert.equal(r.izin, true);
  assert.equal(r.anlar.length, IP_SAATLIK);
});

test('istemci IP: sahte X-Forwarded-For işe yaramaz', () => {
  const ist = (h) => ({ headers: { 'x-forwarded-for': h }, ip: '9.9.9.9' });
  assert.equal(istemciIp(ist('1.1.1.1, 88.2.3.4')), '88.2.3.4');
  assert.equal(istemciIp(ist('7.7.7.7,88.2.3.4')), '88.2.3.4');
  assert.equal(istemciIp(ist('88.2.3.4')), '88.2.3.4');
  assert.equal(istemciIp({ headers: {}, socket: { remoteAddress: '127.0.0.1' } }), '127.0.0.1');
  assert.equal(istemciIp(undefined), null);
});

test('kod durumu: doğru, yanlış, süre, kilit, amaç', () => {
  const t = 1_000_000;
  const kayit = { amac: 'sifre', tuz: 's', ozet: kodOzeti('654321', 's'), sonKullanma: t + DK, deneme: 0 };
  assert.deepEqual(kodDurumu(kayit, { kod: '654321', amac: 'sifre', simdi: t }), { durum: 'dogru' });
  assert.deepEqual(kodDurumu(kayit, { kod: '654320', amac: 'sifre', simdi: t }),
    { durum: 'yanlis', kalan: EN_FAZLA_DENEME - 1 });
  assert.deepEqual(kodDurumu(kayit, { kod: 'abc', amac: 'sifre', simdi: t }).durum, 'yanlis');
  assert.deepEqual(kodDurumu(kayit, { kod: '654321', amac: 'dogrulama', simdi: t }), { durum: 'yok' });
  assert.deepEqual(kodDurumu(kayit, { kod: '654321', amac: 'sifre', simdi: t + 2 * DK }), { durum: 'sure' });
  assert.deepEqual(kodDurumu({ ...kayit, deneme: EN_FAZLA_DENEME }, { kod: '654321', amac: 'sifre', simdi: t }),
    { durum: 'kilit' });
  assert.deepEqual(kodDurumu(null, { kod: '654321', amac: 'sifre', simdi: t }), { durum: 'yok' });
});

test('e-posta içeriği kodu ve amacı taşır', () => {
  const d = epostaIcerigi('042917', 'dogrulama');
  assert.match(d.konu, /^042917 — /);
  assert.match(d.html, /042917/);
  assert.match(d.metin, /doğrulamak/);
  assert.match(epostaIcerigi('111111', 'sifre').metin, /Şifreni yenilemek/);
});
