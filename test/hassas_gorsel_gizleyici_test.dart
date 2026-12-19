import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:erzurum_kampus/services/hassas_gorsel_gizleyici.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

// Gizlemenin asıl vaadini piksel düzeyinde doğrular: isim penceresi net,
// geri kalan her yer ve hassas satırlar bulanık. Test görseli 4 px'lik bir
// dama tahtası: netse parlaklığın standart sapması ~127, bulanıksa ~0.

const _w = 800, _h = 500;

Future<ui.Image> _damaTahtasi() {
  final kayit = ui.PictureRecorder();
  final c = Canvas(kayit);
  c.drawRect(const Rect.fromLTWH(0, 0, 800, 500), Paint()..color = const Color(0xFFFFFFFF));
  final siyah = Paint()..color = const Color(0xFF000000);
  for (var y = 0; y < _h; y += 4) {
    for (var x = (y ~/ 4).isEven ? 0 : 4; x < _w; x += 8) {
      c.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 4, 4), siyah);
    }
  }
  return kayit.endRecording().toImage(_w, _h);
}

List<math.Point<int>> _kutu(int l, int t, int r, int b) =>
    [math.Point(l, t), math.Point(r, t), math.Point(r, b), math.Point(l, b)];

/// [merkez] etrafında [derece] döndürülmüş kutunun köşeleri.
List<math.Point<int>> _donmusKutu(math.Point<double> merkez, double w, double h, double derece) {
  final a = derece * math.pi / 180;
  math.Point<int> nokta(double x, double y) => math.Point(
        (merkez.x + x * math.cos(a) - y * math.sin(a)).round(),
        (merkez.y + x * math.sin(a) + y * math.cos(a)).round(),
      );
  return [nokta(-w / 2, -h / 2), nokta(w / 2, -h / 2), nokta(w / 2, h / 2), nokta(-w / 2, h / 2)];
}

/// [x0,x1) × [y0,y1) bölgesindeki parlaklığın standart sapması.
double _sapma(img.Image g, int x0, int y0, int x1, int y1) {
  var toplam = 0.0, kare = 0.0, n = 0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      final p = g.getPixel(x, y);
      final l = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      toplam += l;
      kare += l * l;
      n++;
    }
  }
  final ort = toplam / n;
  return math.sqrt(math.max(0, kare / n - ort * ort));
}

Future<img.Image> _isle(
  WidgetTester tester, {
  required bool tamBulanik,
  List<List<math.Point<int>>> isimler = const [],
  List<List<math.Point<int>>> hassas = const [],
}) async {
  final jpeg = await tester.runAsync(() async {
    final kaynak = await _damaTahtasi();
    try {
      return await HassasGorselGizleyici.cizimDene(
        kaynak,
        tamBulanik: tamBulanik,
        isimKoseleri: isimler,
        hassasKoseler: hassas,
      );
    } finally {
      kaynak.dispose();
    }
  });
  final g = img.decodeJpg(jpeg!);
  expect(g, isNotNull);
  expect(g!.width, _w);
  expect(g.height, _h);
  return g;
}

