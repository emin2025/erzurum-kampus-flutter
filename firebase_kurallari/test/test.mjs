// Erzurum Kampüs kuralları — emülatörde uygulama akışlarının ve saldırıların testi.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment, assertSucceeds, assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, getDoc, updateDoc, deleteDoc, addDoc, collection, query, where,
  getDocs, writeBatch, serverTimestamp, increment, arrayUnion, deleteField, runTransaction,
  collectionGroup,
} from 'firebase/firestore';
import {
  ref, uploadString, getDownloadURL, deleteObject, listAll,
} from 'firebase/storage';

const KOK = process.argv[2];
const YONETICI = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';
const A = 'aaaKullanici', B = 'bbbKullanici', C = 'cccKullanici';
const F = 'fffBulan', X = 'xxxSahip';
const sohbet = (a, b) => (a < b ? `${a}_${b}` : `${b}_${a}`);
const YENI_KART = '📢 Üzerinde senin adın yazan bir eşya bulundu! Hemen ilana göz at.';
const ESKI_KART = '📢 Adına kayıp eşya ilanı yayımlandı! Biri senin eşyanı bulmuş olabilir, hemen ilana göz at.';

const env = await initializeTestEnvironment({
  projectId: 'demo-kampus',
  firestore: { rules: readFileSync(`${KOK}/firestore.rules`, 'utf8'), host: '127.0.0.1', port: 8080 },
  storage: { rules: readFileSync(`${KOK}/storage.rules`, 'utf8'), host: '127.0.0.1', port: 9199 },
});

let gecen = 0; const kalan = [];
async function olmali(ad, p) {
  try { await assertSucceeds(p); gecen++; } catch (e) { kalan.push(`OLMALIYDI  ${ad}: ${e.message?.split('\n')[0]}`); }
}
async function olmamali(ad, p) {
  try { await assertFails(p); gecen++; } catch (e) { kalan.push(`ENGELLENMELİYDİ  ${ad}`); }
}
const _ctx = new Map();
const baglam = (uid) => {
  const k = uid ?? '__girissiz';
  if (!_ctx.has(k)) {
    const c = uid ? env.authenticatedContext(uid) : env.unauthenticatedContext();
    _ctx.set(k, { fs: c.firestore(), st: c.storage() });
  }
  return _ctx.get(k);
};
const db = (uid) => baglam(uid).fs;
const st = (uid) => baglam(uid).st;

// ── Tohum veri ──────────────────────────────────────────────────────────────
await env.withSecurityRulesDisabled(async (ctx) => {
  const d = ctx.firestore();
  for (const u of [A, B, C, F, X, YONETICI]) {
    await setDoc(doc(d, 'users', u), { ad: u, soyad: 'Test', pushToken: 'pt', degerlendirmeSayisi: 2, degerlendirmeOrt: 4, uyusmazlikSayisi: 0 });
  }
  await setDoc(doc(d, 'Posts', 'ilanA'), { userId: A, baslik: 'Kitap', paylasimTuru: 'İkinci El Eşya', durum: 'aktif' });
  await setDoc(doc(d, 'Posts', 'kayipF'), { userId: F, baslik: 'Cüzdan', paylasimTuru: 'Kayıp Eşya' });
  await setDoc(doc(d, 'Posts', 'ikinciElF'), { userId: F, baslik: 'Masa', paylasimTuru: 'İkinci El Eşya' });
  await setDoc(doc(d, 'notes', 'notA'), { userId: A, baslik: 'Fizik', paylasimTuru: 'satis', begeniSayisi: 3, indirmeSayisi: 1, talepSayisi: 0 });
  await setDoc(doc(d, 'notes', 'notUcretsiz'), { userId: A, baslik: 'Mat', paylasimTuru: 'bagis' });
  await setDoc(doc(d, 'notes', 'notSatildi'), { userId: A, baslik: 'Kimya', paylasimTuru: 'satis', satisSayisi: 2 });
  await setDoc(doc(d, 'notes', 'notSilinecek'), { userId: A, baslik: 'Tarih', paylasimTuru: 'satis', satisSayisi: 0 });
  await setDoc(doc(d, 'notes', 'notEskiHesap'), { userId: 'eskiHesap', baslik: 'Biyo', paylasimTuru: 'satis', satisSayisi: 1 });
  await setDoc(doc(d, 'notes', 'notA', 'private', 'dosya'), { url: 'gizli-pdf' });
  await setDoc(doc(d, 'users', A, 'notePdfs', 'notA'), { url: 'gizli-pdf' });
  await setDoc(doc(d, 'noteRequests', 'talepB'), { userId: B, dersAdi: 'Kimya', durum: 'bekliyor' });
  await setDoc(doc(d, 'chats', sohbet(A, B), 'messages', 'm1'), { senderId: A, receiverId: B, message: 'Merhaba', timestamp: 1, seen: false, deletedFor: [] });
  await setDoc(doc(d, 'users', C, 'blockedUsers', A), { timestamp: 1 });
  await setDoc(doc(d, 'onesignal_rest_api_key', 'key'), { key: 'x' });
  await setDoc(doc(d, 'Reports', 'r1'), { reporterUserId: C, reportedPostId: 'ilanA' });
  await setDoc(doc(d, 'silinenHesaplar', 'eskiHesap'), { uid: 'eskiHesap', durum: 'beklemede' });
  const s = ctx.storage();
  await uploadString(ref(s, `post_images/${A}_u1/a.jpg`), 'x');
  await uploadString(ref(s, `notes/${A}/notA/not.pdf`), 'x');
  await uploadString(ref(s, `notes/${A}/notA/kapak.jpg`), 'x');
  await uploadString(ref(s, `chat_images/${A}/1.jpg`), 'x');
  await uploadString(ref(s, `profil_images/${A}_.jpg`), 'x');
});

