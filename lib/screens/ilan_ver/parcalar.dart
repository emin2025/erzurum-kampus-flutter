part of '../NewPostScreenState.dart';

// İlan verme ekranının ortak parçaları: renkler, alanlar, seçenek düğmeleri,
// başlık ve alt çubuk.

/// Açık temada ekranın kendi lacivert-beyaz tonları, koyu temada uygulamanın
/// yüzey renkleri.
extension _IlanRenkleri on BuildContext {
  Color get rSayfa => isDark ? kcBg : const Color(0xFFF4F6FA);
  Color get rKart => isDark ? kcSurf : Colors.white;
  Color get rAlan => isDark ? kcSurf2 : const Color(0xFFF8FAFC);
  Color get rCizgi =>
      isDark ? const Color(0xFF2E2E2E) : const Color(0xFFE2E8F0);
  Color get rBaslik => isDark ? kcText : const Color(0xFF1E1B4B);
  Color get rGovde =>
      isDark ? const Color(0xFFD4D4D8) : const Color(0xFF475569);
  Color get rAlt => isDark ? kcSub : const Color(0xFF64748B);
  Color get rSilik => isDark ? kcMuted : const Color(0xFF8A94A6);

  /// Seçili düğmenin dolgusu (üstünde beyaz yazı durur).
  Color get rSecili =>
      isDark ? const Color(0xFF4F46E5) : const Color(0xFF1E1B4B);

  List<BoxShadow> get rGolge => isDark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0A1E1B4B),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ];

  /// İkonların koyu zeminde de seçilebilen hâli.
  Color rIkon(Color renk) =>
      isDark ? Color.lerp(renk, Colors.white, 0.3)! : renk;
  Color rIkonZemini(Color renk) => renk.withValues(alpha: isDark ? 0.2 : 0.12);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Başlık
// ─────────────────────────────────────────────────────────────────────────────

class _UstBaslik extends StatelessWidget {
  const _UstBaslik({
    required this.adim,
    required this.duzenleme,
    required this.onGeri,
  });

  final int adim;
  final bool duzenleme;
  final VoidCallback onGeri;

