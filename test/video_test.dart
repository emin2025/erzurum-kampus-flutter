// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:erzurum_kampus/screens/FullscreenVideoScreen.dart';
import 'package:erzurum_kampus/screens/VideoPagerState.dart';
import 'package:erzurum_kampus/widgets/video_yuzeyi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'yardimci/ekran.dart';

/// Telefonun video oynatıcısının yerine geçer: ne istendiğini kaydeder.
class _Oynatici extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _olaylar = {};
  final Map<int, String> adresler = {};
  final Set<int> oynayanlar = {};
  final Set<int> kapananlar = {};
  final Map<int, double> sesler = {};
  final List<(int, Duration)> atlamalar = [];

  /// Bu adresler açılamaz.
  final Set<String> bozuk = {};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = adresler.length + 1;
    final adres = options.dataSource.uri!;
    adresler[id] = adres;
    final c = _olaylar[id] = StreamController<VideoEvent>();
    if (bozuk.contains(adres)) {
      c.addError(PlatformException(code: 'VideoError', message: 'açılamadı'));
    } else {
      c.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 24),
          size: const Size(1280, 720),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _olaylar[playerId]!.stream;

  void bitti(int id) =>
      _olaylar[id]!.add(VideoEvent(eventType: VideoEventType.completed));

  @override
  Future<void> dispose(int playerId) async {
    oynayanlar.remove(playerId);
    kapananlar.add(playerId);
  }

  @override
  Future<void> play(int playerId) async => oynayanlar.add(playerId);

  @override
  Future<void> pause(int playerId) async => oynayanlar.remove(playerId);

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      sesler[playerId] = volume;

  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      atlamalar.add((playerId, position));

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(seconds: 7);

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xFF3B5B8C), Color(0xFF8CA7C9)]),
    ),
  );
}