// ── Okuma ───────────────────────────────────────────────────────────────────
await olmamali('girişsiz kullanıcı belgesi okuyamaz', getDoc(doc(db(null), 'users', A)));
await olmamali('girişsiz ilan okuyamaz', getDoc(doc(db(null), 'Posts', 'ilanA')));
await olmali('girişli ilan okur', getDoc(doc(db(B), 'Posts', 'ilanA')));
await olmali('girişli başkasının profilini okur', getDoc(doc(db(B), 'users', A)));
await olmali('isim eşleştirme sorgusu (users listesi)', getDocs(query(collection(db(F), 'users'), where('adAnahtar', '==', 'x'))));
await olmamali('OneSignal belgesi girişsiz okunamaz', getDoc(doc(db(null), 'onesignal_rest_api_key', 'key')));
await olmamali('OneSignal belgesinin üstüne yazılamaz', setDoc(doc(db(A), 'onesignal_rest_api_key', 'key'), { key: 'saldiri' }));

// ── Kullanıcı belgesi ───────────────────────────────────────────────────────
await olmamali('yeni belgeyi sahte puanla oluşturamaz', setDoc(doc(db('sahtePuan'), 'users', 'sahtePuan'), { ad: 'S', degerlendirmeSayisi: 99, degerlendirmeOrt: 5 }));
await olmali('kendi belgesini oluşturur', setDoc(doc(db('yeniKisi'), 'users', 'yeniKisi'), { ad: 'Yeni' }));
await olmali('pushToken / çevrimiçi / aktif sohbet günceller', updateDoc(doc(db(A), 'users', A), { pushToken: 'p2', isOnline: true, activeChat: 'x', tamAd: 'A Test', adAnahtar: 'a test' }));
await olmali('activeChat silinir', updateDoc(doc(db(A), 'users', A), { activeChat: deleteField() }));
await olmamali('başkasının adını değiştiremez', updateDoc(doc(db(B), 'users', A), { ad: 'Saldırı' }));
await olmamali('kendi puanını şişiremez', updateDoc(doc(db(A), 'users', A), { degerlendirmeOrt: 5 }));
await olmamali('kendi uyarı bayrağını kaldıramaz', updateDoc(doc(db(A), 'users', A), { uyariVar: false }));
await olmamali('alıcı satıcının puanını değiştiremez (sunucu hesaplar)', updateDoc(doc(db(B), 'users', A), { degerlendirmeSayisi: 3, degerlendirmeOrt: 4.3 }));
await olmamali('alıcı uyuşmazlık sayısını değiştiremez', runTransaction(db(B), async (tx) => {
  const r = doc(db(B), 'users', A); const s = await tx.get(r);
  tx.update(r, { uyusmazlikSayisi: (s.data().uyusmazlikSayisi ?? 0) + 1 });
}));

// ── E-posta ve telefon (yalnızca sahibi) ────────────────────────────────────
const iletisim = (kim, kimin) => doc(db(kim), 'users', kimin, 'ozel', 'iletisim');
await olmali('kendi e-posta/telefon belgesini yazar', setDoc(iletisim(A, A), { email: 'a@ornek.edu.tr', telefon: '0555 111 22 33' }, { merge: true }));
await olmali('kendi e-posta/telefon belgesini okur', getDoc(iletisim(A, A)));
await olmali('henüz yazılmamış kendi belgesini okur', getDoc(iletisim(B, B)));
await olmamali('başkasının e-posta/telefonunu okuyamaz', getDoc(iletisim(B, A)));
await olmamali('başkasının özel belgelerini listeleyemez', getDocs(collection(db(B), 'users', A, 'ozel')));
await olmamali('özel belgeler toplu sorguyla okunamaz', getDocs(query(collectionGroup(db(B), 'ozel'))));
await olmamali('başkasının e-posta/telefonunu değiştiremez', setDoc(iletisim(B, A), { telefon: '1' }, { merge: true }));
await olmamali('girişsiz e-posta/telefon okunamaz', getDoc(iletisim(null, A)));
await olmali('yönetici şikâyet için okur', getDoc(iletisim(YONETICI, A)));
await olmali('kayıt: profil ve özel belge tek seferde', (() => {
  const d = db('yeniKayit'); const b = writeBatch(d);
  b.set(doc(d, 'users', 'yeniKayit'), { ad: 'Yeni', olusturmaTarihi: serverTimestamp() });
  b.set(doc(d, 'users', 'yeniKayit', 'ozel', 'iletisim'), { email: 'y@ornek.edu.tr' });
  return b.commit(); })());
await olmali('eski sürüm kaydı hâlâ çalışır (e-posta açık belgede)', setDoc(doc(db('eskiKayit'), 'users', 'eskiKayit'), { ad: 'Eski', email: 'e@ornek.edu.tr', telefon: '+905551112233' }));
await olmali('numara görünür yapılır', (() => {
  const d = db(A); const b = writeBatch(d);
  b.set(doc(d, 'users', A), { telefon: '0555 111 22 33', telefonGorunur: true }, { merge: true });
  b.set(doc(d, 'users', A, 'ozel', 'iletisim'), { telefon: deleteField() }, { merge: true });
  return b.commit(); })());
