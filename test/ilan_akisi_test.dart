import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/services/ilan_akisi.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _tur = 'İkinci El Eşya';
final _baslangic = DateTime(2026, 12, 1, 12);

void main() {
  late FakeFirebaseFirestore db;
  late IlanAkisi akis;

  /// i büyüdükçe ilan yenileşir: p44 en yeni, p0 en eski.
  Future<void> ilanKoy(int i, {String tur = _tur, String? durum, String userId = 'u9'}) =>
      db.collection('Posts').doc('p$i').set({
        'paylasimTuru': tur,
        'userId': userId,
        'aciklama': 'İlan $i',
        'tarih': Timestamp.fromDate(_baslangic.add(Duration(minutes: i))),
        'durum': ?durum,
      });

  List<String> idler() => [for (final p in akis.ilanlar) p.documentId!];

  Future<void> bekle() => pumpEventQueue(times: 30);

  setUp(() async {
    db = FakeFirebaseFirestore();
    for (var i = 0; i < 45; i++) {
      await ilanKoy(i);
    }
    await ilanKoy(100, tur: 'Bağış');
    akis = IlanAkisi(paylasimTuru: _tur, kullaniciUid: 'ben', sayfaBoyu: 20, db: db);
  });

  tearDown(() => akis.dispose());

  test('ilk sayfa yeniden eskiye gelir, kaydırdıkça sayfalar eklenir', () async {
    akis.baslat();
    await bekle();
    expect(akis.ilkYukleme, isFalse);
    expect(idler(), [for (var i = 44; i >= 25; i--) 'p$i']);

    await akis.dahaFazlaYukle();
    expect(idler(), [for (var i = 44; i >= 5; i--) 'p$i']);
    expect(akis.dahaVar, isTrue);

    await akis.dahaFazlaYukle();
    expect(idler(), [for (var i = 44; i >= 0; i--) 'p$i']);
    expect(akis.dahaVar, isFalse, reason: 'son sayfa eksik geldi');
    expect(idler(), isNot(contains('p100')), reason: 'başka sekmenin ilanı');
  });

  test('tamamlanan ilanlar akışta görünmez', () async {
    await ilanKoy(44, durum: 'tamamlandi');
    await ilanKoy(43, durum: 'aktif');
    akis.baslat();
    await bekle();
    expect(idler().first, 'p43');
    expect(idler(), isNot(contains('p44')));
  });

  test('ekrandayken satıldı yapılan ilan yerinde rozetiyle kalır', () async {
    akis.baslat();
    await bekle();
    await db.collection('Posts').doc('p40').update({'durum': 'tamamlandi'});
    await bekle();
    final ilan = akis.ilanlar.singleWhere((p) => p.documentId == 'p40');
    expect(ilan.tamamlandi, isTrue);
  });

  test('aşağıdayken gelen yeni ilan bekletilir, düğmeyle eklenir', () async {
    akis.baslat();
    await bekle();
    akis.ustte = false;

    await ilanKoy(50);
    await bekle();
    expect(akis.yeniIlanSayisi, 1);
    expect(idler().first, 'p44', reason: 'liste zıplamasın');

    akis.yenileriGoster();
    expect(akis.yeniIlanSayisi, 0);
    expect(idler().first, 'p50');
    expect(idler(), contains('p25'), reason: 'pencereden kayan ilan kaybolmaz');
  });

  test('kendi yeni ilanı beklemeden görünür', () async {
    akis.baslat();
    await bekle();
    akis.ustte = false;
    await ilanKoy(51, userId: 'ben');
    await bekle();
    expect(akis.yeniIlanSayisi, 0);
    expect(idler().first, 'p51');
  });

  test('başa dönünce bekleyen yeniler kendiliğinden eklenir', () async {
    akis.baslat();
    await bekle();
    akis.ustte = false;
    await ilanKoy(52);
    await bekle();
    akis.ustte = true;
    expect(idler().first, 'p52');
  });

  test('yeni ilanlar gelince sayfalama ilan atlamadan, tekrarsız sürer', () async {
    akis.baslat();
    await bekle();
    for (var i = 60; i < 63; i++) {
      await ilanKoy(i);
    }
    await bekle();
    await akis.dahaFazlaYukle();
    await akis.dahaFazlaYukle();
    final hepsi = idler();
    expect(hepsi.toSet().length, hepsi.length, reason: 'tekrar yok');
    expect(hepsi, [
      for (var i = 62; i >= 60; i--) 'p$i',
      for (var i = 44; i >= 0; i--) 'p$i',
    ]);
  });

  test('canlı pencerede silinen ilan kalkar', () async {
    akis.baslat();
    await bekle();
    await db.collection('Posts').doc('p42').delete();
    await bekle();
    expect(idler(), isNot(contains('p42')));
    expect(idler().length, 20, reason: 'pencere bir eskisini içeri alır');
  });

  test('eski sayfadaki ilan olayla silinir ve durumu güncellenir', () async {
    akis.baslat();
    await bekle();
    await akis.dahaFazlaYukle();

    IlanOlaylari.yayinla(const IlanSilindi('p10'));
    IlanOlaylari.yayinla(const IlanDegisti('p12', durum: 'tamamlandi'));
    await bekle();

    expect(idler(), isNot(contains('p10')));
    final ilan = akis.ilanlar.singleWhere((p) => p.documentId == 'p12');
    expect(ilan.tamamlandi, isTrue);
  });

  test('düzenlenen eski ilan yeniden okunur', () async {
    akis.baslat();
    await bekle();
    await akis.dahaFazlaYukle();
    await db.collection('Posts').doc('p8').update({'aciklama': 'Yeni açıklama'});

    IlanOlaylari.yayinla(const IlanDegisti('p8'));
    await bekle();
    expect(akis.ilanlar.singleWhere((p) => p.documentId == 'p8').aciklama,
        'Yeni açıklama');
  });

  test('yenile listeyi baştan kurar', () async {
    akis.baslat();
    await bekle();
    await akis.dahaFazlaYukle();
    expect(idler().length, 40);
    await akis.yenile();
    await bekle();
    expect(idler().length, 20);
    expect(akis.dahaVar, isTrue);
  });
}
