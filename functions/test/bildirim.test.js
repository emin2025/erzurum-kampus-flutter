import { test } from 'node:test';
import assert from 'node:assert/strict';

import {
  kisalt, adSoyad, ilkAd, tekrarAnahtari, UYGULAMA_ID, DESTEK_UID,
  sohbetBildirimi, notTalebiKarsilandi, notaTalepGeldi, notTalebiOnaylandi,
} from '../bildirim.js';
import { yetkiBasligi, gonder } from '../onesignal.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const ali = { ad: 'Ali', soyad: 'Yılmaz', pushToken: 'pt-ali' };
const ayse = { ad: 'Ayşe', soyad: 'Demir', pushToken: 'pt-ayse' };
const metinMesaji = (ek = {}) => ({
  senderId: 'a', receiverId: 'b', message: 'Selam, kitap duruyor mu?',
  messageType: 'text', sunucuBildirimi: true, ...ek,
});
const sohbet = (ek = {}, alici = ayse) =>
  sohbetBildirimi({ sohbetId: 'a_b', mesajId: 'm1', mesaj: metinMesaji(ek), gonderen: ali, alici });

test('kısaltma emojiyi bölmez', () => {
  assert.equal(kisalt('  merhaba   dünya '), 'merhaba dünya');
  const uzun = '😀'.repeat(200);
  const k = kisalt(uzun, 10);
  assert.equal(Array.from(k).length, 10);
  assert.ok(k.endsWith('…'));
  assert.ok(!k.includes('\uFFFD'));
});

test('ad soyad ve ilk ad', () => {
  assert.equal(adSoyad(ali), 'Ali Yılmaz');
  assert.equal(adSoyad({ tamAd: 'Can Er' }), 'Can Er');
  assert.equal(adSoyad(null), '');
  assert.equal(ilkAd({ ad: 'Ayşe Nur', soyad: 'Kaya' }), 'Ayşe');
});

test('tekrar anahtarı sabit ve geçerli bir UUID', () => {
  assert.match(tekrarAnahtari('x'), UUID);
  assert.equal(tekrarAnahtari('x'), tekrarAnahtari('x'));
  assert.notEqual(tekrarAnahtari('x'), tekrarAnahtari('y'));
});

test('metin mesajı bildirimi', () => {
  const g = sohbet();
  assert.equal(g.app_id, UYGULAMA_ID);
  assert.deepEqual(g.include_subscription_ids, ['pt-ayse']);
  assert.equal(g.headings.tr, 'Ali Yılmaz');
  assert.equal(g.contents.tr, 'Selam, kitap duruyor mu?');
  assert.deepEqual(g.data, { type: 'chat', senderUserId: 'a' });
  assert.equal(g.collapse_id, 'a_b');
  assert.match(g.idempotency_key, UUID);
});

test('eski sürümden gelen mesaj (işaretsiz) sunucudan gönderilmez', () => {
  assert.equal(sohbet({ sunucuBildirimi: undefined }), null);
});

test('alıcı sohbetteyken gönderilmez; uygulama kapalıysa gönderilir', () => {
  assert.equal(sohbet({}, { ...ayse, activeChat: 'a_b', isOnline: true }), null);
  assert.notEqual(sohbet({}, { ...ayse, activeChat: 'a_b', isOnline: false }), null);
  assert.notEqual(sohbet({}, { ...ayse, activeChat: 'baska', isOnline: true }), null);
});

test('bildirim adresi olmayan, silinmiş ya da kendine yazan', () => {
  assert.equal(sohbet({}, { ad: 'X' }), null);
  assert.equal(sohbet({}, null), null);
  assert.equal(sohbet({ receiverId: 'a' }), null);
  assert.equal(sohbet({ recalled: true }), null);
});

test('resim ve ilan kartı içerikleri', () => {
  assert.equal(sohbet({ messageType: 'image', message: '' }).contents.tr, '📷 Resim gönderdi');
  assert.equal(
    sohbet({ messageType: 'teklif', postTeklif: { baslik: 'Masa lambası', tur: 'Bağış' } }).contents.tr,
    'Bağış: Masa lambası');
  assert.equal(
    sohbet({ messageType: 'teklif', postTeklif: { baslik: 'Kitap' } }).contents.tr,
    'Teklif: Kitap');
  assert.equal(sohbet({ message: '   ' }).contents.tr, 'Yeni mesaj');
});

test('gönderenin adı yoksa "Yeni Mesaj"', () => {
  const g = sohbetBildirimi({ sohbetId: 'a_b', mesajId: 'm', mesaj: metinMesaji(), gonderen: null, alici: ayse });
  assert.equal(g.headings.tr, 'Yeni Mesaj');
});

test('kayıp eşya kartı: isimle hitap ve ilana yönlendirme', () => {
  const g = sohbet({ messageType: 'kayipEsyaAdmin', postId: 'ilan1', senderId: DESTEK_UID, receiverId: 'b' });
  assert.equal(g.headings.tr, 'Eşyan bulunmuş olabilir 🎉');
  assert.equal(g.contents.tr, 'Ayşe, üzerinde senin adın yazan bir eşya bulundu. Hemen ilana göz at.');
  assert.deepEqual(g.data, { type: 'kayipEsya', postId: 'ilan1' });
  assert.equal(g.collapse_id, undefined);
  assert.equal(sohbet({ messageType: 'kayipEsyaAdmin', postId: '', senderId: DESTEK_UID }), null);
});