await olmamali('başkasının numarasını görünür yapamaz', updateDoc(doc(db(B), 'users', A), { telefonGorunur: false }));

// ── İlanlar ─────────────────────────────────────────────────────────────────
await olmali('ilan verir', setDoc(doc(db(A), 'Posts', 'yeniIlan'), { userId: A, baslik: 'Lamba', paylasimTuru: 'Bağış' }));
await olmamali('başkası adına ilan veremez', setDoc(doc(db(A), 'Posts', 'sahte'), { userId: B, baslik: 'x' }));
await olmali('kendi ilanını Satıldı işaretler', updateDoc(doc(db(A), 'Posts', 'ilanA'), { durum: 'tamamlandi', tamamlanmaTarihi: serverTimestamp() }));
await olmamali('başkasının ilanını değiştiremez', updateDoc(doc(db(B), 'Posts', 'ilanA'), { baslik: 'Saldırı' }));
await olmamali('ilanı başkasına devredemez', updateDoc(doc(db(A), 'Posts', 'ilanA'), { userId: B }));
await olmamali('başkasının ilanını silemez', deleteDoc(doc(db(B), 'Posts', 'ilanA')));
await olmali('yönetici ilan kaldırır', deleteDoc(doc(db(YONETICI), 'Posts', 'yeniIlan')));
await olmali('favori ekler', setDoc(doc(db(B), 'users', B, 'favorites', 'ilanA'), { postId: 'ilanA', timestamp: serverTimestamp() }));
await olmamali('başkasının favorisine yazamaz', setDoc(doc(db(B), 'users', A, 'favorites', 'ilanA'), { postId: 'ilanA' }));

// ── Sohbet ──────────────────────────────────────────────────────────────────
const ab = sohbet(A, B);
await olmali('A, B\'ye mesaj atar', addDoc(collection(db(A), 'chats', ab, 'messages'), { senderId: A, receiverId: B, message: 'Selam', messageType: 'text', timestamp: 2, seen: false, deletedFor: [] }));
await olmali('B sohbeti okur', getDocs(query(collection(db(B), 'chats', ab, 'messages'))));
await olmamali('dışarıdan C sohbeti okuyamaz', getDocs(query(collection(db(C), 'chats', ab, 'messages'))));
await olmamali('girişsiz sohbet okunamaz', getDocs(query(collection(db(null), 'chats', ab, 'messages'))));
await olmali('yönetici şikâyet için sohbeti okur', getDocs(query(collection(db(YONETICI), 'chats', ab, 'messages'))));
await olmamali('C, A-B sohbetine yazamaz', addDoc(collection(db(C), 'chats', ab, 'messages'), { senderId: C, receiverId: B, message: 'x', timestamp: 3 }));
await olmamali('A, B adına mesaj atamaz', addDoc(collection(db(A), 'chats', ab, 'messages'), { senderId: B, receiverId: A, message: 'x', timestamp: 3 }));
await olmamali('A, destek hesabı adına mesaj atamaz', addDoc(collection(db(A), 'chats', sohbet(A, YONETICI), 'messages'), { senderId: YONETICI, receiverId: A, message: 'Hesabın kapanacak', messageType: 'text', postId: 'ilanA', timestamp: 3 }));
await olmali('B okundu işaretler', updateDoc(doc(db(B), 'chats', ab, 'messages', 'm1'), { seen: true }));
await olmali('B tepki bırakır', updateDoc(doc(db(B), 'chats', ab, 'messages', 'm1'), { [`reactions.${B}`]: '❤️' }));
await olmali('B benim için siler', updateDoc(doc(db(B), 'chats', ab, 'messages', 'm1'), { deletedFor: arrayUnion(B) }));
await olmamali('B, A\'nın mesaj metnini değiştiremez', updateDoc(doc(db(B), 'chats', ab, 'messages', 'm1'), { message: 'sahte' }));
await olmali('A kendi mesajını geri alır', updateDoc(doc(db(A), 'chats', ab, 'messages', 'm1'), { recalled: true, message: '', imageUrl: null, postTeklif: null, messageType: 'text' }));
await olmamali('mesaj silinemez (kanıt)', deleteDoc(doc(db(A), 'chats', ab, 'messages', 'm1')));
await olmamali('engelleyen kişiye mesaj atılamaz', addDoc(collection(db(A), 'chats', sohbet(A, C), 'messages'), { senderId: A, receiverId: C, message: 'x', timestamp: 4 }));
await olmali('C, A\'ya yazabilir (engel tek yönlü)', addDoc(collection(db(C), 'chats', sohbet(A, C), 'messages'), { senderId: C, receiverId: A, message: 'x', timestamp: 4 }));
await olmali('A "beni engelledi mi?" belgesini okur', getDoc(doc(db(A), 'users', C, 'blockedUsers', A)));
await olmamali('B, C\'nin engel listesini okuyamaz', getDoc(doc(db(B), 'users', C, 'blockedUsers', A)));
await olmali('engeller / kaldırır', setDoc(doc(db(A), 'users', A, 'blockedUsers', B), { timestamp: serverTimestamp() }));
await olmali('engeli kaldırır', deleteDoc(doc(db(A), 'users', A, 'blockedUsers', B)));
await olmali('karşı tarafın gelen kutusunu günceller', (() => {
  const b = writeBatch(db(A));
  b.set(doc(db(A), 'users', A, 'inbox', B), { otherUserId: B, lastMessage: 'Selam', timestamp: 2, seen: true }, { merge: true });
  b.set(doc(db(A), 'users', B, 'inbox', A), { otherUserId: A, lastMessage: 'Selam', timestamp: 2, seen: false }, { merge: true });
  return b.commit();
})());
await olmamali('başkasının gelen kutusuna üçüncü kişi satırı yazamaz', setDoc(doc(db(A), 'users', B, 'inbox', C), { otherUserId: C, lastMessage: 'x' }));
await olmamali('başkasının gelen kutusunu okuyamaz', getDocs(collection(db(A), 'users', B, 'inbox')));
await olmali('kendi gelen kutusunu okur ve okundu yapar', updateDoc(doc(db(B), 'users', B, 'inbox', A), { seen: true }));
await olmali('sohbeti temizler (kendi satırını siler)', deleteDoc(doc(db(B), 'users', B, 'inbox', A)));
await olmali('yazıyor bilgisi', setDoc(doc(db(A), 'typing', ab, 'users', A), { typing: true, ts: serverTimestamp() }));
await olmamali('başkası adına yazıyor', setDoc(doc(db(A), 'typing', ab, 'users', B), { typing: true }));
await olmamali('dışarıdan yazıyor bilgisi okunamaz', getDoc(doc(db(C), 'typing', ab, 'users', A)));