void main() {
  testWidgets('tam gizleme: yalnızca isim net, geri kalan her yer bulanık', (tester) async {
    final g = await _isle(
      tester,
      tamBulanik: true,
      isimler: [_kutu(100, 100, 300, 140)],
      hassas: [_kutu(100, 300, 500, 340)],
    );
    expect(_sapma(g, 170, 110, 230, 130), greaterThan(60), reason: 'isim penceresi net olmalı');
    expect(_sapma(g, 600, 40, 660, 90), lessThan(15), reason: 'zemin bulanık olmalı');
    expect(_sapma(g, 260, 310, 340, 330), lessThan(15), reason: 'kart numarası bulanık olmalı');
    expect(_sapma(g, 150, 180, 250, 220), lessThan(15), reason: 'ismin altındaki satır bulanık olmalı');
  });

  testWidgets('tam gizleme: isim bulunamazsa fotoğrafın tamamı bulanık', (tester) async {
    final g = await _isle(tester, tamBulanik: true);
    expect(_sapma(g, 170, 110, 230, 130), lessThan(15));
    expect(_sapma(g, 380, 230, 440, 270), lessThan(15));
  });

  testWidgets('güvenlik modu: fotoğraf net kalır, yalnızca hassas satır gizlenir', (tester) async {
    final g = await _isle(tester, tamBulanik: false, hassas: [_kutu(100, 300, 500, 340)]);
    expect(_sapma(g, 600, 40, 660, 90), greaterThan(60), reason: 'fotoğraf olduğu gibi kalmalı');
    expect(_sapma(g, 260, 310, 340, 330), lessThan(15), reason: 'hassas satır bulanık olmalı');
  });

  testWidgets('eğik çekilmiş kartta isim penceresi de eğik açılır', (tester) async {
    final g = await _isle(
      tester,
      tamBulanik: true,
      isimler: [_donmusKutu(const math.Point(400, 250), 240, 40, -12)],
    );
    expect(_sapma(g, 380, 240, 420, 260), greaterThan(60), reason: 'eğik pencerenin ortası net');
    // Düz bir kutu olsaydı burası da net olurdu; eğik pencerenin dışında kalır.
    expect(_sapma(g, 290, 190, 320, 205), lessThan(15), reason: 'pencere dışı bulanık');
  });

  testWidgets('isim penceresi bir numaraya taşsa bile numara açığa çıkmaz', (tester) async {
    final g = await _isle(
      tester,
      tamBulanik: true,
      isimler: [_kutu(100, 100, 400, 200)],
      hassas: [_kutu(250, 120, 400, 180)],
    );
    expect(_sapma(g, 130, 130, 190, 170), greaterThan(60), reason: 'ismin numarasız kısmı net');
    expect(_sapma(g, 300, 135, 360, 165), lessThan(15), reason: 'çakışan numara bulanık');
  });

  // Gözle kontrol için gerçekçi bir banka kartı örneği üretir:
  //   KAMPUS_GORSEL_CIKTI=<klasör> flutter test test/hassas_gorsel_gizleyici_test.dart
  final cikti = Platform.environment['KAMPUS_GORSEL_CIKTI'];
  testWidgets('örnek kart görseli (yalnızca istenirse)', (tester) async {
    await tester.runAsync(() async {
      final yaziTipi = File('C:/Windows/Fonts/arialbd.ttf');
      if (yaziTipi.existsSync()) {
        final yukleyici = FontLoader('KartYazisi')
          ..addFont(Future.value(ByteData.sublistView(yaziTipi.readAsBytesSync())));
        await yukleyici.load();
      }
      final ornek = await _ornekKart();
      for (final (ad, tam) in [('tam', true), ('guvenlik', false)]) {
        final jpeg = await HassasGorselGizleyici.cizimDene(
          ornek.gorsel,
          tamBulanik: tam,
          isimKoseleri: tam ? ornek.isimler : const [],
          hassasKoseler: ornek.hassas,
        );
        File('$cikti/ornek_kart_$ad.jpg').writeAsBytesSync(jpeg);
      }
      final png = await ornek.gorsel.toByteData(format: ui.ImageByteFormat.png);
      File('$cikti/ornek_kart_orijinal.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }, skip: cikti == null);
}

typedef _Ornek = ({
  ui.Image gorsel,
  List<List<math.Point<int>>> isimler,
  List<List<math.Point<int>>> hassas,
});

/// Masada hafif eğik duran bir banka kartı; yazı kutuları OCR'nin vereceği
/// gibi (eğik köşeler) hesaplanır.
Future<_Ornek> _ornekKart() async {
  const w = 1200.0, h = 900.0;
  const kartW = 856.0, kartH = 540.0;
  const merkez = Offset(w / 2, h / 2);
  const aci = -7 * math.pi / 180;

  ui.Paragraph yazi(String s, double boyut, {Color renk = const Color(0xFFFFFFFF), double aralik = 0.06}) {
    final b = ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'KartYazisi', fontSize: boyut))
      ..pushStyle(ui.TextStyle(
        color: renk,
        fontFamily: 'KartYazisi',
        fontSize: boyut,
        letterSpacing: boyut * aralik,
        shadows: const [ui.Shadow(color: Color(0x66000000), offset: Offset(0, 2), blurRadius: 3)],
      ))
      ..addText(s);
    return b.build()..layout(const ui.ParagraphConstraints(width: 2000));
  }

  // Kartın kendi koordinatlarında (sol üst 0,0) bir noktayı görsele taşır.
  math.Point<int> tasi(double x, double y) {
    final dx = x - kartW / 2, dy = y - kartH / 2;
    return math.Point(
      (merkez.dx + dx * math.cos(aci) - dy * math.sin(aci)).round(),
      (merkez.dy + dx * math.sin(aci) + dy * math.cos(aci)).round(),
    );
  }

  List<math.Point<int>> kutu(ui.Paragraph p, Offset konum, int bas, int son) {
    final kutular = p.getBoxesForRange(bas, son);
    final l = kutular.map((b) => b.left).reduce(math.min) + konum.dx;
    final r = kutular.map((b) => b.right).reduce(math.max) + konum.dx;
    final t = kutular.map((b) => b.top).reduce(math.min) + konum.dy;
    final a = kutular.map((b) => b.bottom).reduce(math.max) + konum.dy;
    return [tasi(l, t), tasi(r, t), tasi(r, a), tasi(l, a)];
  }

  final banka  = yazi('KAMPÜS BANK', 40);
  final numara = yazi('4111 1111 1111 1111', 58, aralik: 0.1);
  final sonKul = yazi('VALID THRU 12/27', 24);
  final isim   = yazi('NİHAT DOĞAN', 40);
  const bankaKonum  = Offset(56, 48);
  const numaraKonum = Offset(56, 290);
  const sonKulKonum = Offset(420, 380);
  const isimKonum   = Offset(56, 440);

  final kayit = ui.PictureRecorder();
  final c = Canvas(kayit);
  // Ahşap masa
  c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(w, h),
        [const Color(0xFFB08968), const Color(0xFF7F5539)]));
  for (var i = 0; i < 40; i++) {
    c.drawLine(Offset(0, i * 23.0), Offset(w, i * 23.0 + 40), Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 3);
  }

  c.save();
  c.translate(merkez.dx, merkez.dy);
  c.rotate(aci);
  c.translate(-kartW / 2, -kartH / 2);
  final kart = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, kartW, kartH), const Radius.circular(34));
  c.drawShadow(Path()..addRRect(kart), const Color(0xFF000000), 18, false);
  c.drawRRect(kart, Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(kartW, kartH),
        [const Color(0xFF1E3A8A), const Color(0xFF4F46E5), const Color(0xFF7C3AED)], [0, 0.55, 1]));
  // Çip
  c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(70, 170, 104, 80), const Radius.circular(14)),
      Paint()..color = const Color(0xFFE5C07B));
  c.drawLine(const Offset(70, 210), const Offset(174, 210), Paint()..color = const Color(0x55000000)..strokeWidth = 2);
  // Kart markası halkaları
  c.drawCircle(const Offset(724, 452), 40, Paint()..color = const Color(0xCCEF4444));
  c.drawCircle(const Offset(774, 452), 40, Paint()..color = const Color(0xCCF59E0B));
  c.drawParagraph(banka, bankaKonum);
  c.drawParagraph(numara, numaraKonum);
  c.drawParagraph(sonKul, sonKulKonum);
  c.drawParagraph(isim, isimKonum);
  c.restore();

  final gorsel = await kayit.endRecording().toImage(w.toInt(), h.toInt());
  return (
    gorsel: gorsel,
    isimler: [kutu(isim, isimKonum, 0, 11)], // OCR'de ardışık kelimeler birleşir
    hassas: [kutu(numara, numaraKonum, 0, 19)],
  );
}
