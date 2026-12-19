import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  sadeMetin, aramaAnahtarlari, ayniListe, yuvarla, saticiPuani,
  uyusmazlikOzeti, erisimIcerigi, talepGecisi, talepOzeti, UYARI_ESIGI,
} from '../notlar.js';
import { notTalebiReddedildi } from '../bildirim.js';

test('sade metin uygulamadaki Turkce.aramaAnahtari ile aynı', () => {
  // Bu beklentiler test/ders_notu_test.dart içinde de aynen var.
  assert.equal(sadeMetin('Fizik-1 FİNAL Notları'), 'fizik 1 final notlari');
  assert.equal(sadeMetin('IŞIK ve Işık'), 'isik ve isik');
  assert.equal(sadeMetin('  Çağrı   ŞÜKRÜ  '), 'cagri sukru');
  assert.equal(sadeMetin('Atatürk Üniversitesi'), 'ataturk universitesi');
  assert.equal(sadeMetin(null), '');
});

test('arama anahtarları ön ekleri içerir ve sabit sıradadır', () => {
  const a = aramaAnahtarlari({ baslik: 'Fizik Final', ders: 'Fizik 1', etiketler: ['Vize'] });
  for (const k of ['fi', 'fiz', 'fizik', 'final', 'vi', 'vize', '1']) assert.ok(a.includes(k), k);
  assert.ok(!a.includes('f'), 'tek harfli ön ek yok');
  assert.deepEqual(a, [...a].sort());
  assert.equal(new Set(a).size, a.length);
  assert.deepEqual(aramaAnahtarlari({ ders: 'Fizik 1', baslik: 'Fizik Final', etiketler: ['Vize'] }), a);
});

test('çok uzun kelime de tam haliyle aranabilir, toplam sınırlı', () => {
  const a = aramaAnahtarlari({ baslik: 'elektromanyetizmanınuygulamalari' });
  assert.ok(a.includes('elektromanyetiz'));
  assert.ok(a.includes('elektromanyetizmaninuygulamalari'));
  const cok = aramaAnahtarlari({ etiketler: Array.from({ length: 80 }, (_, i) => `kelime${i}uzunca`) });
  assert.ok(cok.length <= 200);
});

test('boş not', () => {
  assert.deepEqual(aramaAnahtarlari({}), []);
  assert.deepEqual(aramaAnahtarlari(null), []);
  assert.ok(ayniListe([], []));
  assert.ok(!ayniListe(['a'], undefined));
});

test('puan yuvarlama ve satıcı puanı', () => {
  assert.equal(yuvarla(4.26), 4.3);
  assert.equal(yuvarla(0), 0);
  assert.equal(yuvarla(NaN), 0);
  assert.deepEqual(saticiPuani([
    { degerlendirmeSayisi: 3, degerlendirmeOrt: 5 },
    { degerlendirmeSayisi: 1, degerlendirmeOrt: 1 },
    { degerlendirmeSayisi: 0, degerlendirmeOrt: 0 },
    {},
  ]), { degerlendirmeSayisi: 4, degerlendirmeOrt: 4 });
  assert.deepEqual(saticiPuani([]), { degerlendirmeSayisi: 0, degerlendirmeOrt: 0 });
});

test('uyuşmazlık: aynı alıcı aynı not için tek sayılır, geçersizler sayılmaz', () => {
  const k = (b, n, durum = 'acik') => ({ buyerUid: b, noteId: n, durum });
  assert.deepEqual(uyusmazlikOzeti([k('a', '1'), k('a', '1'), k('a', '1')]), { uyusmazlikSayisi: 1, uyariVar: false });
  assert.deepEqual(uyusmazlikOzeti([k('a', '1'), k('b', '1'), k('c', '2', 'gecersiz')]), { uyusmazlikSayisi: 2, uyariVar: false });
  const uc = uyusmazlikOzeti([k('a', '1'), k('b', '1'), k('a', '2')]);
  assert.equal(uc.uyusmazlikSayisi, UYARI_ESIGI);
  assert.equal(uc.uyariVar, true);
});

test('erişim içeriği: özel belge, eski satıcı kopyası', () => {
  assert.deepEqual(erisimIcerigi({ url: 'p', resimler: ['r1', '', 'r2'] }, null), { pdfUrl: 'p', resimler: ['r1', 'r2'] });
  assert.deepEqual(erisimIcerigi(null, { url: 'eski' }), { pdfUrl: 'eski' });
  assert.deepEqual(erisimIcerigi({ resimler: ['r'] }, undefined), { resimler: ['r'] });
  assert.deepEqual(erisimIcerigi(null, null), {});
});

test('talep geçişleri', () => {
  assert.deepEqual(talepGecisi(null, { durum: 'bekliyor' }), { erisimVer: false, erisimiGeriAl: false, degisti: true });
  assert.deepEqual(talepGecisi({ durum: 'bekliyor' }, { durum: 'onaylandi' }), { erisimVer: true, erisimiGeriAl: false, degisti: true });
  assert.deepEqual(talepGecisi({ durum: 'onaylandi' }, { durum: 'onaylandi' }), { erisimVer: false, erisimiGeriAl: false, degisti: false });
  assert.deepEqual(talepGecisi({ durum: 'onaylandi' }, null), { erisimVer: false, erisimiGeriAl: true, degisti: true });
  assert.deepEqual(talepGecisi({ durum: 'onaylandi' }, { durum: 'bekliyor' }).erisimiGeriAl, true);
});

test('alıcının talep özeti', () => {
  const o = talepOzeti({ baslik: 'Fizik', ders: 'Fiz 1', userId: 's', userAd: 'Ali', fiyat: 50, notTuru: 'metin', resimler: ['r0'] },
    { durum: 'onaylandi' }, 'n1');
  assert.deepEqual(o, { notId: 'n1', durum: 'onaylandi', baslik: 'Fizik', ders: 'Fiz 1', kapak: 'r0',
    notTuru: 'metin', fiyat: 50, saticiUid: 's', saticiAd: 'Ali' });
  assert.equal(talepOzeti({ kapakResmiUrl: 'k', previewResimler: ['p'] }, null, 'n').kapak, 'k');
  assert.equal(talepOzeti({}, {}, 'n').fiyat, null);
});

test('reddedilen talep bildirimi yalnızca bekleyen talepten', () => {
  const not = { userId: 's', baslik: 'Fizik' };
  const alici = { pushToken: 'pt' };
  const g = notTalebiReddedildi({ notId: 'n', aliciUid: 'b', once: { durum: 'bekliyor' }, sonra: { durum: 'reddedildi' }, not, alici });
  assert.equal(g.headings.tr, 'Not talebin hakkında');
  assert.deepEqual(g.data, { type: 'notErisim', noteId: 'n' });
  assert.equal(notTalebiReddedildi({ notId: 'n', aliciUid: 'b', once: { durum: 'onaylandi' }, sonra: { durum: 'reddedildi' }, not, alici }), null);
});