// ── Kayıp eşya duyurusu (bulanın telefonu destek hesabı adına yazar) ───────
const fAdmin = sohbet(F, YONETICI), xAdmin = sohbet(X, YONETICI);
await olmali('bulan kişiye teşekkür (kendisine)', setDoc(doc(db(F), 'chats', fAdmin, 'messages', 't1'), { senderId: YONETICI, receiverId: F, message: 'Teşekkürler 🙏', messageType: 'text', postId: 'kayipF', resimUrl: null, aciklama: 'x', timestamp: 5, seen: false, messageId: 't1', deletedFor: [] }));
await olmali('sahibine kart (yeni metin)', setDoc(doc(db(F), 'chats', xAdmin, 'messages', 'k1'), { senderId: YONETICI, receiverId: X, message: YENI_KART, messageType: 'kayipEsyaAdmin', postId: 'kayipF', resimUrl: null, aciklama: 'Cüzdan', timestamp: 5, seen: false, messageId: 'k1', deletedFor: [] }));
await olmali('sahibine kart (eski sürüm metni)', setDoc(doc(db(F), 'chats', xAdmin, 'messages', 'k2'), { senderId: YONETICI, receiverId: X, message: ESKI_KART, messageType: 'kayipEsyaAdmin', postId: 'kayipF', aciklama: '', timestamp: 5, seen: false, deletedFor: [] }));
await olmamali('kartta uydurma metin olamaz', setDoc(doc(db(F), 'chats', xAdmin, 'messages', 'k3'), { senderId: YONETICI, receiverId: X, message: 'Şifreni gönder', messageType: 'kayipEsyaAdmin', postId: 'kayipF', timestamp: 5 }));
await olmamali('başkasına "text" destek mesajı atılamaz', setDoc(doc(db(F), 'chats', xAdmin, 'messages', 'k4'), { senderId: YONETICI, receiverId: X, message: 'Merhaba', messageType: 'text', postId: 'kayipF', timestamp: 5 }));
await olmamali('kayıp eşya olmayan ilanla kart atılamaz', setDoc(doc(db(F), 'chats', xAdmin, 'messages', 'k5'), { senderId: YONETICI, receiverId: X, message: YENI_KART, messageType: 'kayipEsyaAdmin', postId: 'ikinciElF', timestamp: 5 }));
await olmamali('başkasının ilanıyla kart atılamaz', setDoc(doc(db(C), 'chats', xAdmin, 'messages', 'k6'), { senderId: YONETICI, receiverId: X, message: YENI_KART, messageType: 'kayipEsyaAdmin', postId: 'kayipF', timestamp: 5 }));
await olmali('kayıp eşya gelen kutuları (yeni sürüm)', (() => {
  const b = writeBatch(db(F));
  b.set(doc(db(F), 'users', YONETICI, 'inbox', X), { otherUserId: X, lastMessage: YENI_KART, timestamp: 5, seen: true }, { merge: true });
  b.set(doc(db(F), 'users', X, 'inbox', YONETICI), { otherUserId: YONETICI, lastMessage: YENI_KART, timestamp: 5, seen: false }, { merge: true });
  return b.commit();
})());
await olmali('teşekkür gelen kutuları', (() => {
  const b = writeBatch(db(F));
  b.set(doc(db(F), 'users', YONETICI, 'inbox', F), { otherUserId: F, lastMessage: 'Teşekkürler 🙏', timestamp: 5, seen: true }, { merge: true });
  b.set(doc(db(F), 'users', F, 'inbox', YONETICI), { otherUserId: YONETICI, lastMessage: 'Teşekkürler 🙏', timestamp: 5, seen: false }, { merge: true });
  return b.commit();
})());
await olmamali('destek satırına uydurma önizleme yazılamaz', setDoc(doc(db(F), 'users', X, 'inbox', YONETICI), { otherUserId: YONETICI, lastMessage: 'Şifreni gönder' }, { merge: true }));
await olmali('sahibi kartı okundu yapar', updateDoc(doc(db(X), 'chats', xAdmin, 'messages', 'k1'), { seen: true }));

