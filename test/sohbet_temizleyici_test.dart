import 'package:erzurum_kampus/services/sohbet_temizleyici.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sohbet kimliği iki taraftan da aynıdır', () {
    expect(SohbetTemizleyici.sohbetKimligi('a', 'b'), 'a_b');
    expect(SohbetTemizleyici.sohbetKimligi('b', 'a'), 'a_b');
  });

  test('uzun sohbet parçalara bölünerek yalnızca benim için temizlenir', () async {
    final db = FakeFirebaseFirestore();
    final mesajlar = db.collection('chats').doc('a_b').collection('messages');
    // Bir batch'in sınırını aşan uzunlukta bir sohbet.
    final adet = SohbetTemizleyici.parca * 2 + 7;
    for (var i = 0; i < adet; i++) {
      await mesajlar.doc('m$i').set({
        'senderId': i.isEven ? 'a' : 'b',
        'timestamp': i,
        'deletedFor': i == 3 ? ['a'] : (i == 4 ? ['b'] : <String>[]),
      });
    }
    await db.collection('users').doc('a').collection('inbox').doc('b').set({'otherUserId': 'b'});
    await db.collection('users').doc('b').collection('inbox').doc('a').set({'otherUserId': 'a'});

    final sonuc = await SohbetTemizleyici.temizle(benim: 'a', diger: 'b', db: db);
    expect(sonuc, isTrue);

    final hepsi = await mesajlar.get();
    expect(hepsi.docs, hasLength(adet));
    for (final d in hepsi.docs) {
      final df = List<String>.from(d.data()['deletedFor'] as List);
      expect(df, contains('a'), reason: d.id);
      expect(df.where((u) => u == 'a'), hasLength(1), reason: d.id);
    }
    // Karşı tarafın "benim için sil" kaydı korunur.
    expect((await mesajlar.doc('m4').get()).data()!['deletedFor'], containsAll(['a', 'b']));

    // Yalnızca benim gelen kutumdaki satır gider; karşı tarafınki kalır.
    expect((await db.collection('users').doc('a').collection('inbox').doc('b').get()).exists,
        isFalse);
    expect((await db.collection('users').doc('b').collection('inbox').doc('a').get()).exists,
        isTrue);
  });

  test('boş sohbet de sorunsuz temizlenir', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('a').collection('inbox').doc('b').set({'otherUserId': 'b'});
    expect(await SohbetTemizleyici.temizle(benim: 'a', diger: 'b', db: db), isTrue);
    expect((await db.collection('users').doc('a').collection('inbox').doc('b').get()).exists,
        isFalse);
  });
}
