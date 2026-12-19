import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/services/sohbet_mesajlari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late SohbetMesajlari mesajlar;

  CollectionReference<Map<String, dynamic>> ref() =>
      db.collection('chats').doc('a_b').collection('messages');

  Future<void> mesajKoy(int i, {String metin = ''}) => ref().doc('m$i').set({
        'senderId': i.isEven ? 'a' : 'b',
        'message': metin.isEmpty ? 'Mesaj $i' : metin,
        'timestamp': 1700000000000 + i * 1000,
      });

  List<String> idler() => [for (final d in mesajlar.mesajlar) d.id];
  Future<void> bekle() => pumpEventQueue(times: 30);

  setUp(() async {
    db = FakeFirebaseFirestore();
    for (var i = 0; i < 95; i++) {
      await mesajKoy(i);
    }
    mesajlar = SohbetMesajlari(ref(), pencere: 40, sayfa: 40);
  });

  tearDown(() => mesajlar.dispose());

  test('açılışta yalnızca son mesajlar okunur, yeniden eskiye', () async {
    mesajlar.baslat();
    await bekle();
    expect(idler(), [for (var i = 94; i >= 55; i--) 'm$i']);
    expect(mesajlar.dahaVar, isTrue);
  });

  test('yukarı kaydırınca eskiler sırayla, tekrarsız gelir', () async {
    mesajlar.baslat();
    await bekle();
    await mesajlar.eskileriYukle();
    await mesajlar.eskileriYukle();
    expect(idler(), [for (var i = 94; i >= 0; i--) 'm$i']);
    expect(mesajlar.dahaVar, isFalse);
  });

  test('yeni mesaj başa eklenir, pencereden düşen kaybolmaz', () async {
    mesajlar.baslat();
    await bekle();
    await mesajKoy(200);
    await bekle();
    expect(idler().first, 'm200');
    expect(idler(), contains('m55'));
    await mesajlar.eskileriYukle();
    await mesajlar.eskileriYukle();
    final hepsi = idler();
    expect(hepsi.toSet().length, hepsi.length);
    expect(hepsi.length, 96);
  });

  test('eski bir mesaj değişince tazele ile güncellenir', () async {
    mesajlar.baslat();
    await bekle();
    await mesajlar.eskileriYukle();
    await ref().doc('m20').update({'recalled': true, 'message': ''});
    await mesajlar.tazele(ref().doc('m20'));
    final m20 = mesajlar.mesajlar.singleWhere((d) => d.id == 'm20');
    expect(m20.data()!['recalled'], isTrue);
  });

  test('kısa sohbette daha fazla yok', () async {
    final kisa = SohbetMesajlari(
        db.collection('chats').doc('x_y').collection('messages'),
        pencere: 40);
    await db.collection('chats').doc('x_y').collection('messages').doc('k1').set({
      'message': 'Selam',
      'timestamp': 1,
    });
    kisa.baslat();
    await bekle();
    expect(kisa.mesajlar, hasLength(1));
    expect(kisa.dahaVar, isFalse);
    kisa.dispose();
  });
}