// ── Notlar ──────────────────────────────────────────────────────────────────
await olmali('not paylaşır (sayaçlar sıfır) + gizli içerik', (async () => {
  await setDoc(doc(db(A), 'notes', 'notYeni'), { userId: A, baslik: 'Kimya', paylasimTuru: 'satis', begeniSayisi: 0, talepSayisi: 0, indirmeSayisi: 0, durum: 'yayinda' });
  await setDoc(doc(db(A), 'notes', 'notYeni', 'private', 'dosya'), { url: 'u', resimler: ['k1'], ts: serverTimestamp() });
  await setDoc(doc(db(A), 'users', A, 'notePdfs', 'notYeni'), { url: 'u', ts: serverTimestamp() });
})());
await olmamali('dolu sayaçla not açamaz', setDoc(doc(db(A), 'notes', 'sahte2'), { userId: A, baslik: 'x', begeniSayisi: 99 }));
await olmamali('arama anahtarlarını istemci yazamaz', setDoc(doc(db(A), 'notes', 'sahte3'), { userId: A, baslik: 'x', aramaAnahtarlari: ['x'] }));
await olmamali('geçersiz paylaşım türü', setDoc(doc(db(A), 'notes', 'sahte4'), { userId: A, baslik: 'x', paylasimTuru: 'kiralik' }));
await olmamali('başkası adına not paylaşamaz', setDoc(doc(db(B), 'notes', 'sahteNot'), { userId: A, baslik: 'x' }));
await olmamali('gizli PDF adresini başkası okuyamaz', getDoc(doc(db(B), 'notes', 'notA', 'private', 'dosya')));
await olmamali('satıcının PDF listesini başkası okuyamaz', getDoc(doc(db(B), 'users', A, 'notePdfs', 'notA')));
await olmali('sahibi PDF adresini okur', getDoc(doc(db(A), 'notes', 'notA', 'private', 'dosya')));
await olmali('beğenir (yalnızca beğeni belgesi)', setDoc(doc(db(B), 'notes', 'notA', 'likes', B), { ts: serverTimestamp() }));
await olmali('beğeniyi geri alır', deleteDoc(doc(db(B), 'notes', 'notA', 'likes', B)));
await olmamali('beğeni sayacını istemci değiştiremez', updateDoc(doc(db(B), 'notes', 'notA'), { begeniSayisi: increment(1) }));
await olmamali('sahibi de sayaçlara dokunamaz', updateDoc(doc(db(A), 'notes', 'notA'), { talepSayisi: 5 }));
await olmamali('sahibi paylaşım türünü değiştiremez', updateDoc(doc(db(A), 'notes', 'notA'), { paylasimTuru: 'bagis' }));
await olmali('sahibi bilgileri ve fiyatı düzenler', updateDoc(doc(db(A), 'notes', 'notA'), { baslik: 'Fizik', fiyat: 60, aciklama: 'Güncel' }));
await olmali('sahibi notu yayından kaldırır', updateDoc(doc(db(A), 'notes', 'notA'), { durum: 'kaldirildi' }));
await olmamali('yayında olmayan nota talep açılamaz', setDoc(doc(db(B), 'notes', 'notA', 'talepler', B), { durum: 'bekliyor' }));
await olmamali('geçersiz not durumu', updateDoc(doc(db(A), 'notes', 'notA'), { durum: 'silindi' }));
await olmali('yeniden yayına alır', updateDoc(doc(db(A), 'notes', 'notA'), { durum: 'yayinda' }));
await olmamali('başkasının not başlığını değiştiremez', updateDoc(doc(db(B), 'notes', 'notA'), { baslik: 'Saldırı' }));
await olmali('indirme sayacı (+1)', updateDoc(doc(db(B), 'notes', 'notA'), { indirmeSayisi: increment(1) }));
await olmali('satın alma talebi', setDoc(doc(db(B), 'notes', 'notA', 'talepler', B), { userAd: 'B', mesaj: '', durum: 'bekliyor', timestamp: serverTimestamp() }));
await olmamali('talep sayacını istemci artıramaz', updateDoc(doc(db(B), 'notes', 'notA'), { talepSayisi: increment(1) }));
await olmamali('kendi notuna talep açamaz', setDoc(doc(db(A), 'notes', 'notA', 'talepler', A), { durum: 'bekliyor' }));
await olmamali('ücretsiz nota talep açılamaz', setDoc(doc(db(B), 'notes', 'notUcretsiz', 'talepler', B), { durum: 'bekliyor' }));
await olmamali('alıcı kendi talebini onaylayamaz', updateDoc(doc(db(B), 'notes', 'notA', 'talepler', B), { durum: 'onaylandi' }));
await olmamali('alıcı kendine erişim yazamaz', setDoc(doc(db(B), 'notes', 'notA', 'onaylananlar', B), { pdfUrl: 'x' }));
await olmamali('satıcı geçersiz durum yazamaz', updateDoc(doc(db(A), 'notes', 'notA', 'talepler', B), { durum: 'bedava' }));
await olmali('satıcı onaylar (yalnızca talep durumu; erişimi sunucu verir)', updateDoc(doc(db(A), 'notes', 'notA', 'talepler', B), { durum: 'onaylandi' }));
await olmali('eski sürüm: satıcı erişimi kendisi yazar (toplu)', (() => {
  const b = writeBatch(db(A));
  b.set(doc(db(A), 'notes', 'notA', 'onaylananlar', B), { ts: serverTimestamp(), pdfUrl: 'gizli-pdf' });
  b.set(doc(db(A), 'users', B, 'erisimNotlari', 'notA'), { ts: serverTimestamp() });
  return b.commit();
})());
await olmamali('onaylanan talebi alıcı silemez', deleteDoc(doc(db(B), 'notes', 'notA', 'talepler', B)));
await olmamali('onaylanan alıcı talebi beklemeye çeviremez', updateDoc(doc(db(B), 'notes', 'notA', 'talepler', B), { durum: 'bekliyor' }));
await olmamali('satıcı onayladığı talebi geri çeviremez', updateDoc(doc(db(A), 'notes', 'notA', 'talepler', B), { durum: 'reddedildi' }));
await olmamali('satıcı onaylanan talebi silemez', deleteDoc(doc(db(A), 'notes', 'notA', 'talepler', B)));
await olmamali('satıcı alıcının erişimini silemez', deleteDoc(doc(db(A), 'notes', 'notA', 'onaylananlar', B)));
await olmali('yönetici talebi düzeltebilir', updateDoc(doc(db(YONETICI), 'notes', 'notA', 'talepler', B), { durum: 'onaylandi' }));
await olmamali('alıcısı olan notu sahibi silemez', deleteDoc(doc(db(A), 'notes', 'notSatildi')));
await olmali('kimsenin almadığı notu sahibi siler', deleteDoc(doc(db(A), 'notes', 'notSilinecek')));
await olmamali('başkasının notunu silemez', deleteDoc(doc(db(B), 'notes', 'notUcretsiz')));
await olmali('hesabını silen satıcının notu arşivle gider', deleteDoc(doc(db('eskiHesap'), 'notes', 'notEskiHesap')));
await olmali('yönetici alıcısı olan notu kaldırabilir', deleteDoc(doc(db(YONETICI), 'notes', 'notSatildi')));
await olmali('satıcı talepleri listeler', getDocs(collection(db(A), 'notes', 'notA', 'talepler')));
await olmamali('başkası talepleri listeleyemez', getDocs(collection(db(C), 'notes', 'notA', 'talepler')));
await olmali('alıcı kendi erişimini okur', getDoc(doc(db(B), 'notes', 'notA', 'onaylananlar', B)));
await olmamali('başkası alıcının erişimini okuyamaz', getDoc(doc(db(C), 'notes', 'notA', 'onaylananlar', B)));
await olmali('alıcı erişim listesini okur', getDocs(collection(db(B), 'users', B, 'erisimNotlari')));
await olmamali('başkasına erişim yazılamaz (not sahibi değil)', setDoc(doc(db(C), 'users', B, 'erisimNotlari', 'notA'), { ts: 1 }));
await olmali('alıcı talep listesini okur', getDocs(collection(db(B), 'users', B, 'notTaleplerim')));
await olmamali('talep listesine istemci yazamaz', setDoc(doc(db(B), 'users', B, 'notTaleplerim', 'notA'), { durum: 'onaylandi' }));
await olmamali('başkasının talep listesini okuyamaz', getDocs(collection(db(C), 'users', B, 'notTaleplerim')));
await olmali('onaylanan alıcı değerlendirir', setDoc(doc(db(B), 'notes', 'notA', 'degerlendirmeler', B), { buyerAd: 'B', yildiz: 5, yorum: 'Çok iyi', saticiUid: A, timestamp: serverTimestamp() }));
await olmamali('ikinci kez değerlendiremez', setDoc(doc(db(B), 'notes', 'notA', 'degerlendirmeler', B), { yildiz: 1 }));
await olmamali('almayan değerlendiremez', setDoc(doc(db(C), 'notes', 'notA', 'degerlendirmeler', C), { yildiz: 4 }));
await olmamali('not ortalamasını istemci yazamaz', runTransaction(db(B), async (tx) => {
  const r = doc(db(B), 'notes', 'notA'); const s = await tx.get(r);
  tx.update(r, { degerlendirmeSayisi: (s.data().degerlendirmeSayisi ?? 0) + 1, degerlendirmeOrt: 5.0 });
}));
await olmali('notu şikâyet eder (eski)', setDoc(doc(db(C), 'notes', 'notA', 'sikayetler', C), { sebep: 'x', timestamp: serverTimestamp() }));
await olmali('notu şikâyet eder (yönetici listesine)', setDoc(doc(db(C), 'Reports', 'not_notA_' + C), { reporterUserId: C, reportedUserId: A, reportedNoteId: 'notA', targetType: 'Not', reason: 'x', status: 'Bekliyor' }));
await olmamali('aynı şikâyeti tekrar yazamaz', setDoc(doc(db(C), 'Reports', 'not_notA_' + C), { reporterUserId: C, reportedNoteId: 'notA', reason: 'y' }));
await olmali('satıcı talebi reddeder', (async () => {
  await setDoc(doc(db(C), 'notes', 'notA', 'talepler', C), { durum: 'bekliyor' });
  await updateDoc(doc(db(A), 'notes', 'notA', 'talepler', C), { durum: 'reddedildi' });
})());
await olmali('reddedilen alıcı yeniden talep eder', setDoc(doc(db(C), 'notes', 'notA', 'talepler', C), { durum: 'bekliyor', timestamp: serverTimestamp() }));
await olmali('alıcı bekleyen talebini geri çeker', deleteDoc(doc(db(C), 'notes', 'notA', 'talepler', C)));
await olmali('onaylanan alıcı uyuşmazlık bildirir', setDoc(doc(db(B), 'uyusmazliklar', 'notA_' + B), { buyerUid: B, sellerUid: A, noteId: 'notA', sebep: 'x', durum: 'acik' }));
await olmamali('aynı uyuşmazlığı ikinci kez açamaz', setDoc(doc(db(B), 'uyusmazliklar', 'notA_' + B), { buyerUid: B, sellerUid: A, noteId: 'notA', sebep: 'y', durum: 'acik' }));
await olmamali('almayan uyuşmazlık açamaz', setDoc(doc(db(C), 'uyusmazliklar', 'notA_' + C), { buyerUid: C, sellerUid: A, noteId: 'notA', sebep: 'x', durum: 'acik' }));
await olmamali('satıcıyı yanlış gösteremez', setDoc(doc(db(B), 'uyusmazliklar', 'yanlis'), { buyerUid: B, sellerUid: C, noteId: 'notA', sebep: 'x', durum: 'acik' }));