void main() {
  late _Oynatici oynatici;

  setUp(() {
    eklentileriSustur();
    oynatici = _Oynatici();
    VideoPlayerPlatform.instance = oynatici;
    VideoYuzeyi.sessiz = false;
  });

  /// Ekranı kapatır, oynatıcının kapanmasını bekler.
  Future<void> kapat(Ekran e) async {
    await e.kapat();
    await e.resimler(2);
  }

  Widget liste(Widget video) => Scaffold(
    body: ListView(
      children: [
        const SizedBox(height: 60),
        video,
        const SizedBox(height: 2000),
      ],
    ),
  );

  testWidgets('kendiliğinden başlar, dokununca durur ve sürer', (tester) async {
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    expect(oynatici.oynayanlar, {1});
    await e.goruntu('video_oynuyor');
    await tester.tap(find.bySemanticsLabel('Videoyu duraklat'));
    await e.bekle();
    expect(oynatici.oynayanlar, isEmpty);
    expect(find.text('0:07 / 0:24'), findsOneWidget);
    await e.goruntu('video_durdu');
    await tester.tap(find.bySemanticsLabel('Videoyu oynat'));
    await e.bekle();
    expect(oynatici.oynayanlar, {1});

    // Oynarken kontroller çekilir.
    await tester.pump(const Duration(seconds: 3));
    await e.bekle();
    await e.goruntu('video_kontrolsuz');
    await kapat(e);
    expect(oynatici.kapananlar, {1});
  });

  testWidgets('kaydırınca ve üstüne sayfa açılınca durur', (tester) async {
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    expect(oynatici.oynayanlar, {1});
    await tester.drag(find.byType(ListView), const Offset(0, -420));
    await e.bekle();
    expect(oynatici.oynayanlar, isEmpty);

    await tester.drag(find.byType(ListView), const Offset(0, 420));
    await e.bekle();
    await tester.tap(find.bySemanticsLabel('Videoyu oynat'));
    await e.bekle();
    expect(oynatici.oynayanlar, {1});
    unawaited(
      e.gezgin.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      ),
    );
    await e.bekle();
    expect(oynatici.oynayanlar, isEmpty);
    await e.kapat();
  });

  testWidgets('birden çok video: sırası gelen yüklenir, biri oynar', (
    tester,
  ) async {
    final e = Ekran(tester);
    await e.kur(
      liste(
        const VideoPager(videoUrls: ['https://v/1.mp4', 'https://v/2.mp4']),
      ),
    );
    expect(oynatici.adresler, hasLength(1), reason: 'ikincisi boşuna inmesin');
    expect(find.text('1/2'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 900);
    await e.bekle(20);
    expect(find.text('2/2'), findsOneWidget);
    expect(oynatici.adresler[2], 'https://v/2.mp4');
    expect(oynatici.oynayanlar, {2});
    await kapat(e);
    expect(oynatici.kapananlar, {1, 2});
  });

  testWidgets('tam ekran aynı oynatıcıyla sürer, dönünce kaldığı yerde', (
    tester,
  ) async {
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    await tester.tap(find.bySemanticsLabel('Videoyu duraklat'));
    await e.bekle();
    await tester.tap(find.byTooltip('Tam ekran'));
    await e.bekle();
    expect(find.byType(FullscreenVideoScreen), findsOneWidget);
    expect(oynatici.adresler, hasLength(1), reason: 'yeniden yüklenmez');
    await tester.tap(find.bySemanticsLabel('Videoyu oynat'));
    await e.bekle();
    expect(oynatici.oynayanlar, {1});
    await e.goruntu('video_tam');

    await tester.tap(find.byTooltip('Yan çevir'));
    await e.bekle();
    await e.goruntu('video_tam_yan');
    await tester.tap(find.byTooltip('Kapat'));
    await e.bekle();
    expect(find.byType(FullscreenVideoScreen), findsNothing);
    expect(oynatici.oynayanlar, {1});
    expect(oynatici.kapananlar, isEmpty);
    await e.kapat();
  });

  testWidgets('sesi kapatan sonraki videoda da sessiz izler', (tester) async {
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    await tester.tap(find.bySemanticsLabel('Videoyu duraklat'));
    await e.bekle();
    await tester.tap(find.byTooltip('Sesi kapat'));
    await e.bekle();
    expect(oynatici.sesler[1], 0);
    await e.kapat();
    await e.kur(const FullscreenVideoScreen(videoUrl: 'https://v/2.mp4'));
    expect(oynatici.sesler[2], 0);
    expect(oynatici.oynayanlar, {2});
    await kapat(e);
    expect(oynatici.kapananlar, {1, 2});
  });

  testWidgets('biten video baştan oynatılır', (tester) async {
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    oynatici.bitti(1);
    await e.bekle();
    expect(find.byIcon(Icons.replay_rounded), findsOneWidget);
    oynatici.atlamalar.clear();
    await tester.tap(find.bySemanticsLabel('Videoyu oynat'));
    await e.bekle();
    expect(oynatici.atlamalar.first, (1, Duration.zero));
    expect(oynatici.oynayanlar, {1});
    await e.kapat();
  });

  testWidgets('açılamayan video yeniden denenir', (tester) async {
    oynatici.bozuk.add('https://v/1.mp4');
    final e = Ekran(tester);
    await e.kur(liste(const VideoPager(videoUrls: ['https://v/1.mp4'])));
    expect(find.text('Video açılamadı'), findsOneWidget);
    await e.goruntu('video_hata');
    oynatici.bozuk.clear();
    await tester.tap(find.text('Tekrar Dene'));
    await e.bekle();
    expect(find.text('Video açılamadı'), findsNothing);
    expect(oynatici.oynayanlar, {2});
    await kapat(e);
    expect(oynatici.kapananlar, {1, 2});
  });

  testWidgets('dar ekran ve büyük yazıda taşma olmaz', (tester) async {
    oynatici.bozuk.add('https://v/bozuk.mp4');
    final e = Ekran(tester);
    await e.kur(
      liste(
        const Column(
          children: [
            VideoPager(videoUrls: ['https://v/bozuk.mp4'], height: 200),
            VideoPager(videoUrls: ['https://v/1.mp4'], height: 200),
          ],
        ),
      ),
      boyut: const Size(320, 568),
      yazi: 1.5,
    );
    await tester.tap(find.bySemanticsLabel('Videoyu duraklat'));
    await e.bekle();
    await e.goruntu('video_dar');
    await e.kapat();
  });
}
