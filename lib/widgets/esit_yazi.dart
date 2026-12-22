import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Yan yana duran kısa etiketler (sekmeler, adımlar) hep aynı boyda kalsın.
///
/// Telefonun yazı boyutu büyütülmüşse yazı, [etiketler]in en uzunu kendi
/// yerine sığacak kadar büyür; sığmayan etiket tek başına küçülmez ya da
/// kesilmez.
class EsitYazi extends StatelessWidget {
  const EsitYazi({
    super.key,
    required this.etiketler,
    required this.stil,
    required this.child,
    this.bosluk = 0,
  });

  final List<String> etiketler;
  final TextStyle stil;
  final Widget child;

  /// Bir etiketin payından düşülecek kenar boşluğu.
  final double bosluk;

  /// Etiketlerin en uzunu [yer]e sığacak şekilde yazı ölçeği (en az 1).
  static double olcek(
    BuildContext context, {
    required List<String> etiketler,
    required TextStyle stil,
    required double yer,
  }) {
    final istenen = MediaQuery.textScalerOf(context).scale(10) / 10;
    if (istenen <= 1) return istenen;
    return math.min(
      istenen,
      math.max(1, yer / enGenis(context, etiketler, stil)),
    );
  }

  /// En uzun etiketin, yazı büyütülmemişken kapladığı yer.
  static double enGenis(
    BuildContext context,
    List<String> etiketler,
    TextStyle stil,
  ) {
    final tam = DefaultTextStyle.of(context).style.merge(stil);
    var en = 1.0;
    for (final e in etiketler) {
      final olcu = TextPainter(
        text: TextSpan(text: e, style: tam),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      en = math.max(en, olcu.width);
      olcu.dispose();
    }
    return en;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, sinir) => MediaQuery.withClampedTextScaling(
      maxScaleFactor: olcek(
        context,
        etiketler: etiketler,
        stil: stil,
        yer: sinir.maxWidth / etiketler.length - bosluk,
      ),
      child: child,
    ),
  );
}
