import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/InboxScreen.dart';
import 'package:erzurum_kampus/services/aktif_sohbet.dart';
import 'package:erzurum_kampus/services/sohbet_fotograflari.dart';
import 'package:erzurum_kampus/services/sohbet_kisileri.dart';
import 'package:erzurum_kampus/services/sohbet_servisi.dart';
import 'package:erzurum_kampus/services/sohbet_taslaklari.dart';
import 'package:erzurum_kampus/screens/sohbet/sohbet_modeli.dart';
import 'package:erzurum_kampus/screens/sohbet/sohbet_parcalari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

void main() {
  late FakeFirebaseFirestore db;
  late SohbetServisi onun;

  final simdi = DateTime.now();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AktifSohbet.unut();
    SohbetKisileri.unut();
    SohbetTaslaklari.unut();
    SohbetFotograflari.unut();
    db = FakeFirebaseFirestore();
    onun = SohbetServisi(benim: 'bora', diger: 'ali', db: db);
    await db.doc('users/ali').set({'ad': 'Ali', 'soyad': 'Kaya'});
    await db.doc('users/bora').set({
      'ad': 'BORA',
      'soyad': 'şimşek',
      'isOnline': true,
      'lastSeen': Timestamp.fromDate(simdi),
      'profilResmiUrl': 'yok',
    });
  });

  Future<void> koy(
    String id, {
    required String kimden,
    required String metin,
    required Duration once,
    Map<String, Object?> ek = const {},
  }) => db.doc('chats/ali_bora/messages/$id').set({
    'senderId': kimden,
    'receiverId': kimden == 'ali' ? 'bora' : 'ali',
    'message': metin,
    'messageType': 'text',
    'timestamp': simdi.subtract(once).millisecondsSinceEpoch,
    'seen': true,
    'deletedFor': <String>[],
    ...ek,
  });

  Future<void> dolu() async {
    await koy(
      'a',
      kimden: 'ali',
      metin: 'Merhaba, hâlâ satılık mı?',
      once: const Duration(days: 1, hours: 2),
      ek: {
        'messageType': 'teklif',
        'postTeklif': {
          'postId': 'p1',
          'baslik': 'Vestel mini buzdolabı, az kullanılmış, temiz',
          'fiyat': '2.750',
          'tur': 'İkinci El Eşya',
        },
      },
    );
    await koy(
      'b',
      kimden: 'bora',
      metin: 'Evet, duruyor.',
      once: const Duration(days: 1, hours: 1),
    );
    await koy(
      'c',
      kimden: 'bora',
      metin: 'İstersen yarın kampüste gösterebilirim, öğleden sonra müsaitim.',
      once: const Duration(days: 1, minutes: 59),
      ek: {
        'reactions': {'ali': '👍'},
      },
    );
    await koy(
      'd',
      kimden: 'ali',
      metin: 'Olur, saat 3 uygun mu?',
      once: const Duration(minutes: 12),
      ek: {
        'replyTo': {
          'senderId': 'bora',
          'senderName': 'Bora',
          'message': 'İstersen yarın kampüste gösterebilirim',
          'messageType': 'text',
        },
      },
    );
    await koy(
      'e',
      kimden: 'ali',
      metin: '',
      once: const Duration(minutes: 11),
      ek: {'recalled': true},
    );
    await koy(
      'f',
      kimden: 'bora',
      metin: 'Uygun',
      once: const Duration(minutes: 3),
      ek: {'seen': false},
    );
    await koy(
      'g',
      kimden: 'bora',
      metin: 'Kütüphanenin önünde buluşalım',
      once: const Duration(minutes: 2),
      ek: {'seen': false},
    );
    await db.doc('users/ali/inbox/bora').set({
      'otherUserId': 'bora',
      'lastMessage': 'Kütüphanenin önünde buluşalım',
      'timestamp': simdi
          .subtract(const Duration(minutes: 2))
          .millisecondsSinceEpoch,
      'seen': false,
    });
  }

  Widget sohbet({String? ilan, String? mesaj}) => ChatScreen(
    hedefUserId: 'bora',
    benimUid: 'ali',
    db: db,
    teklifMesaj: mesaj,
    teklifPostId: ilan,
    teklifPostBaslik: ilan == null ? null : 'Vestel mini buzdolabı',
    teklifPostFiyat: ilan == null ? null : '2.750 ₺',
    teklifPostTuru: ilan == null ? null : 'İkinci El Eşya',
  );

  Future<List<SohbetMesaji>> mesajlar() async {
    final q = await db
        .collection('chats/ali_bora/messages')
        .orderBy('timestamp', descending: true)
        .get();
    return [for (final d in q.docs) SohbetMesaji(d, 'ali')];
  }

  for (final koyu in [false, true]) {
    testWidgets('dolu sohbet çizilir, gelenler okundu olur '
        '(${koyu ? 'koyu' : 'açık'})', (tester) async {
      await dolu();
      final e = Ekran(tester);
      await e.kur(sohbet(), koyu: koyu);
      expect(find.text('Bora Şimşek'), findsWidgets);
      expect(find.text('çevrimiçi'), findsOneWidget);
      expect(find.text('Bugün'), findsOneWidget);
      expect(find.text('Dün'), findsOneWidget);
      expect(find.text('2.750 ₺'), findsOneWidget);
      expect(find.text('Bu mesajı geri aldın'), findsOneWidget);
      expect((await mesajlar()).every((m) => m.benden || m.goruldu), isTrue);
      expect(
        (await db.doc('users/ali/inbox/bora').get()).data()!['seen'],
        isTrue,
      );
      expect(
        (await db.doc('users/ali').get()).data()!['activeChat'],
        'ali_bora',
      );
      await e.goruntu('sohbet_dolu_${koyu ? 'koyu' : 'acik'}');
      await e.kapat();
      expect(
        (await db.doc('users/ali').get()).data()!.containsKey('activeChat'),
        isFalse,
      );
    });
  }

  testWidgets('yazınca gönder açılır, mesaj gider, kutu boşalır', (
    tester,
  ) async {
    final e = Ekran(tester);
    await e.kur(sohbet());
    await tester.enterText(find.byType(TextField), 'Selam');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byIcon(Icons.send_rounded));
    await e.bekle();
    expect((await mesajlar()).single.metin, 'Selam');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    expect(find.text('Selam'), findsOneWidget);
    // Boş kutuda düğme çalışmaz.
    await tester.tap(find.byIcon(Icons.send_rounded));
    await e.bekle();
    expect(await mesajlar(), hasLength(1));
    await e.kapat();
  });

  testWidgets('ilandan gelince kart eklenir, ikinci kez eklenmez', (
    tester,
  ) async {
    final e = Ekran(tester);
    await e.kur(sohbet(ilan: 'p1'));
    expect(find.text('Bu ilan mesajına eklenecek'), findsOneWidget);
    expect(find.text('Merhaba, hâlâ satılık mı?'), findsOneWidget);
    await e.goruntu('sohbet_bos_ilanli');
    await tester.tap(find.text('Merhaba, hâlâ satılık mı?'));
    await e.bekle();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await e.bekle();
    final m = (await mesajlar()).single;
    expect(m.tur, MesajTuru.ilan);
    expect(m.metin, 'Merhaba, hâlâ satılık mı?');
    expect(find.text('Bu ilan mesajına eklenecek'), findsNothing);
    await e.kapat();

    await e.kur(sohbet(ilan: 'p1'));
    expect(find.text('Bu ilan mesajına eklenecek'), findsNothing);
    await e.kapat();
    await e.kur(sohbet(ilan: 'p2'));
    expect(find.text('Bu ilan mesajına eklenecek'), findsOneWidget);
    await e.kapat();
  });

  testWidgets('yeni mesaj: alttaysa iner, yukarıdaysa yerinden oynamaz', (
    tester,
  ) async {
    for (var i = 0; i < 30; i++) {
      await koy(
        'm$i',
        kimden: i.isEven ? 'ali' : 'bora',
        metin: 'Mesaj $i',
        once: Duration(minutes: 600 - i * 10),
      );
    }
    final e = Ekran(tester);
    await e.kur(sohbet());
    expect(find.text('Mesaj 29'), findsOneWidget);

    await onun.metinGonder('alttayken geldi').onay;
    await e.bekle();
    expect(find.text('alttayken geldi').hitTestable(), findsOneWidget);

    // Eski mesajlara çık.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await e.bekle();
    final hedef = find.textContaining('Mesaj 1').hitTestable().first;
    final metin = tester.widget<Text>(hedef).data!;
    final once = tester.getTopLeft(find.text(metin)).dy;
    await onun.metinGonder('yukarıdayken geldi').onay;
    await e.bekle();
    expect(tester.getTopLeft(find.text(metin)).dy, once);
    expect(find.text('1'), findsOneWidget); // düğmedeki yeni mesaj sayısı
    expect(
      (await mesajlar()).first.goruldu,
      isFalse,
      reason: 'aşağıda bekleyen mesaj görülmüş sayılmaz',
    );
    await e.goruntu('sohbet_yukarida');

    await tester.tap(find.byType(AsagiDugmesi));
    await e.bekle(20);
    expect(find.text('yukarıdayken geldi').hitTestable(), findsOneWidget);
    expect((await mesajlar()).first.goruldu, isTrue);
    await e.kapat();
  });

  testWidgets('uzun basınca seçenekler; kaydırınca yanıt', (tester) async {
    await dolu();
    final e = Ekran(tester);
    await e.kur(sohbet());
    await tester.longPress(find.text('Olur, saat 3 uygun mu?'));
    await e.bekle();
    expect(find.text('Mesajı Geri Al'), findsOneWidget);
    expect(find.text('Benim İçin Sil'), findsOneWidget);
    await e.goruntu('sohbet_secenekler');
    await tester.tap(find.text('Mesajı Geri Al'));
    await e.bekle();
    expect(find.text('Mesaj geri alınsın mı?'), findsOneWidget);
    await tester.tap(find.text('Geri Al'));
    await e.bekle();
    expect(find.text('Bu mesajı geri aldın'), findsNWidgets(2));

    await tester.drag(
      find.text('Kütüphanenin önünde buluşalım'),
      const Offset(120, 0),
    );
    await e.bekle();
    expect(find.byTooltip('Yanıttan vazgeç'), findsOneWidget);
    await e.goruntu('sohbet_yanit');
    await tester.enterText(find.byType(TextField), 'Tamam');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await e.bekle();
    final m = (await mesajlar()).first;
    expect(m.yanit!.metin, 'Kütüphanenin önünde buluşalım');
    await e.kapat();
  });

  testWidgets('engelleyince yazma alanı kapanır, kaldırınca açılır', (
    tester,
  ) async {
    await dolu();
    final e = Ekran(tester);
    await e.kur(sohbet());
    await tester.tap(find.byTooltip('Seçenekler'));
    await e.bekle();
    await tester.tap(find.text('Engelle'));
    await e.bekle();
    await tester.tap(find.text('Engelle').last);
    await e.bekle();
    expect(find.text('Bu kişiyi engelledin.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final kayit = await db.doc('users/ali/blockedUsers/bora').get();
    expect(kayit.data()!['blockedUserId'], 'bora');
    expect(kayit.data()!['source'], 'sohbet');
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text('Engeli Kaldır'));
    await e.bekle();
    expect(find.byType(TextField), findsOneWidget);
    await e.kapat();
  });

  testWidgets('kapatılmış hesap ve küçük ekranda büyük yazı', (tester) async {
    await dolu();
    await db.doc('users/bora').delete();
    final e = Ekran(tester);
    await e.kur(sohbet(), boyut: const Size(320, 568), yazi: 1.4);
    expect(find.text('Silinmiş hesap'), findsWidgets);
    expect(
      find.text('Bu hesap kapatılmış; yeni mesaj gönderilemez.'),
      findsOneWidget,
    );
    await e.goruntu('sohbet_kapali_kucuk');
    await e.kapat();
  });

  testWidgets('yarım kalan yazı taslak olur, listede görünür', (tester) async {
    await dolu();
    final e = Ekran(tester);
    await e.kur(sohbet());
    await tester.enterText(find.byType(TextField), 'Sana bir şey');
    await e.kapat();
    await e.kur(sohbet());
    expect(find.text('Sana bir şey'), findsOneWidget);
    await e.kapat();
    await e.kur(InboxScreen(db: db, benimUid: 'ali'));
    expect(find.textContaining('Taslak:'), findsOneWidget);
    await e.kapat();
  });

  for (final koyu in [false, true]) {
    testWidgets('mesaj listesi (${koyu ? 'koyu' : 'açık'})', (tester) async {
      await dolu();
      await db.doc('users/can').set({'ad': 'Can', 'soyad': 'Öztürk'});
      await db.doc('users/ece').set({'ad': 'Ece', 'soyad': 'Yıldırım'});
      final once = simdi
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch;
      await db.doc('users/ali/inbox/can').set({
        'otherUserId': 'can',
        'lastMessage': '📷 Fotoğraf',
        'timestamp': once,
        'seen': true,
        'sonGonderen': {'uid': 'ali', 'ts': once},
      });
      await db.doc('users/ali/inbox/ece').set({
        'otherUserId': 'ece',
        'lastMessage': 'Kitap hâlâ duruyor mu?',
        'timestamp': once - 500000000,
        'seen': true,
        // Eski sürümün yanıtı: bilgi önceki mesajdan kalmış.
        'sonGonderen': {'uid': 'ali', 'ts': 5},
      });
      await db.doc('users/ali/inbox/gitti').set({
        'otherUserId': 'gitti',
        'lastMessage': 'Teşekkürler',
        'timestamp': 1700000000000,
        'seen': true,
      });
      final e = Ekran(tester);
      await e.kur(
        InboxScreen(db: db, benimUid: 'ali'),
        koyu: koyu,
      );
      await e.goruntu('mesajlar_${koyu ? 'koyu' : 'acik'}');
      expect(find.text('Bora Şimşek'), findsOneWidget);
      expect(find.text('Silinmiş hesap'), findsOneWidget);
      expect(find.text('Sen: '), findsOneWidget);
      expect(find.text('Fotoğraf'), findsOneWidget);

      await tester.longPress(find.text('Can Öztürk'));
      await e.bekle();
      await tester.tap(find.text('Sohbeti Sil'));
      await e.bekle();
      await tester.tap(find.text('Sil'));
      await e.bekle();
      expect(find.text('Can Öztürk'), findsNothing);
      expect((await db.doc('users/ali/inbox/can').get()).exists, isFalse);
      await e.kapat();
    });
  }

  testWidgets('boş mesaj listesi yol gösterir', (tester) async {
    final e = Ekran(tester);
    await e.kur(InboxScreen(db: db, benimUid: 'ali'));
    expect(find.text('Henüz mesajın yok'), findsOneWidget);
    await e.goruntu('mesajlar_bos');
    await e.kapat();
  });
}