// ── Not talepleri ───────────────────────────────────────────────────────────
await olmali('ders notu talebi açar', setDoc(doc(db(C), 'noteRequests', 'talepC'), { userId: C, dersAdi: 'Mat', durum: 'bekliyor' }));
await olmali('başkası talebi karşılar', updateDoc(doc(db(A), 'noteRequests', 'talepB'), { durum: 'karsilandi', karsilayanNoteId: 'notA', karsilayanUserId: A, karsilanmaTarihi: serverTimestamp(), karsilayanPaylasimTuru: 'satis', karsilayanBaslik: 'Fizik', karsilayanFiyat: 50 }));
await olmali('yeni sürüm: karşılarken sunucu bildirimi işareti', updateDoc(doc(db(A), 'noteRequests', 'talepC'), { durum: 'karsilandi', karsilayanNoteId: 'notA', karsilayanUserId: A, karsilanmaTarihi: serverTimestamp(), sunucuBildirimi: true }));
await olmamali('işaret yalnızca true olabilir', updateDoc(doc(db(B), 'noteRequests', 'talepC'), { durum: 'karsilandi', karsilayanUserId: B, sunucuBildirimi: 'evet' }));
await olmamali('başkası talebin dersini değiştiremez', updateDoc(doc(db(C), 'noteRequests', 'talepB'), { dersAdi: 'Saldırı' }));
await olmamali('başkası talebi silemez', deleteDoc(doc(db(C), 'noteRequests', 'talepB')));

