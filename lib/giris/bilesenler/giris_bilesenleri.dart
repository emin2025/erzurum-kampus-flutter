import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../giris_tasarimi.dart';

/// Formdaki renkler; açık ve karanlık modda aynı yerden okunur.
@immutable
class GirisPaleti {
  const GirisPaleti._({
    required this.sayfa,
    required this.metin,
    required this.ipucu,
    required this.ikincil,
    required this.cizgi,
    required this.kenarlik,
    required this.ikon,
    required this.vurgu,
    required this.sosyalZemin,
  });

  final Color sayfa;
  final Color metin;
  final Color ipucu;
  final Color ikincil;
  final Color cizgi;
  final Color kenarlik;
  final Color ikon;
  final Color vurgu;
  final Color sosyalZemin;

  static const acik = GirisPaleti._(
    sayfa: Colors.white,
    metin: GirisRenkleri.metin,
    ipucu: GirisRenkleri.ipucu,
    ikincil: GirisRenkleri.ikincil,
    cizgi: GirisRenkleri.cizgi,
    kenarlik: GirisRenkleri.kenarlik,
    ikon: GirisRenkleri.ikon,
    vurgu: GirisRenkleri.vurgu,
    sosyalZemin: Colors.white,
  );

  static const koyu = GirisPaleti._(
    sayfa: GirisRenkleri.koyuSayfa,
    metin: GirisRenkleri.koyuMetin,
    ipucu: GirisRenkleri.koyuIpucu,
    ikincil: GirisRenkleri.koyuIpucu,
    cizgi: GirisRenkleri.koyuCizgi,
    kenarlik: GirisRenkleri.koyuKenarlik,
    ikon: GirisRenkleri.koyuIkon,
    vurgu: Color(0xFF9D97FF),
    sosyalZemin: Color(0xFF15162A),
  );

  static GirisPaleti of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? koyu : acik;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Alt çizgili metin alanı
// ─────────────────────────────────────────────────────────────────────────────

/// Videodaki sade alan: solda dolu ikon, yer tutucu metin ve yalnızca metnin
/// altında bir çizgi. Odaklanınca çizgi ve ikon vurgu rengine geçer.
class GirisAlani extends StatefulWidget {
  const GirisAlani({
    super.key,
    required this.denetleyici,
    required this.etiket,
    required this.ikon,
    this.odak,
    this.sifre = false,
    this.klavye,
    this.otomatikDoldurma,
    this.eylem = TextInputAction.next,
    this.gonderilince,
    this.denetim,
    this.buyukHarf = TextCapitalization.none,
    this.bicimleyiciler,
    this.anahtar,
  });

  final TextEditingController denetleyici;
  final String etiket;
  final IconData ikon;
  final FocusNode? odak;
  final bool sifre;
  final TextInputType? klavye;
  final Iterable<String>? otomatikDoldurma;
  final TextInputAction eylem;
  final ValueChanged<String>? gonderilince;
  final FormFieldValidator<String>? denetim;
  final TextCapitalization buyukHarf;
  final List<TextInputFormatter>? bicimleyiciler;

  /// Testlerde alanı bulmak için.
  final Key? anahtar;

  @override
  State<GirisAlani> createState() => _GirisAlaniState();
}

class _GirisAlaniState extends State<GirisAlani> {
  late final FocusNode _odak = widget.odak ?? FocusNode();
  bool _gizli = true;
  bool _odakta = false;

  @override
  void initState() {
    super.initState();
    _odak.addListener(_odakDegisti);
  }

  void _odakDegisti() {
    if (_odak.hasFocus != _odakta) setState(() => _odakta = _odak.hasFocus);
  }