  static const _adimlar = ['Fotoğraf ve tür', 'Kategori', 'Detaylar'];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 18, 16),
          child: Row(
            children: [
              IconButton(
                tooltip: adim > 0 ? 'Önceki adım' : 'Kapat',
                icon: Icon(
                  adim > 0
                      ? Icons.arrow_back_ios_new_rounded
                      : Icons.close_rounded,
                  color: Colors.white,
                  size: adim > 0 ? 20 : 24,
                ),
                onPressed: onGeri,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      duzenleme ? 'İlanı Düzenle' : 'Yeni İlan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    Text(
                      '${adim + 1}/3 · ${_adimlar[adim]}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFC7D2FE),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: _egri,
                        margin: const EdgeInsets.only(left: 6),
                        width: i == adim ? 26 : 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i < adim
                              ? const Color(0xFF6EE7B7)
                              : i == adim
                              ? Colors.white
                              : Colors.white24,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: i < adim
                            ? const Icon(
                                Icons.check_rounded,
                                size: 8,
                                color: Color(0xFF064E3B),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Başlığın altındaki ince ilerleme çizgisi.
class _YuklemeCizgisi extends StatelessWidget {
  const _YuklemeCizgisi({required this.yukleme});
  final ValueListenable<_Yukleme> yukleme;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: yukleme,
    builder: (_, y, _) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: y.oran),
      duration: const Duration(milliseconds: 250),
      builder: (context, v, _) => LinearProgressIndicator(
        value: v,
        minHeight: 3,
        backgroundColor: context.rCizgi,
        valueColor: AlwaysStoppedAnimation(context.kcVurgu),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Alt çubuk — ilerleme yalnızca düğmenin yazısını yeniden çizer
// ─────────────────────────────────────────────────────────────────────────────

class _AltCubuk extends StatelessWidget {
  const _AltCubuk({required this.state});
  final _NewPostScreenState state;

  String _etiket(_Yukleme y, bool son) {
    if (state._duzenlemeYukleniyor) return 'Yükleniyor…';
    if (state._isSubmitting) {
      if (state._gizlemeBekleniyor) return 'Bilgiler gizleniyor…';
      if (y.asama == YuklemeAsamasi.medya && y.oran < 1) {
        return 'Yükleniyor %${(y.oran * 100).round()}';
      }
      return state._isEdit ? 'Kaydediliyor…' : 'Yayınlanıyor…';
    }
    if (!son) return 'Devam Et';
    return state._isEdit ? 'Değişiklikleri Kaydet' : 'İlanı Yayınla';
  }

  @override
  Widget build(BuildContext context) {
    final son = state._step == 2;
    final mesgul = state._isSubmitting || state._duzenlemeYukleniyor;

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.paddingOf(context).bottom + 14,
      ),
      decoration: BoxDecoration(
        color: context.rSayfa,
        border: Border(top: BorderSide(color: context.rCizgi)),
      ),
      child: ValueListenableBuilder<_Yukleme>(
        valueListenable: state._yukleme,
        builder: (context, y, _) => Row(
          children: [
            if (state._isSubmitting) ...[
              if (state._durdurulabilir) ...[
                _KareDugme(
                  ikon: Icons.close_rounded,
                  ipucu: 'Yüklemeyi durdur',
                  onTap: state._durdurmayiSor,
                ),
                const SizedBox(width: 12),
              ],
            ] else if (state._step > 0) ...[
              _KareDugme(
                ikon: Icons.arrow_back_ios_new_rounded,
                ipucu: 'Önceki adım',
                onTap: state._oncekiAdim,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: _AnaDugme(
                etiket: _etiket(y, son),
                ikon: son
                    ? (state._isEdit ? Icons.check_rounded : Icons.send_rounded)
                    : Icons.arrow_forward_rounded,
                mesgul: mesgul,
                onTap: son ? state._submit : state._goNext,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnaDugme extends StatelessWidget {
  const _AnaDugme({
    required this.etiket,
    required this.ikon,
    required this.mesgul,
    required this.onTap,
  });

  final String etiket;
  final IconData ikon;
  final bool mesgul;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !mesgul,
      child: _Basilabilir(
        onTap: mesgul ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: mesgul
                ? null
                : const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            color: mesgul ? context.rCizgi : null,
            borderRadius: BorderRadius.circular(16),
            boxShadow: mesgul || context.isDark
                ? null
                : [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (mesgul)
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    color: context.kcVurgu,
                    strokeWidth: 2.5,
                  ),
                )
              else
                Icon(ikon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  etiket,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: mesgul ? context.rGovde : Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KareDugme extends StatelessWidget {
  const _KareDugme({
    required this.ikon,
    required this.ipucu,
    required this.onTap,
  });

  final IconData ikon;
  final String ipucu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: ipucu,
    child: _Basilabilir(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: context.rKart,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.rCizgi, width: 1.5),
        ),
        child: Icon(ikon, size: 19, color: context.rGovde),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Bölüm, alan ve seçenekler
// ─────────────────────────────────────────────────────────────────────────────

class _AdimBasligi extends StatelessWidget {
  const _AdimBasligi(this.baslik, this.alt);
  final String baslik;
  final String alt;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        baslik,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: context.rBaslik,
          letterSpacing: -0.5,
        ),
      ),
      const SizedBox(height: 3),
      Text(alt, style: TextStyle(fontSize: 14, color: context.rAlt)),
      const SizedBox(height: 20),
    ],
  );
}

/// [_Bolum] kartının iç boşluğu.
const double _bolumBoslugu = 18;

/// Kartın içindeki yatay listeyi kartın kenarlarına kadar uzatır: düğmeler
/// boşlukta kesilmez, kartın dışına da taşmaz.
class _KartKenarinaDek extends StatelessWidget {
  const _KartKenarinaDek({required this.yukseklik, required this.child});
  final double yukseklik;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: yukseklik,
    child: LayoutBuilder(
      builder: (_, sinir) => OverflowBox(
        minWidth: sinir.maxWidth + _bolumBoslugu * 2,
        maxWidth: sinir.maxWidth + _bolumBoslugu * 2,
        child: child,
      ),
    ),
  );
}

class _Bolum extends StatelessWidget {
  const _Bolum({required this.baslik, required this.child, this.ek});
  final String baslik;
  final String? ek;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(_bolumBoslugu),
    decoration: BoxDecoration(
      color: context.rKart,
      borderRadius: BorderRadius.circular(20),
      boxShadow: context.rGolge,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: baslik,
            children: [
              if (ek != null)
                TextSpan(
                  text: '  $ek',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: context.rSilik,
                  ),
                ),
            ],
          ),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: context.rAlt,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Seçilebilir küçük düğme: eşya durumu, alt kategori, üniversite…
class _Secenek extends StatelessWidget {
  const _Secenek({
    required this.etiket,
    required this.secili,
    required this.onTap,
    this.ikon,
    this.ikonRengi,
    this.seciliRenk,
    this.ortala = false,
    this.ses,
  });

  final String etiket;
  final bool secili;
  final VoidCallback onTap;
  final IconData? ikon;
  final Color? ikonRengi;
  final Color? seciliRenk;

  /// Eşit genişlikte yan yana duran seçeneklerde yazı ortalanır.
  final bool ortala;

  /// Ekran okuyucunun söyleyeceği tam ad (kısaltmalarda).
  final String? ses;

  @override
  Widget build(BuildContext context) {
    final yazi = secili ? Colors.white : context.rGovde;
    return Semantics(
      button: true,
      selected: secili,
      label: ses ?? etiket,
      excludeSemantics: true,
      child: _Basilabilir(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: secili ? seciliRenk ?? context.rSecili : context.rAlan,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: secili ? Colors.transparent : context.rCizgi,
            ),
          ),
          child: Row(
            mainAxisSize: ortala ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (ikon != null) ...[
                Icon(
                  ikon,
                  size: 16,
                  color: secili
                      ? Colors.white
                      : context.rIkon(ikonRengi ?? context.rAlt),
                ),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  etiket,
                  textAlign: ortala ? TextAlign.center : null,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: yazi,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Alan extends StatelessWidget {
  const _Alan({
    required this.ctrl,
    required this.ipucu,
    required this.ikon,
    this.klavye,
    this.suzgecler,
    this.harf = TextCapitalization.none,
    this.vurgu = const Color(0xFF6366F1),
    this.hata,
    this.yardim,
    this.sonraki = TextInputAction.next,
    this.satir = 1,
    this.enFazla,
  });

  final TextEditingController ctrl;
  final String ipucu;
  final IconData ikon;
  final TextInputType? klavye;
  final List<TextInputFormatter>? suzgecler;
  final TextCapitalization harf;
  final Color vurgu;

  /// Alanın altında gösterilecek hata (null → hata yok).
  final String? hata;

  /// Hata yokken alanın altında duran küçük yardım metni.
  final String? yardim;
  final TextInputAction? sonraki;
  final int satir;

  /// Verilirse sınırlanır ve sayaç gösterilir.
  final int? enFazla;

  @override
  Widget build(BuildContext context) {
    final hatali = hata != null;
    final cokSatir = satir > 1;
    const kose = BorderRadius.all(Radius.circular(14));
    OutlineInputBorder kenar(Color renk, double en) => OutlineInputBorder(
      borderRadius: kose,
      borderSide: BorderSide(color: renk, width: en),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          controller: ctrl,
          keyboardType: klavye ?? (cokSatir ? TextInputType.multiline : null),
          inputFormatters: suzgecler,
          textCapitalization: harf,
          textInputAction: cokSatir ? TextInputAction.newline : sonraki,
          minLines: satir,
          maxLines: cokSatir ? satir + 4 : 1,
          maxLength: enFazla,
          style: TextStyle(
            fontSize: 15,
            height: cokSatir ? 1.45 : null,
            color: context.rBaslik,
            fontWeight: cokSatir ? FontWeight.w400 : FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: ipucu,
            hintMaxLines: cokSatir ? 3 : 1,
            hintStyle: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              height: cokSatir ? 1.45 : null,
              color: context.rSilik,
            ),
            // Çok satırlı alanda simge ilk satırın hizasında durur.
            prefixIcon: cokSatir
                ? null
                : Icon(
                    ikon,
                    size: 20,
                    color: hatali ? context.kcHata : context.rSilik,
                  ),
            filled: true,
            fillColor: hatali ? context.kcHataZemin : context.rAlan,
            border: kenar(context.rCizgi, 1),
            enabledBorder: kenar(
              hatali ? context.kcHata : context.rCizgi,
              hatali ? 1.5 : 1,
            ),
            focusedBorder: kenar(hatali ? context.kcHata : vurgu, 2),
            counterStyle: TextStyle(color: context.rSilik, fontSize: 11.5),
            contentPadding: const EdgeInsets.symmetric(
              vertical: 14,
              horizontal: 14,
            ),
          ),
        ),
        _AlanHatasi(hata),
        if (!hatali && yardim != null) _Yardim(yardim!),
      ],
    );
  }
}

class _Yardim extends StatelessWidget {
  const _Yardim(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 7, left: 4, right: 4),
    child: Text(
      metin,
      style: TextStyle(fontSize: 12, height: 1.4, color: context.rAlt),
    ),
  );
}

/// Alanın hemen altında, yumuşakça açılan nazik hata satırı.
class _AlanHatasi extends StatelessWidget {
  const _AlanHatasi(this.mesaj);
  final String? mesaj;

  @override
  Widget build(BuildContext context) {
    final m = mesaj;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: _egri,
      alignment: Alignment.topLeft,
      child: m == null
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 7, left: 4, right: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 15,
                        color: context.kcHata,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        m,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: context.kcHata,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Küçük yardımcılar
// ─────────────────────────────────────────────────────────────────────────────

/// Basınca hafifçe küçülen dokunma alanı (dokunsal geri bildirim).
class _Basilabilir extends StatefulWidget {
  const _Basilabilir({
    required this.child,
    required this.onTap,
    this.olcek = 0.97,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double olcek;

  @override
  State<_Basilabilir> createState() => _BasilabilirState();
}

class _BasilabilirState extends State<_Basilabilir> {
  bool _basili = false;

  void _ayarla(bool deger) {
    if (_basili == deger || (deger && widget.onTap == null)) return;
    setState(() => _basili = deger);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _ayarla(true),
    onTapUp: (_) => _ayarla(false),
    onTapCancel: () => _ayarla(false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _basili ? widget.olcek : 1,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Çocuğunu kısa bir gecikmeden sonra yumuşakça gösterir: çok kısa süren
/// işlemlerde ekranda bir şey yanıp sönmez.
class _GecikmeliGoster extends StatefulWidget {
  const _GecikmeliGoster({
    required this.child,
    this.gecikme = const Duration(milliseconds: 250),
  });

  final Widget child;
  final Duration gecikme;

  @override
  State<_GecikmeliGoster> createState() => _GecikmeliGosterState();
}

class _GecikmeliGosterState extends State<_GecikmeliGoster> {
  Timer? _zamanlayici;
  bool _gorunur = false;

  @override
  void initState() {
    super.initState();
    _zamanlayici = Timer(widget.gecikme, () {
      if (mounted) setState(() => _gorunur = true);
    });
  }

  @override
  void dispose() {
    _zamanlayici?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _gorunur ? 1 : 0,
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOut,
    child: widget.child,
  );
}

class _DuzenlemeYukleniyor extends StatelessWidget {
  const _DuzenlemeYukleniyor();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: context.kcVurgu,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'İlan bilgilerin getiriliyor…',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: context.rAlt,
          ),
        ),
      ],
    ),
  );
}