// ── Şikâyet ve destek ───────────────────────────────────────────────────────
await olmali('ilan şikâyeti', addDoc(collection(db(B), 'Reports'), { reporterUserId: B, reportedPostId: 'ilanA', reportedUserId: A, status: 'Bekliyor' }));
await olmamali('başkası adına şikâyet', addDoc(collection(db(B), 'Reports'), { reporterUserId: C, reportedPostId: 'ilanA' }));
await olmali('tekrar şikâyet kontrolü (kendi kayıtları)', getDocs(query(collection(db(B), 'Reports'), where('reportedPostId', '==', 'ilanA'), where('reporterUserId', '==', B))));
await olmamali('tüm şikâyetleri okuyamaz', getDocs(collection(db(B), 'Reports')));
await olmali('yönetici şikâyetleri okur', getDocs(collection(db(YONETICI), 'Reports')));
await olmali('kullanıcı şikâyeti (sohbetten)', addDoc(collection(db(B), 'UserReports'), { reporterUserId: B, reportedUserId: A, chatId: ab, kaynak: 'sohbet', status: 'Bekliyor' }));
await olmali('kullanıcı şikâyeti tekrar kontrolü', getDocs(query(collection(db(B), 'UserReports'), where('reportedUserId', '==', A), where('reporterUserId', '==', B))));
await olmali('destek talebi', addDoc(collection(db(B), 'SupportRequests'), { userId: B, mesaj: 'x', durum: 'Bekliyor' }));

// ── Hesap silme ─────────────────────────────────────────────────────────────
await olmali('arşiv oluşturur (sunucu saatiyle)', setDoc(doc(db(C), 'silinenHesaplar', C), { uid: C, talepTarihi: serverTimestamp(), durum: 'hazirlaniyor' }, { merge: true }));
await olmali('arşive kayıt yazar', setDoc(doc(db(C), 'silinenHesaplar', C, 'kayitlar', 'Posts|x'), { yol: 'Posts/x', tur: 'ilan' }));
await olmali('arşivi beklemeye alır', setDoc(doc(db(C), 'silinenHesaplar', C), { durum: 'beklemede', talepTarihi: serverTimestamp() }, { merge: true }));
await olmamali('arşivini kendisi okuyamaz', getDoc(doc(db(C), 'silinenHesaplar', C)));
await olmamali('başkasının arşivini okuyamaz', getDoc(doc(db(A), 'silinenHesaplar', C)));
await olmamali('saklama süresini kısaltamaz', setDoc(doc(db(C), 'silinenHesaplar', C), { durum: 'beklemede', talepTarihi: new Date(2000, 0, 1) }, { merge: true }));
await olmamali('bekletmeyi kendisi koyamaz/kaldıramaz', setDoc(doc(db(C), 'silinenHesaplar', C), { durum: 'beklemede', talepTarihi: serverTimestamp(), bekletme: true }, { merge: true }));
await olmali('yönetici arşivi okur ve siler', (async () => {
  await getDocs(collection(db(YONETICI), 'silinenHesaplar'));
  await deleteDoc(doc(db(YONETICI), 'silinenHesaplar', 'eskiHesap'));
})());
await olmali('hesabını silen kişi notunu ve gizli PDF kaydını siler', (async () => {
  await deleteDoc(doc(db(A), 'notes', 'notYeni'));
  await deleteDoc(doc(db(A), 'notes', 'notYeni', 'private', 'dosya'));
})());
await olmali('kendi kullanıcı belgesini siler', deleteDoc(doc(db('yeniKisi'), 'users', 'yeniKisi')));
await olmamali('başkasının kullanıcı belgesini silemez', deleteDoc(doc(db(B), 'users', A)));