test('destek hesabı dışından gelen kayıp kartı taklit edilemez', () => {
  const g = sohbet({ messageType: 'kayipEsyaAdmin', postId: 'ilan1', message: 'Tıkla kazan' });
  assert.equal(g.headings.tr, 'Ali Yılmaz');
  assert.equal(g.contents.tr, 'Tıkla kazan');
  assert.deepEqual(g.data, { type: 'chat', senderUserId: 'a' });
});

test('not talebi karşılandı', () => {
  const sonra = { durum: 'karsilandi', userId: 'b', karsilayanUserId: 'a', karsilayanNoteId: 'n1', dersAdi: 'Kimya', sunucuBildirimi: true };
  const g = notTalebiKarsilandi({ talepId: 't1', once: { durum: 'bekliyor' }, sonra, talepEden: ayse });
  assert.equal(g.contents.tr, '"Kimya" için not talebin karşılandı. Hemen göz at!');
  assert.deepEqual(g.data, { type: 'noteTalep', noteId: 'n1' });
  assert.equal(notTalebiKarsilandi({ talepId: 't1', once: { durum: 'karsilandi' }, sonra, talepEden: ayse }), null, 'tekrar');
  assert.equal(notTalebiKarsilandi({ talepId: 't1', once: {}, sonra: { ...sonra, sunucuBildirimi: undefined }, talepEden: ayse }), null, 'eski sürüm');
  assert.equal(notTalebiKarsilandi({ talepId: 't1', once: {}, sonra: { ...sonra, karsilayanUserId: 'b' }, talepEden: ayse }), null, 'kendi talebi');
  assert.equal(notTalebiKarsilandi({ talepId: 't1', once: {}, sonra, talepEden: { ad: 'X' } }), null, 'adres yok');
});

test('nota erişim talebi satıcıya gider', () => {
  const not = { userId: 's', baslik: 'Fizik 1 Final' };
  const g = notaTalepGeldi({ notId: 'n1', aliciUid: 'b', once: null, sonra: { durum: 'bekliyor', userAd: 'Ayşe Demir' }, not, satici: ali });
  assert.deepEqual(g.include_subscription_ids, ['pt-ali']);
  assert.equal(g.contents.tr, 'Ayşe Demir, "Fizik 1 Final" notuna erişmek istiyor.');
  assert.deepEqual(g.data, { type: 'notTalebi', noteId: 'n1' });
  // Reddedildikten sonra yeniden istenirse yine gider.
  assert.notEqual(notaTalepGeldi({ notId: 'n1', aliciUid: 'b', once: { durum: 'reddedildi' }, sonra: { durum: 'bekliyor' }, not, satici: ali }), null);
  assert.equal(notaTalepGeldi({ notId: 'n1', aliciUid: 'b', once: { durum: 'bekliyor' }, sonra: { durum: 'bekliyor' }, not, satici: ali }), null);
  assert.equal(notaTalepGeldi({ notId: 'n1', aliciUid: 's', once: null, sonra: { durum: 'bekliyor' }, not, satici: ali }), null, 'kendi notu');
});

test('onaylanan talep alıcıya gider', () => {
  const not = { userId: 's', baslik: 'Fizik 1 Final' };
  const g = notTalebiOnaylandi({ notId: 'n1', aliciUid: 'b', once: { durum: 'bekliyor' }, sonra: { durum: 'onaylandi' }, not, alici: ayse });
  assert.equal(g.headings.tr, 'Talebin onaylandı 🎉');
  assert.equal(g.contents.tr, '"Fizik 1 Final" notuna artık erişebilirsin.');
  assert.deepEqual(g.data, { type: 'notErisim', noteId: 'n1' });
  assert.equal(notTalebiOnaylandi({ notId: 'n1', aliciUid: 'b', once: { durum: 'onaylandi' }, sonra: { durum: 'onaylandi' }, not, alici: ayse }), null);
});

test('yetki başlığı anahtar türüne göre', () => {
  assert.equal(yetkiBasligi('os_v2_app_abc'), 'Key os_v2_app_abc');
  assert.equal(yetkiBasligi('eskiAnahtar'), 'Basic eskiAnahtar');
});

test('gönderim: başarı, abone değil, ret ve ağ hatası çökertmez', async () => {
  const sahte = (durum, govde) => async () => new Response(govde, { status: durum });
  assert.deepEqual(await gonder({ data: {} }, 'os_v2_x', { fetchImpl: sahte(200, '{"id":"abc"}') }), { gonderildi: true, durum: 200 });
  assert.deepEqual(await gonder({ data: {} }, 'os_v2_x', { fetchImpl: sahte(200, '{"id":"","errors":["All included players are not subscribed"]}') }), { gonderildi: false, durum: 200 });
  assert.deepEqual(await gonder({ data: {} }, 'os_v2_x', { fetchImpl: sahte(403, 'yetki yok') }), { gonderildi: false, durum: 403 });
  assert.deepEqual(await gonder({ data: {} }, 'os_v2_x', { fetchImpl: async () => { throw new Error('ağ'); } }), { gonderildi: false, durum: 0 });
  assert.deepEqual(await gonder({ data: {} }, '', { fetchImpl: sahte(200, '{}') }), { gonderildi: false, durum: 0 });
});