  @override
  void dispose() {
    _odak.removeListener(_odakDegisti);
    if (widget.odak == null) _odak.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    UnderlineInputBorder cizgi(Color renk, double kalinlik) =>
        UnderlineInputBorder(
          borderSide: BorderSide(color: renk, width: kalinlik),
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 15),
          child: AnimatedScale(
            scale: _odakta ? 1.08 : 1,
            duration: const Duration(milliseconds: 180),
            curve: GirisHareket.girisEgrisi,
            child: Icon(
              widget.ikon,
              size: 20,
              color: _odakta ? p.vurgu : p.ikon,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: TextFormField(
            key: widget.anahtar,
            controller: widget.denetleyici,
            focusNode: _odak,
            obscureText: widget.sifre && _gizli,
            enableSuggestions: !widget.sifre,
            autocorrect: false,
            keyboardType: widget.klavye,
            autofillHints: widget.otomatikDoldurma,
            textInputAction: widget.eylem,
            textCapitalization: widget.buyukHarf,
            inputFormatters: widget.bicimleyiciler,
            onFieldSubmitted: widget.gonderilince,
            validator: widget.denetim,
            cursorColor: p.vurgu,
            style: GirisYazi.alan(p.metin),
            decoration: InputDecoration(
              hintText: widget.etiket,
              hintStyle: GirisYazi.alan(p.ipucu),
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 14),
              border: cizgi(p.cizgi, 1),
              enabledBorder: cizgi(p.cizgi, 1),
              focusedBorder: cizgi(p.vurgu, 1.6),
              errorBorder: cizgi(GirisRenkleri.hata, 1),
              focusedErrorBorder: cizgi(GirisRenkleri.hata, 1.6),
              errorStyle: GirisYazi.kucuk(GirisRenkleri.hata),
              errorMaxLines: 2,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              suffixIcon: widget.sifre
                  ? IconButton(
                      tooltip: _gizli ? 'Şifreyi göster' : 'Şifreyi gizle',
                      onPressed: () => setState(() => _gizli = !_gizli),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: Icon(
                          _gizli
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          key: ValueKey(_gizli),
                          size: 20,
                          color: p.ipucu,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Basınca hafifçe küçülen dokunma yüzeyi
// ─────────────────────────────────────────────────────────────────────────────

class _Bastirilabilir extends StatefulWidget {
  const _Bastirilabilir({
    required this.child,
    required this.onTap,
    required this.yaricap,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double yaricap;

  @override
  State<_Bastirilabilir> createState() => _BastirilabilirState();
}

class _BastirilabilirState extends State<_Bastirilabilir> {
  bool _basili = false;

  void _ayarla(bool v) {
    if (widget.onTap == null || v == _basili) return;
    setState(() => _basili = v);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _basili ? 0.97 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: (_) => _ayarla(true),
          onTapUp: (_) => _ayarla(false),
          onTapCancel: () => _ayarla(false),
          borderRadius: BorderRadius.circular(widget.yaricap),
          splashColor: Colors.white.withValues(alpha: 0.12),
          highlightColor: Colors.transparent,
          child: widget.child,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Ana buton
// ─────────────────────────────────────────────────────────────────────────────

class GirisButonu extends StatelessWidget {
  const GirisButonu({
    super.key,
    required this.etiket,
    required this.onPressed,
    this.yukleniyor = false,
    this.anlam,
  });

  /// Genellikle bir [Text]; geçişte iki etiket üst üste karışabilsin diye
  /// widget olarak alınır.
  final Widget etiket;
  final VoidCallback? onPressed;
  final bool yukleniyor;

  /// Ekran okuyucu için buton adı.
  final String? anlam;

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !yukleniyor;
    return Semantics(
      button: true,
      enabled: aktif,
      label: anlam,
      excludeSemantics: anlam != null,
      child: AnimatedOpacity(
        opacity: onPressed == null && !yukleniyor ? 0.55 : 1,
        duration: const Duration(milliseconds: 150),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: [GirisRenkleri.butonSol, GirisRenkleri.butonSag],
            ),
            boxShadow: [
              BoxShadow(
                color: GirisRenkleri.butonSag.withValues(alpha: 0.18),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
              BoxShadow(
                color: GirisRenkleri.butonSol.withValues(alpha: 0.26),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: _Bastirilabilir(
            yaricap: 14,
            onTap: aktif ? onPressed : null,
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: yukleniyor
                      ? const SizedBox(
                          key: ValueKey('yukleniyor'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : DefaultTextStyle.merge(
                          key: const ValueKey('etiket'),
                          style: GirisYazi.buton(Colors.white),
                          child: etiket,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Google / Apple
// ─────────────────────────────────────────────────────────────────────────────

class SosyalGirisButonu extends StatelessWidget {
  const SosyalGirisButonu({
    super.key,
    required this.etiket,
    required this.simge,
    required this.onPressed,
    this.yukleniyor = false,
  });

  final String etiket;
  final Widget simge;
  final VoidCallback? onPressed;
  final bool yukleniyor;

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    return Semantics(
      button: true,
      label: etiket,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.sosyalZemin,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.kenarlik),
        ),
        child: _Bastirilabilir(
          yaricap: 14,
          onTap: yukleniyor ? null : onPressed,
          child: SizedBox(
            height: 52,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: yukleniyor
                    ? SizedBox(
                        key: const ValueKey('y'),
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: p.vurgu,
                        ),
                      )
                    : Row(
                        key: const ValueKey('e'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(width: 22, height: 22, child: simge),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              etiket,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GirisYazi.stil(
                                15,
                                kalinlik: 500,
                                renk: p.metin,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Google'ın çok renkli "G" işareti. Doğrudan kodla çizilir: SVG
/// paketi işareti arka planda gecikmeli işler ve o arada boş gösterir; düğme
/// yeniden kurulunca ikon bir an kayboluyordu.
class GoogleSimgesi extends StatelessWidget {
  const GoogleSimgesi({super.key, this.boyut = 21});

  final double boyut;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: boyut,
    child: const CustomPaint(painter: _GoogleBoyacisi()),
  );
}

class _GoogleBoyacisi extends CustomPainter {
  const _GoogleBoyacisi();

  // Google'ın resmî işaretinin yolları (48×48 tuvalde).
  static final _parcalar = <(Color, Path)>[
    (
      const Color(0xFFEA4335),
      Path()
        ..moveTo(24, 9.5)
        ..cubicTo(27.54, 9.5, 30.71, 10.72, 33.21, 13.1)
        ..lineTo(40.06, 6.25)
        ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
        ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
        ..lineTo(10.54, 19.41)
        ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
        ..close(),
    ),
    (
      const Color(0xFF4285F4),
      Path()
        ..moveTo(46.98, 24.55)
        ..cubicTo(46.98, 22.98, 46.83, 21.46, 46.6, 20)
        ..lineTo(24, 20)
        ..lineTo(24, 29.02)
        ..lineTo(36.94, 29.02)
        ..cubicTo(36.36, 31.98, 34.68, 34.5, 32.16, 36.2)
        ..lineTo(39.89, 42.2)
        ..cubicTo(44.4, 38.02, 46.98, 31.84, 46.98, 24.55)
        ..close(),
    ),
    (
      const Color(0xFFFBBC05),
      Path()
        ..moveTo(10.53, 28.59)
        ..cubicTo(10.05, 27.14, 9.77, 25.6, 9.77, 24)
        ..cubicTo(9.77, 22.4, 10.04, 20.86, 10.53, 19.41)
        ..lineTo(2.55, 13.22)
        ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
        ..cubicTo(0, 27.88, 0.92, 31.54, 2.56, 34.78)
        ..lineTo(10.53, 28.59)
        ..close(),
    ),
    (
      const Color(0xFF34A853),
      Path()
        ..moveTo(24, 48)
        ..cubicTo(30.48, 48, 35.93, 45.87, 39.89, 42.19)
        ..lineTo(32.16, 36.19)
        ..cubicTo(30.01, 37.64, 27.24, 38.49, 24, 38.49)
        ..cubicTo(17.74, 38.49, 12.43, 34.27, 10.53, 28.58)
        ..lineTo(2.55, 34.77)
        ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
        ..close(),
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final boya = Paint()..isAntiAlias = true;
    for (final (renk, yol) in _parcalar) {
      canvas.drawPath(yol, boya..color = renk);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GoogleBoyacisi eski) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
//  "ya da şununla devam et"
// ─────────────────────────────────────────────────────────────────────────────

class GirisAyiraci extends StatelessWidget {
  const GirisAyiraci({super.key, this.metin = 'ya da şununla devam et'});

  final String metin;

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    final cizgi = Expanded(child: Container(height: 1, color: p.cizgi));
    return Row(
      children: [
        cizgi,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(metin, style: GirisYazi.kucuk(p.ipucu)),
        ),
        cizgi,
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Metin bağlantısı (en az 44 pt dokunma alanı)
// ─────────────────────────────────────────────────────────────────────────────

class GirisBaglantisi extends StatelessWidget {
  const GirisBaglantisi({
    super.key,
    required this.metin,
    required this.onTap,
    this.on,
  });

  /// Vurgulu kısmın önündeki sade metin ("Hesabın yok mu?").
  final String? on;
  final String metin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    return Semantics(
      button: true,
      label: [?on, metin].join(' '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text.rich(
                TextSpan(
                  children: [
                    if (on != null)
                      TextSpan(
                        text: '$on  ',
                        style: GirisYazi.kucuk(
                          p.ikincil,
                        ).copyWith(fontSize: 13.5),
                      ),
                    TextSpan(text: metin, style: GirisYazi.baglanti(p.vurgu)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Sözleşme onayı
// ─────────────────────────────────────────────────────────────────────────────

class SozlesmeOnayi extends StatelessWidget {
  const SozlesmeOnayi({
    super.key,
    required this.onayli,
    required this.hatali,
    required this.degisti,
    required this.sozlesmeyiAc,
    required this.aydinlatmayiAc,
  });

  final bool onayli;
  final bool hatali;
  final ValueChanged<bool> degisti;
  final VoidCallback sozlesmeyiAc;
  final VoidCallback aydinlatmayiAc;

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    final renk = hatali ? GirisRenkleri.hata : p.ikincil;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              checked: onayli,
              label: 'Kullanıcı Sözleşmesini kabul ediyorum',
              excludeSemantics: true,
              child: InkResponse(
                onTap: () => degisti(!onayli),
                radius: 22,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: GirisHareket.girisEgrisi,
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: onayli ? p.vurgu : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: hatali
                            ? GirisRenkleri.hata
                            : (onayli ? p.vurgu : p.kenarlik),
                        width: 1.6,
                      ),
                    ),
                    child: AnimatedScale(
                      scale: onayli ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutBack,
                      child: const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: GestureDetector(
                  onTap: () => degisti(!onayli),
                  child: Text.rich(
                    TextSpan(
                      style: GirisYazi.kucuk(renk),
                      children: [
                        TextSpan(
                          text: 'Kullanıcı Sözleşmesi',
                          style: GirisYazi.kucuk(
                            hatali ? GirisRenkleri.hata : p.vurgu,
                            kalinlik: 600,
                          ).copyWith(decoration: TextDecoration.underline),
                        ),
                        const TextSpan(text: "'ni okudum, kabul ediyorum."),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Sözleşmeyi oku',
              visualDensity: VisualDensity.compact,
              onPressed: sozlesmeyiAc,
              icon: Icon(Icons.description_outlined, size: 19, color: p.ipucu),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 42),
          child: GestureDetector(
            onTap: aydinlatmayiAc,
            child: Text.rich(
              TextSpan(
                style: GirisYazi.kucuk(p.ipucu).copyWith(fontSize: 12),
                children: [
                  const TextSpan(text: 'Kişisel verilerin '),
                  TextSpan(
                    text: 'Aydınlatma Metni',
                    style: GirisYazi.kucuk(
                      p.vurgu,
                      kalinlik: 600,
                    ).copyWith(fontSize: 12),
                  ),
                  const TextSpan(text: ' kapsamında işlenir.'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