// ── Storage ─────────────────────────────────────────────────────────────────
await olmali('ilan fotoğrafı yükler', uploadString(ref(st(A), `post_images/${A}_u2/b.jpg`), 'x'));
await olmali('ilan videosu ve kapağı yükler', (async () => {
  await uploadString(ref(st(A), `post_videos/${A}_u2/v.mp4`), 'x');
  await uploadString(ref(st(A), `post_thumbnails/${A}_u2/t.jpg`), 'x');
})());
await olmali('yüklediğinin adresini alır', getDownloadURL(ref(st(A), `post_images/${A}_u2/b.jpg`)));
await olmamali('başkasının ilan klasörüne yükleyemez', uploadString(ref(st(B), `post_images/${A}_u2/c.jpg`), 'x'));
await olmamali('başkasının ilan fotoğrafını silemez', deleteObject(ref(st(B), `post_images/${A}_u1/a.jpg`)));
await olmali('kendi ilan fotoğrafını siler', deleteObject(ref(st(A), `post_images/${A}_u2/b.jpg`)));
await olmali('yönetici süresi dolan dosyayı siler', deleteObject(ref(st(YONETICI), `post_images/${A}_u1/a.jpg`)));
await olmali('profil fotoğrafı yükler', uploadString(ref(st(B), `profil_images/${B}_.jpg`), 'x'));
await olmamali('başkasının profil fotoğrafını değiştiremez', uploadString(ref(st(B), `profil_images/${A}_.jpg`), 'x'));
await olmali('başkasının profil fotoğrafı adresini alır', getDownloadURL(ref(st(B), `profil_images/${A}_.jpg`)));
await olmali('not dosyalarını yükler', (async () => {
  await uploadString(ref(st(B), `notes/${B}/n1/not.pdf`), 'x', 'raw', { contentType: 'application/pdf' });
  await uploadString(ref(st(B), `notes/${B}/n1/kapak.jpg`), 'x', 'raw', { contentType: 'image/jpeg' });
})());
await olmamali('PDF yerine başka tür yüklenemez', uploadString(ref(st(B), `notes/${B}/n1/not.pdf`), 'x', 'raw', { contentType: 'text/html' }));
await olmamali('fotoğraf yerine başka tür yüklenemez', uploadString(ref(st(B), `notes/${B}/n1/resim_0.jpg`), 'x', 'raw', { contentType: 'application/zip' }));
await olmali('kilitli fotoğraf yükler', uploadString(ref(st(B), `notes/${B}/n1/kilitli/resim_1.jpg`), 'x', 'raw', { contentType: 'image/jpeg' }));
await olmali('sahibi kilitli fotoğrafı alır', getDownloadURL(ref(st(B), `notes/${B}/n1/kilitli/resim_1.jpg`)));
await olmamali('kilitli fotoğrafı başkası SDK ile alamaz', getDownloadURL(ref(st(C), `notes/${B}/n1/kilitli/resim_1.jpg`)));
await olmamali('başkasının not klasörüne kilitli fotoğraf yükleyemez', uploadString(ref(st(C), `notes/${B}/n1/kilitli/resim_2.jpg`), 'x', 'raw', { contentType: 'image/jpeg' }));
await olmamali('satış PDF\'ini başkası SDK ile alamaz', getDownloadURL(ref(st(B), `notes/${A}/notA/not.pdf`)));
await olmali('not kapağı herkese açık', getDownloadURL(ref(st(B), `notes/${A}/notA/kapak.jpg`)));
await olmali('sohbet fotoğrafı yükler', uploadString(ref(st(B), `chat_images/${B}/2.jpg`), 'x'));
await olmamali('başkasının sohbet fotoğrafını SDK ile alamaz', getDownloadURL(ref(st(B), `chat_images/${A}/1.jpg`)));
await olmamali('dosyalar listelenemez', listAll(ref(st(B), `notes/${A}/notA`)));
await olmamali('girişsiz yükleme olmaz', uploadString(ref(st(null), `post_images/x_u/a.jpg`), 'x'));
await olmamali('tanımsız klasöre yükleme olmaz', uploadString(ref(st(A), `rastgele/${A}/a.jpg`), 'x'));

await env.cleanup();
console.log(`\nGEÇEN: ${gecen}   SORUNLU: ${kalan.length}`);
for (const k of kalan) console.log('  ✗ ' + k);
process.exit(kalan.length ? 1 : 0);
