import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../widgets/kampus_bildirim.dart';
import '../bilesenler/giris_bilesenleri.dart';
import '../dalga/dalga.dart';
import '../giris_servisi.dart';
import '../giris_tasarimi.dart';

/// Şifre sıfırlama bağlantısı gönderir. Giriş ekranının dalgaları yerinde
/// kalır, yalnızca başlık ve form değişir; böylece geçiş kesintisiz görünür.
class SifreSifirlaEkrani extends StatefulWidget {
  const SifreSifirlaEkrani({super.key, this.eposta, this.servis});

  final String? eposta;
  final GirisServisi? servis;

  @override
  State<SifreSifirlaEkrani> createState() => _SifreSifirlaEkraniState();
}

class _SifreSifirlaEkraniState extends State<SifreSifirlaEkrani>
    with TickerProviderStateMixin {
  /// Eski ekranla aynı anahtar: güncellemeden önce başlamış sayaç sürer.
  static const _sayacAnahtari = 'target_time';
  static const _bekleme = 60;

  late final GirisServisi _servis = widget.servis ?? GirisServisi.instance;
  late final _eposta = TextEditingController(text: widget.eposta ?? '');
  final _odak = FocusNode();
  final _form = GlobalKey<FormState>();

  late final AnimationController _giris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  late final AnimationController _klavye = AnimationController(
    vsync: this,
    duration: GirisHareket.klavye,
  );

  bool _yukleniyor = false;
  String? _gonderilen;
  int _kalan = 0;
  Timer? _sayac;
  bool _klavyeAcik = false;
  bool _otoDenetim = false;

  @override
  void initState() {
    super.initState();
    _sayaciYukle();
  }

  @override
  void dispose() {
    _sayac?.cancel();
    _eposta.dispose();
    _odak.dispose();
    _giris.dispose();
    _klavye.dispose();
    super.dispose();
  }

  Future<void> _sayaciYukle() async {
    final prefs = await SharedPreferences.getInstance();
    final hedef = prefs.getInt(_sayacAnahtari) ?? 0;
    final simdi = DateTime.now().millisecondsSinceEpoch;
    if (hedef > simdi) _sayaciBaslat(((hedef - simdi) / 1000).ceil());
  }

  void _sayaciBaslat(int saniye) {
    if (!mounted) return;
    setState(() => _kalan = saniye);
    _sayac?.cancel();
    _sayac = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_kalan <= 1) {
        t.cancel();
        setState(() => _kalan = 0);
        SharedPreferences.getInstance().then((p) => p.remove(_sayacAnahtari));
      } else {
        setState(() => _kalan--);
      }
    });
  }

  Future<void> _gonder() async {
    FocusScope.of(context).unfocus();
    if (!(_form.currentState?.validate() ?? false)) {
      setState(() => _otoDenetim = true);
      return;
    }
    final e = _eposta.text.trim();
    setState(() => _yukleniyor = true);
    try {
      await _servis.sifreSifirla(e);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _sayacAnahtari,
        DateTime.now().millisecondsSinceEpoch + _bekleme * 1000,
      );
      if (!mounted) return;
      setState(() => _gonderilen = e);
      _sayaciBaslat(_bekleme);
    } on GirisHatasi catch (h) {
      KampusToast.hata('Bağlantı gönderilemedi', mesaj: h.mesaj);
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  void _klavyeyiIzle(bool acik) {
    if (acik == _klavyeAcik) return;
    _klavyeAcik = acik;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (acik) {
        _klavye.forward();
      } else {
        _klavye.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = GirisPaleti.of(context);
    final mq = MediaQuery.of(context);
    _klavyeyiIzle(mq.viewInsets.bottom > 0);
    final form = _icerik(p);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: p.sayfa,
      ),
      child: Scaffold(
        backgroundColor: p.sayfa,
        body: AnimatedBuilder(
          animation: Listenable.merge([_giris, _klavye]),
          child: form,
          builder: (context, form) {
            final ust = mq.padding.top;
            final k = GirisHareket.gecis.transform(_klavye.value);
            final tam = (mq.size.height * 0.36).clamp(230.0, 340.0);
            final hb = ui.lerpDouble(tam, ust + 64, k)!;
            final sy = hb / kRefYukseklik;
            final g = GirisHareket.girisEgrisi.transform(_giris.value);
            final g2 = GirisHareket.aralik(
              _giris.value,
              0.15,
              1,
              GirisHareket.girisEgrisi,
            );

            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: DalgaBoyacisi(
                      sahne: DalgaSahnesi.giris,
                      poz: DalgaPozlari.giris,
                      baslikYuksekligi: hb,
                    ),
                  ),
                ),
                Positioned(
                  left: 28,
                  right: 28,
                  top: 0,
                  height: hb * 262 / kRefYukseklik,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Opacity(
                      opacity: g * (1 - k),
                      child: Transform.translate(
                        offset: Offset(-36 * (1 - g), 0),
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Şifreni mi\nunuttun?',
                            style: GirisYazi.baslik(Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  top: ust + 8,
                  child: Semantics(
                    button: true,
                    label: 'Geri',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      borderRadius: BorderRadius.circular(22),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.arrow_back_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Geri',
                              style: GirisYazi.stil(
                                14,
                                kalinlik: 500,
                                renk: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: ClipPath(
                    clipper: SayfaKirpici(
                      baslikYuksekligi: hb,
                      kayit: 0,
                      salinim: 0,
                    ),
                    child: ColoredBox(
                      color: p.sayfa,
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          28,
                          SayfaKenari.enAlt(0, 0) * sy + 22,
                          28,
                          24 + mq.padding.bottom,
                        ),
                        child: Opacity(
                          opacity: g2,
                          child: Transform.translate(
                            offset: Offset(0, 16 * (1 - g2)),
                            child: form,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _icerik(GirisPaleti p) {
    final beklemede = _kalan > 0;
    return Form(
      key: _form,
      autovalidateMode: _otoDenetim
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'E-posta adresini yaz; şifreni yenilemen için bir bağlantı '
            'gönderelim.',
            style: GirisYazi.stil(14.5, renk: p.ikincil, yukseklik: 1.5),
          ),
          const SizedBox(height: 14),
          GirisAlani(
            anahtar: const ValueKey('alan-sifirla-eposta'),
            denetleyici: _eposta,
            odak: _odak,
            etiket: 'E-posta',
            ikon: Icons.mail_rounded,
            klavye: TextInputType.emailAddress,
            otomatikDoldurma: const [AutofillHints.email],
            eylem: TextInputAction.done,
            gonderilince: (_) {
              if (!beklemede && !_yukleniyor) _gonder();
            },
            denetim: (v) {
              final s = (v ?? '').trim();
              if (s.isEmpty) return 'E-posta adresini yaz.';
              if (!GirisServisi.epostaGecerli(s)) {
                return 'Bu e-posta adresi geçerli görünmüyor.';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          GirisButonu(
            anlam: beklemede
                ? 'Tekrar gönder, $_kalan saniye'
                : 'Bağlantıyı gönder',
            yukleniyor: _yukleniyor,
            onPressed: beklemede ? null : _gonder,
            etiket: Text(
              beklemede
                  ? 'Tekrar gönder ($_kalan sn)'
                  : (_gonderilen == null
                        ? 'Bağlantıyı gönder'
                        : 'Tekrar gönder'),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: GirisHareket.girisEgrisi,
            alignment: Alignment.topCenter,
            child: _gonderilen == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: KampusIpucu(
                      baslik: 'Bağlantı yola çıktı',
                      mesaj:
                          '$_gonderilen adresine kayıtlı bir hesap varsa '
                          'şifre yenileme bağlantısı birkaç dakika içinde '
                          'gelir. Spam klasörüne de bak.',
                      ton: KampusTon.basari,
                      ikon: Icons.mark_email_read_rounded,
                      yogun: true,
                    ),
                  ),
          ),
          const SizedBox(height: 28),
          Text(
            'Nasıl işliyor?',
            style: GirisYazi.stil(14, kalinlik: 600, renk: p.metin),
          ),
          const SizedBox(height: 12),
          for (final (i, adim) in const [
            'Kayıtlı e-posta adresini yaz ve bağlantıyı iste.',
            'E-postadaki bağlantıya dokunup yeni şifreni belirle.',
            'Yeni şifrenle giriş yap. Bağlantı bir süre sonra geçersiz olur.',
          ].indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.vurgu.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: GirisYazi.stil(12, kalinlik: 600, renk: p.vurgu),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      adim,
                      style: GirisYazi.stil(
                        13.5,
                        renk: p.ikincil,
                        yukseklik: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
