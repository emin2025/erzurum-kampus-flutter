import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../widgets/kampus_bildirim.dart';
import '../bilesenler/giris_bilesenleri.dart';
import '../dalga/dalga.dart';
import '../giris_tasarimi.dart';
import '../kampus_isareti.dart';
import 'kod_cizimleri.dart';
import 'kod_servisi.dart';

/// Kod ekranının açıldığı sahne: katlanma o ekranın başlığından başlar.
enum KodSahnesi { giris, kayit }

/// 6 haneli e-posta kodu ekranı.
///
/// Giriş ekranının dalgalı başlığı bir zarfa katlanır, kod kutuları sağdan
/// gelir. Rakamlar slot makinesi gibi aşağıdan kayarak yerleşir. Altı hane
/// dolunca kutular hapçıklara dönüşüp dönen bir halka olur; kod yanlışsa
/// kutulara geri açılır ve rakamlar sondan silinir, doğruysa halka tırtıklı
/// bir rozete kaynar ve onay işareti çizilir. Şifre yenilemede ardından yeni
/// şifre alanları gelir.
class KodEkrani extends StatefulWidget {
  const KodEkrani({
    super.key,
    required this.eposta,
    required this.amac,
    required this.bitince,
    this.servis,
    this.sahne = KodSahnesi.giris,
    this.bekle = 30,
  });

  final String eposta;
  final KodAmaci amac;

  /// Kod doğrulanınca ("Devam et") ya da şifre yenilemede yeni şifre
  /// kaydedilince çağrılır. Oturum açıp akışa geçmek çağıranın işi; bu sürede
  /// düğme yükleniyor görünür.
  final Future<void> Function(String? yeniSifre) bitince;
  final KodServisi? servis;
  final KodSahnesi sahne;

  /// Yeni kod istemeden önce beklenecek saniye.
  final int bekle;

  /// Giriş ekranından açılış: geçiş süresi yok (ilk kare giriş ekranının son
  /// karesiyle aynı), kapanırken kısa bir solma.
  static Route<void> rota(KodEkrani ekran) => PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => ekran,
    transitionsBuilder: (_, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: child,
    ),
  );

  @override
  State<KodEkrani> createState() => _KodEkraniState();
}

/// Zaman çizelgesi (saniye). Açılış ve geçişler referans videodan ölçüldü.
abstract final class _Zaman {
  // Açılış: başlık zarfa katlanır, zarf küçülür, kutular gelir.
  static const katlanma = 0.50;
  static const duzlesmeBas = 0.32, duzlesmeSon = 0.56;
  static const kuculmeBas = 0.68, kuculmeSon = 1.04;
  static const isaretBas = 0.04, isaretSon = 0.50;
  static const kutuBas = 0.86, kutuAdim = 0.05, kutuSure = 0.40;
  static const baslikBas = 0.94, baslikSon = 1.24;
  static const altBas = 1.02, altSon = 1.32;
  static const tekrarBas = 1.12, tekrarSon = 1.42;
  static const acilis = 1.50;

  // Yazma
  static const ruloGiris = 0.32, ruloCikis = 0.26;
  static const odak = 0.16, imlec = 0.10, imlecAraligi = 530;
  static const yaziGecisi = 0.32;

  // Kontrol
  static const kivrilmaBas = 0.10, kivrilmaSon = 0.74;
  static const enAzKontrol = 1.80;
  static const donusHizi = 2 * math.pi / 2.1;
  static const donusIvmesi = 0.35;

  // Hata
  static const acilma = 0.64;
  static const silmeBekle = 0.60;
  static const silmeAdim = 0.075;

  // Başarı
  static const toplanma = 0.36;
  static const rozetBas = 0.30, rozetSon = 0.58;
  static const noktaBas = 0.54, noktaSon = 0.66;
  static const onayBas = 0.64, onaySon = 0.94;
  static const dugmeBas = 0.80, dugmeSon = 1.10;
  static const sifreBas = 1.35, sifreSure = 0.46;
}

enum _Evre { giris, kontrol, hata, basari, sifre }

enum _AltTur { kod, yeniKod, bos, hata, basari, sifreOnay, sifre }

@immutable
class _Alt {
  const _Alt(this.tur, [this.mesaj = '']);
  final _AltTur tur;
  final String mesaj;
}

/// Bir kutunun rakamı ve kayma zamanları.
class _Kutu {
  String? rakam;
  double girisZamani = -100;
  String? giden;
  double cikisZamani = -100;

  void ekle(String r, double zaman) {
    rakam = r;
    girisZamani = zaman;
  }

  void sil(double zaman) {
    if (rakam == null) return;
    giden = rakam;
    cikisZamani = zaman;
    rakam = null;
  }
}

/// Ekran ölçülerinden türetilen yerleşim (videodaki oranlar, 440 genişliğe
/// göre ölçülüp ölçeklenir).
class _Yerlesim {
  _Yerlesim(Size ekran, EdgeInsets bosluk)
    : w = ekran.width,
      h = ekran.height,
      ust = bosluk.top,
      s = (ekran.width / 440).clamp(0.82, 1.0) {
    zarf = Rect.fromLTWH((w - 109 * s) / 2, ust + 50 * s, 109 * s, 74 * s);
    baslikBoyu = (w * 0.068).clamp(24.0, 30.0);
    baslikUst = zarf.bottom + 25 * s;
    altUst = baslikUst + baslikBoyu * 1.2 + 8 * s;
    aralik = 9.5 * s;
    kutuW = math.min(55 * s, (w - 48 - 5 * aralik) / 6);
    kutuH = kutuW * 1.35;
    kutuUst = altUst + 2 * 19.0 + 30 * s;
    tekrarUst = kutuUst + kutuH + 24 * s;
    halkaR = (w * 0.17).clamp(56.0, 80.0);
    rozetR = (w * 0.14).clamp(46.0, 64.0);
    halka = Offset(
      w / 2,
      math.max(h * 0.574, tekrarUst + 20 + halkaR + kutuH / 2 + 20),
    );
    // Katlanmanın bittiği büyük zarf: önce kareye yakın, sonra yassılaşır.
    kareZarf = Rect.fromLTWH(w * 0.2, h * 0.03, w * 0.6, w * 0.6);
    buyukZarf = Rect.fromCenter(
      center: Offset(w / 2, h * 0.224),
      width: w * 0.6,
      height: w * 0.6 / 1.48,
    );
  }

  final double w, h, ust, s;
  late final Rect zarf, kareZarf, buyukZarf;
  late final double baslikBoyu, baslikUst, altUst, kutuUst, tekrarUst;
  late final double kutuW, kutuH, aralik, halkaR, rozetR;
  late final Offset halka;

  double get kutuMerkezY => kutuUst + kutuH / 2;
  double get satirGenisligi => 6 * kutuW + 5 * aralik;

  Offset kutuMerkezi(double i) =>
      Offset(w / 2 + (i - 2.5) * (kutuW + aralik), kutuMerkezY);

  Size get hapcik => Size(kutuW * 0.95, kutuH * 0.97);
}

class _KodPaleti {
  _KodPaleti(GirisPaleti p, this.koyu)
    : sayfa = p.sayfa,
      metin = p.metin,
      ikincil = p.ikincil,
      vurgu = p.vurgu,
      bosKenar = koyu ? const Color(0xFF34344C) : const Color(0xFFDCDBE5),
      doluKenar = koyu ? const Color(0xFF8C8AA6) : const Color(0xFF4A4960),
      hata = koyu ? KodRenkleri.koyuHata : KodRenkleri.hata,
      ton = koyu ? const Color(0xFF2A2450) : KodRenkleri.lavanta,
      tonKenari = koyu ? const Color(0xFF4A4080) : KodRenkleri.lavantaKenar;

  final bool koyu;
  final Color sayfa, metin, ikincil, vurgu;
  final Color bosKenar, doluKenar, hata, ton, tonKenari;
}

class _KodEkraniState extends State<KodEkrani>
    with SingleTickerProviderStateMixin {
  late final KodServisi _servis = widget.servis ?? KodServisi.instance;
  bool get _sifreAmaci => widget.amac == KodAmaci.sifre;

  // ── Saat ──────────────────────────────────────────────────────────────────
  // Bütün hareketler olay zamanlarından hesaplanır. Saat yalnızca bir şey
  // oynarken çalışır; kare adımı sınırlıdır (bkz. [AdimliIlerleme]).
  late final Ticker _saat = createTicker(_tik);
  AdimliIlerleme? _adim;
  double _taban = 0;
  double _simdi = 0;
  double _uyanikSon = 0;
  bool _surekli = false;
  final _kare = ValueNotifier<int>(0);
  final _bekleyenler = <(double, Completer<void>)>[];

  bool _hareketsiz = false;
  bool _hazir = false;
  double _acilisBas = 0;

  // ── Katlanma ─────────────────────────────────────────────────────────────
  ui.Image? _baslik;
  double _baslikPiksel = 1;
  List<Offset> _kenar = const [];

  // ── Kod ──────────────────────────────────────────────────────────────────
  final _alan = TextEditingController();
  final _alanOdak = FocusNode(debugLabel: 'kod');
  final _kutular = List.generate(6, (_) => _Kutu());
  var _rakamlar = <String>[];
  double _sonRulo = 0;
  double _odakBas = 0;
  int _odakHedef = 0;
  double _odakZamani = -10;
  bool _odakGorunur = false;
  double _odakGorunurZamani = -10;
  bool _imlecAcik = true;
  double _imlecZamani = -10;
  Timer? _imlecSayaci;

  _Evre _evre = _Evre.giris;
  double _kontrolZamani = 0;
  double _hataZamani = 0;
  double _hataSuresi = _Zaman.acilma;
  double _basariZamani = 0;
  double _sifreZamani = 0;
  double _donusBas = 0;
  double _donusHizi0 = 0;
  double _donusHedef = 0;
  bool _hataKenari = false;
  String _dogruKod = '';

  // ── Yazılar ──────────────────────────────────────────────────────────────
  String _baslikMetni = 'E-postanı kontrol et';
  String _oncekiBaslik = 'E-postanı kontrol et';
  double _baslikZamani = -10;
  _Alt _alt = const _Alt(_AltTur.kod);
  _Alt _oncekiAlt = const _Alt(_AltTur.kod);
  double _altZamani = -10;

  // ── Yeniden gönderme ─────────────────────────────────────────────────────
  final _kalan = ValueNotifier<int>(0);
  Timer? _sayac;
  bool _gonderiliyor = false;

  // ── Bitiş ve şifre ───────────────────────────────────────────────────────
  bool _mesgul = false;
  final _sifreFormu = GlobalKey<FormState>();
  final _yeniSifre = TextEditingController();
  final _yeniSifre2 = TextEditingController();
  final _yeniOdak = FocusNode();
  final _yeni2Odak = FocusNode();
  bool _sifreDenetimi = false;

  @override
  void initState() {
    super.initState();
    _alanOdak.addListener(_odakDegisti);
    _sayaciBaslat(widget.bekle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hazir) return;
    _hazir = true;
    _hareketsiz = MediaQuery.disableAnimationsOf(context);
    if (_hareketsiz) {
      _acilisBas = -100;
    } else {
      _baslikHazirla();
    }
    _uyan(_Zaman.acilis);
    // Kutular yerine oturunca klavye açılır (açılış sırasında açılan klavye
    // katlanmayı bölerdi).
    _zamanaKadar(_acilisBas + _Zaman.kutuBas + _Zaman.kutuSure).then((_) {
      if (mounted && _evre == _Evre.giris) _klavyeyiAc();
    });
  }

  @override
  void dispose() {
    _saat.dispose();
    _imlecSayaci?.cancel();
    _sayac?.cancel();
    _baslik?.dispose();
    _kare.dispose();
    _kalan.dispose();
    _alanOdak.removeListener(_odakDegisti);
    for (final c in [_alan, _yeniSifre, _yeniSifre2]) {
      c.dispose();
    }
    for (final f in [_alanOdak, _yeniOdak, _yeni2Odak]) {
      f.dispose();
    }
    super.dispose();
  }

  // ── Saat ──────────────────────────────────────────────────────────────────

  void _tik(Duration gecen) {
    _simdi =
        _taban +
        _adim!.x(gecen.inMicroseconds / Duration.microsecondsPerSecond);
    _kare.value++;
    if (_bekleyenler.isNotEmpty) {
      for (final b in [..._bekleyenler]) {
        if (_simdi >= b.$1) {
          _bekleyenler.remove(b);
          b.$2.complete();
        }
      }
    }
    if (!_surekli && _simdi >= _uyanikSon && _bekleyenler.isEmpty) {
      _saat.stop();
    }
  }

  /// Saati en az [sure] saniye daha çalıştırır.
  void _uyan([double sure = 0]) {
    _uyanikSon = math.max(_uyanikSon, _simdi + sure + 0.02);
    if (_saat.isActive) return;
    _taban = _simdi;
    _adim = AdimliIlerleme(bas: 0, son: 3600, sure: const Duration(hours: 1));
    _saat.start();
  }

  Future<void> _zamanaKadar(double hedef) {
    if (_simdi >= hedef) return Future.value();
    final c = Completer<void>();
    _bekleyenler.add((hedef, c));
    _uyan(hedef - _simdi);
    return c.future;
  }

  static double _ar(double t, double a, double b, [Curve e = Curves.linear]) =>
      GirisHareket.aralik(t, a, b, e);

  // ── Katlanma görüntüsü ───────────────────────────────────────────────────

  /// Giriş (ya da kayıt) ekranının başlığını, beyaz sayfanın üstünde kalan
  /// kısmıyla bir kez çizip görüntüye çevirir; katlanma bu görüntüyle çizilir.
  void _baslikHazirla() {
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    final ekranH = mq.size.height;
    if (w <= 0 || ekranH <= 0) return;
    final kayit = widget.sahne == KodSahnesi.kayit ? 1.0 : 0.0;
    final hb = (ekranH * 0.42).clamp(250.0, 400.0);
    final sy = hb / kRefYukseklik;
    final alt = SayfaKenari.enAlt(kayit, 0) * sy + 2;
    final boyut = Size(w, alt);
    final dpr = mq.devicePixelRatio;

    final kayit1 = DalgaPozlari.kayitGecisi(1).$1;
    final kayitci = ui.PictureRecorder();
    final c = Canvas(kayitci)..scale(dpr);
    c.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & boyut),
        SayfaKenari.yol(Size(w, ekranH), hb, kayit, 0),
      ),
    );
    DalgaBoyacisi(
      sahne: kayit > 0 ? DalgaSahnesi.kayit : DalgaSahnesi.giris,
      poz: kayit > 0 ? kayit1 : DalgaPozlari.giris,
      baslikYuksekligi: hb,
    ).paint(c, boyut);
    final resim = kayitci.endRecording();
    _baslik = resim.toImageSync((w * dpr).ceil(), (alt * dpr).ceil());
    resim.dispose();
    _baslikPiksel = dpr;
    _kenar = _kenarNoktalari(w, hb, kayit);
  }

  /// Başlığın alt kenarı (soldan sağa). Kayıt sahnesinde köşeler yuvarlak.
  static List<Offset> _kenarNoktalari(double w, double hb, double kayit) {
    final sx = w / kRefGenislik;
    final sy = hb / kRefYukseklik;
    if (kayit == 0) {
      return [
        for (var j = 0; j <= 24; j++)
          Offset(w * j / 24, SayfaKenari.y(kRefGenislik * j / 24, 0, 0) * sy),
      ];
    }
    const y = SayfaKenari.kayitY;
    const r = SayfaKenari.kayitKose;
    Offset kose(double t, bool sag) {
      // (0, y+r) → (0, y) denetimli → (r, y) ikinci derece eğri.
      final px = t * t * r;
      final py = (1 - t) * (1 - t) * (y + r) + 2 * (1 - t) * t * y + t * t * y;
      final x = sag ? kRefGenislik - px : px;
      return Offset(x * sx, py * sy);
    }

    return [
      for (var k = 0; k <= 4; k++) kose(k / 4, false),
      for (var j = 1; j < 8; j++)
        Offset((r + (kRefGenislik - 2 * r) * j / 8) * sx, y * sy),
      for (var k = 4; k >= 0; k--) kose(k / 4, true),
    ];
  }

  // ── Kod girişi ───────────────────────────────────────────────────────────

  void _klavyeyiAc() {
    if (_alanOdak.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _alanOdak.requestFocus();
    }
  }

  void _odakDegisti() => _odakGorunurAyarla();

  void _odakGorunurAyarla() {
    final g = _alanOdak.hasFocus && _evre == _Evre.giris;
    if (g == _odakGorunur) return;
    _odakGorunur = g;
    _odakGorunurZamani = _simdi;
    _uyan(0.14);
    if (g) {
      _imlecBaslat();
    } else {
      _imlecSayaci?.cancel();
    }
  }

  void _imlecBaslat() {
    _imlecSayaci?.cancel();
    _imlecAcik = true;
    _imlecZamani = _simdi - _Zaman.imlec;
    _imlecSayaci = Timer.periodic(
      const Duration(milliseconds: _Zaman.imlecAraligi),
      (_) {
        if (!mounted || !_odakGorunur) return;
        _imlecAcik = !_imlecAcik;
        _imlecZamani = _simdi;
        _uyan(_Zaman.imlec);
      },
    );
  }

  void _alanMetni(String metin) {
    _alan.value = TextEditingValue(
      text: metin,
      selection: TextSelection.collapsed(offset: metin.length),
    );
  }

  /// Yanlış koddan sonra kutular yerine döndü mü (artık yazılabilir).
  bool get _hataDondu =>
      _evre == _Evre.hata && _simdi - _hataZamani >= _hataSuresi;

  /// Silme sürerken kullanıcı yazmaya başlarsa beklemez: kalan rakamlar
  /// hemen kayarak çıkar.
  void _hatadanCik() {
    if (_evre != _Evre.hata) return;
    for (final k in _kutular) {
      if (k.giden != null && k.cikisZamani > _simdi) k.cikisZamani = _simdi;
    }
    setState(() {
      _evre = _Evre.giris;
      _hataKenari = false;
    });
    _odakGorunurAyarla();
    _uyan(_Zaman.ruloCikis);
  }

  void _kutularaDokunuldu() {
    if (_hataDondu) _hatadanCik();
    if (_evre == _Evre.giris) _klavyeyiAc();
  }

  void _alanDegisti(String deger) {
    final yeni = deger.replaceAll(RegExp(r'[^0-9]'), '');
    if (_hataDondu) _hatadanCik();
    if (_evre != _Evre.giris) {
      _alanMetni(_rakamlar.join());
      return;
    }
    final hedef = yeni.length > 6 ? yeni.substring(0, 6) : yeni;
    if (hedef != deger) _alanMetni(hedef);
    final eski = _rakamlar;
    var ortak = 0;
    while (ortak < eski.length &&
        ortak < hedef.length &&
        eski[ortak] == hedef[ortak]) {
      ortak++;
    }
    if (ortak == eski.length && ortak == hedef.length) return;

    // Sondan silinir, sonra yenileri sırayla yerleşir (yapıştırmada ya da
    // SMS'ten otomatik doldurmada rakamlar kısa aralıklarla düşer).
    var gecikme = 0.0;
    for (var i = eski.length - 1; i >= ortak; i--) {
      _kutular[i].sil(_simdi + gecikme);
      gecikme += 0.04;
    }
    var sonRulo = _simdi;
    for (var i = ortak; i < hedef.length; i++) {
      final z = _simdi + gecikme;
      _kutular[i].ekle(hedef[i], z);
      sonRulo = z + _Zaman.ruloGiris;
      gecikme += 0.05;
    }
    _sonRulo = math.max(_simdi + gecikme, sonRulo);
    _rakamlar = hedef.split('');

    // Odak çerçevesi sıradaki kutuya kayar.
    final odak = math.min(_rakamlar.length, 5);
    if (odak != _odakHedef) {
      _odakBas = _odakKonumu();
      _odakHedef = odak;
      _odakZamani = _simdi;
    }
    _imlecBaslat();

    // "Tekrar deneyelim"den sonra ilk rakamla başlık geri döner.
    if (_baslikMetni != 'E-postanı kontrol et' && hedef.isNotEmpty) {
      _yaziDegistir(
        baslik: 'E-postanı kontrol et',
        alt: const _Alt(_AltTur.kod),
      );
    }
    _uyan(_sonRulo - _simdi + 0.05);
    if (_rakamlar.length == 6) unawaited(_kontrolEt());
  }

  double _odakKonumu() {
    final u = Curves.easeOut.transform(
      _ar(_simdi - _odakZamani, 0, _Zaman.odak),
    );
    return ui.lerpDouble(_odakBas, _odakHedef.toDouble(), u)!;
  }

  void _yaziDegistir({String? baslik, _Alt? alt, double? zaman}) {
    final z = zaman ?? _simdi;
    if (baslik != null && baslik != _baslikMetni) {
      _oncekiBaslik = _baslikMetni;
      _baslikMetni = baslik;
      _baslikZamani = z;
    }
    if (alt != null && (alt.tur != _alt.tur || alt.mesaj != _alt.mesaj)) {
      _oncekiAlt = _alt;
      _alt = alt;
      _altZamani = z;
    }
    _uyan(z - _simdi + _Zaman.yaziGecisi);
  }

  // ── Kontrol ──────────────────────────────────────────────────────────────

  Future<void> _kontrolEt() async {
    final kod = _rakamlar.join();
    final bas = math.max(_simdi, _sonRulo) + 0.06;
    _evre = _Evre.kontrol;
    _kontrolZamani = bas;
    _surekli = true;
    _odakGorunurAyarla();
    _alanOdak.unfocus();
    _yaziDegistir(
      baslik: 'Kodun kontrol ediliyor',
      alt: const _Alt(_AltTur.bos),
      zaman: bas,
    );
    _uyan();
    setState(() {});

    Object sonuc;
    try {
      sonuc = await _servis.kontrolEt(widget.eposta, widget.amac, kod);
    } on KodHatasi catch (e) {
      sonuc = e;
    } catch (_) {
      sonuc = const KodHatasi(KodHatasiTuru.ulasilamiyor);
    }
    // Halka en az bir tur dönsün: sonuç anında gelse de hareket yarım kalmaz.
    await _zamanaKadar(bas + _Zaman.enAzKontrol);
    if (!mounted) return;
    if (sonuc is KodKontrolu && sonuc.dogru) {
      _basariyaGec(kod);
    } else {
      _hatayaGec(sonuc);
    }
  }

  static double _kontrolDonusu(double t) {
    final u = math.max(0.0, t - _Zaman.kivrilmaBas);
    const tau = _Zaman.donusIvmesi;
    return _Zaman.donusHizi * (u - tau * (1 - math.exp(-u / tau)));
  }

  static double _kontrolHizi(double t) {
    final u = math.max(0.0, t - _Zaman.kivrilmaBas);
    return _Zaman.donusHizi * (1 - math.exp(-u / _Zaman.donusIvmesi));
  }

  void _hatayaGec(Object sonuc) {
    final t = _simdi - _kontrolZamani;
    _donusBas = _kontrolDonusu(t);
    _donusHizi0 = _kontrolHizi(t);
    // Halka dönmeyi sürdürerek tam tura tamamlanır; hapçıklar kendi
    // kutularına sırayla döner.
    const tur = 2 * math.pi;
    _donusHedef = ((_donusBas + 0.25 * math.pi) / tur).ceil() * tur;
    _hataSuresi = _Zaman.acilma + 0.22 * (_donusHedef - _donusBas) / tur;
    _evre = _Evre.hata;
    _hataZamani = _simdi;
    _surekli = false;
    _hataKenari = true;

    final String mesaj;
    var yeniKod = false;
    if (sonuc is KodKontrolu) {
      final kalan = sonuc.kalan;
      if (kalan == 0) {
        mesaj = const KodHatasi(KodHatasiTuru.kilit).mesaj;
        yeniKod = true;
      } else if (kalan != null && kalan <= 2) {
        mesaj = 'Bu kod doğru değil. $kalan hakkın kaldı.';
      } else {
        mesaj = 'Bu kod doğru değil.';
      }
    } else if (sonuc is KodHatasi) {
      mesaj = sonuc.tur == KodHatasiTuru.ulasilamiyor
          ? 'Bağlantı kurulamadı. Kodu tekrar yaz.'
          : sonuc.mesaj;
      yeniKod = sonuc.yeniKodGerekli;
    } else {
      mesaj = 'Bu kod doğru değil.';
    }
    HapticFeedback.mediumImpact();
    _yaziDegistir(
      baslik: 'Tekrar deneyelim',
      alt: _Alt(_AltTur.hata, mesaj),
      zaman: _simdi + 0.08,
    );

    // Kutular yerine oturunca rakamlar sondan tek tek silinir.
    final silmeBas = _simdi + _hataSuresi + _Zaman.silmeBekle;
    for (var i = 5; i >= 0; i--) {
      _kutular[i].sil(silmeBas + (5 - i) * _Zaman.silmeAdim);
    }
    _rakamlar = [];
    _alanMetni('');
    _odakBas = 0;
    _odakHedef = 0;
    _odakZamani = -10;
    final son = silmeBas + 5 * _Zaman.silmeAdim + _Zaman.ruloCikis;
    if (yeniKod && _kalan.value > 0) {
      // Bu kod artık kullanılamaz; yeni kod düğmesi hemen hazır olsun.
      _sayac?.cancel();
      _kalan.value = 0;
    }
    setState(() {});
    _zamanaKadar(son).then((_) {
      if (!mounted || _evre != _Evre.hata) return;
      setState(() {
        _evre = _Evre.giris;
        _hataKenari = false;
      });
      _odakGorunurAyarla();
      _klavyeyiAc();
    });
  }

  void _basariyaGec(String kod) {
    final t = _simdi - _kontrolZamani;
    _donusBas = _kontrolDonusu(t);
    _donusHizi0 = _kontrolHizi(t);
    _dogruKod = kod;
    _evre = _Evre.basari;
    _basariZamani = _simdi;
    _surekli = false;
    _sayac?.cancel();
    HapticFeedback.lightImpact();
    _yaziDegistir(
      baslik: _sifreAmaci ? 'Kod doğru' : 'Doğrulandın',
      alt: _Alt(_sifreAmaci ? _AltTur.sifreOnay : _AltTur.basari),
    );
    _uyan(_Zaman.dugmeSon + 0.05);
    setState(() {});
    if (_sifreAmaci) {
      _zamanaKadar(_basariZamani + _Zaman.sifreBas).then((_) {
        if (!mounted || _evre != _Evre.basari) return;
        setState(() {
          _evre = _Evre.sifre;
          _sifreZamani = _simdi;
        });
        _yaziDegistir(
          baslik: 'Yeni şifreni belirle',
          alt: const _Alt(_AltTur.sifre),
        );
        _uyan(_Zaman.sifreSure + 0.05);
        _zamanaKadar(_sifreZamani + _Zaman.sifreSure).then((_) {
          if (mounted && _evre == _Evre.sifre) _yeniOdak.requestFocus();
        });
      });
    }
  }

  // ── Yeniden gönderme ─────────────────────────────────────────────────────

  void _sayaciBaslat(int saniye) {
    _sayac?.cancel();
    _kalan.value = math.max(0, saniye);
    if (_kalan.value == 0) return;
    _sayac = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_kalan.value <= 1) {
        t.cancel();
        _kalan.value = 0;
      } else {
        _kalan.value--;
      }
    });
  }

  Future<void> _tekrarGonder() async {
    if (_gonderiliyor || _kalan.value > 0) return;
    if (_evre != _Evre.giris && _evre != _Evre.hata) return;
    setState(() => _gonderiliyor = true);
    try {
      final bekle = await _servis.gonder(widget.eposta, widget.amac);
      if (!mounted) return;
      _sayaciBaslat(bekle);
      _yaziDegistir(
        baslik: 'E-postanı kontrol et',
        alt: const _Alt(_AltTur.yeniKod),
      );
    } on KodHatasi catch (e) {
      if (!mounted) return;
      if (e.tur == KodHatasiTuru.bekle && (e.bekle ?? 0) <= 90) {
        _sayaciBaslat(e.bekle ?? 30);
      } else {
        KampusToast.hata('Kod gönderilemedi', mesaj: e.mesaj);
      }
    } finally {
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  // ── Bitiş ────────────────────────────────────────────────────────────────

  Future<void> _bitir(String? yeniSifre) async {
    if (_mesgul) return;
    setState(() => _mesgul = true);
    try {
      await widget.bitince(yeniSifre);
    } catch (_) {
      if (mounted) {
        KampusToast.hata(
          'Bir şeyler ters gitti',
          mesaj: 'Giriş ekranından tekrar deneyebilirsin.',
        );
      }
    } finally {
      if (mounted) setState(() => _mesgul = false);
    }
  }

  Future<void> _sifreyiKaydet() async {
    FocusScope.of(context).unfocus();
    if (!(_sifreFormu.currentState?.validate() ?? false)) {
      setState(() => _sifreDenetimi = true);
      return;
    }
    if (_mesgul) return;
    setState(() => _mesgul = true);
    final yeni = _yeniSifre.text;
    try {
      await _servis.sifreyiYenile(widget.eposta, _dogruKod, yeni);
    } on KodHatasi catch (e) {
      if (mounted) {
        setState(() => _mesgul = false);
        KampusToast.hata(
          'Şifre kaydedilemedi',
          mesaj: e.tur == KodHatasiTuru.gecersiz
              ? 'Şifre 6–128 karakter olmalı.'
              : e.mesaj,
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _mesgul = false);
    await _bitir(yeni);
  }

  // ── Arayüz ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final gp = GirisPaleti.of(context);
    final p = _KodPaleti(gp, gp == GirisPaleti.koyu);
    final mq = MediaQuery.of(context);
    final y = _Yerlesim(mq.size, mq.padding);

    return PopScope(
      canPop: !_mesgul,
      child: Scaffold(
        backgroundColor: p.sayfa,
        resizeToAvoidBottomInset: false,
        body: AnimatedBuilder(
          animation: _kare,
          builder: (context, _) => _sahne(context, y, p, mq),
        ),
      ),
    );
  }

  Widget _sahne(
    BuildContext context,
    _Yerlesim y,
    _KodPaleti p,
    MediaQueryData mq,
  ) {
    final at = _simdi - _acilisBas;
    final katlaniyor = _baslik != null && at < _Zaman.katlanma;
    if (_baslik != null && !katlaniyor) {
      // Katlanma bitti: görüntü bir daha çizilmez.
      final b = _baslik!;
      _baslik = null;
      SchedulerBinding.instance.addPostFrameCallback((_) => b.dispose());
    }

    // Zarf: kareye yakın → yassı büyük zarf → başlık yerindeki küçük zarf.
    final zarf = at < _Zaman.kuculmeBas
        ? Rect.lerp(
            y.kareZarf,
            y.buyukZarf,
            _ar(at, _Zaman.duzlesmeBas, _Zaman.duzlesmeSon, GirisHareket.gecis),
          )!
        : Rect.lerp(
            y.buyukZarf,
            y.zarf,
            _ar(at, _Zaman.kuculmeBas, _Zaman.kuculmeSon, GirisHareket.gecis),
          )!;

    // İşaret: sol üstten zarfın ortasına.
    final isaretHedef = zarfIsaretAlani(zarf, KampusIsareti.oran);
    Rect isaret;
    double isaretOpakligi;
    if (widget.sahne == KodSahnesi.giris) {
      const ih = 40 * 0.55;
      final bas = Rect.fromLTWH(
        28,
        y.ust + 30 - ih / 2,
        ih * KampusIsareti.oran,
        ih,
      );
      isaret = Rect.lerp(
        bas,
        isaretHedef,
        _ar(at, _Zaman.isaretBas, _Zaman.isaretSon, GirisHareket.gecis),
      )!;
      isaretOpakligi = 1;
    } else {
      isaret = isaretHedef;
      isaretOpakligi = _ar(at, 0.30, 0.52);
    }

    final acikZemin = !p.koyu && at > 0.36;
    final dolgun = p.koyu ? Brightness.light : Brightness.dark;

    // Yazıların açılış girişi.
    final baslikG = _ar(at, _Zaman.baslikBas, _Zaman.baslikSon, Curves.easeOut);
    final altG = _ar(at, _Zaman.altBas, _Zaman.altSon, Curves.easeOut);
    final tekrarG = _ar(at, _Zaman.tekrarBas, _Zaman.tekrarSon, Curves.easeOut);

    // Evrelere göre görünürlükler.
    final tb = _simdi - _basariZamani;
    final basarili = _evre == _Evre.basari || _evre == _Evre.sifre;
    final geriGorunur = basarili && !_sifreAmaci
        ? 1 - _ar(tb, 0, 0.2)
        : tekrarG;
    final tekrarEvresi = switch (_evre) {
      _Evre.kontrol => 1 - _ar(_simdi - _kontrolZamani, 0, 0.2),
      _Evre.basari || _Evre.sifre => 0.0,
      _Evre.hata => _ar(_simdi - _hataZamani, _hataSuresi * 0.6, _hataSuresi),
      _Evre.giris => 1.0,
    };
    final tekrarGorunur = tekrarEvresi * tekrarG;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (acikZemin ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: p.sayfa,
                systemNavigationBarIconBrightness: dolgun,
              ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1) Başlığın katlanması ya da zarf.
          Positioned.fill(
            key: const ValueKey('zarf'),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: katlaniyor
                    ? KatlanmaBoyacisi(
                        baslik: _baslik!,
                        pikselOrani: _baslikPiksel,
                        kenar: _kenar,
                        hedef: zarf,
                        u: _ar(at, 0, _Zaman.katlanma),
                      )
                    : _ZarfBoyacisi(zarf),
              ),
            ),
          ),

          // 2) İşaret.
          Positioned(
            key: const ValueKey('isaret'),
            left: isaret.left,
            top: isaret.top,
            child: IgnorePointer(
              child: Opacity(
                opacity: isaretOpakligi,
                child: Transform.scale(
                  scale: isaret.height / 40,
                  alignment: Alignment.topLeft,
                  child: const KampusIsareti(yukseklik: 40),
                ),
              ),
            ),
          ),

          // 3) Başlık ve alt başlık.
          Positioned(
            key: const ValueKey('baslik'),
            left: 24,
            right: 24,
            top: y.baslikUst,
            child: IgnorePointer(
              child: Opacity(
                opacity: baslikG,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - baslikG)),
                  child: _gecisli<String>(
                    _oncekiBaslik,
                    _baslikMetni,
                    _simdi - _baslikZamani,
                    (m) => Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        m,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GirisYazi.stil(
                          y.baslikBoyu,
                          kalinlik: 400,
                          renk: p.metin,
                          harfAraligi: -0.4,
                          yukseklik: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('alt'),
            left: 28,
            right: 28,
            top: y.altUst,
            child: IgnorePointer(
              child: Opacity(
                opacity: altG,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - altG)),
                  child: _gecisli<_Alt>(
                    _oncekiAlt,
                    _alt,
                    _simdi - _altZamani,
                    (a) => _altMetin(a, p),
                  ),
                ),
              ),
            ),
          ),

          // 4) Kutular, hapçıklar ve rozet.
          Positioned.fill(
            key: const ValueKey('kutular'),
            child: IgnorePointer(
              child: CustomPaint(
                painter: KodBoyacisi(
                  kutular: _kutuCizimleri(y, p),
                  odak: _odakCizimi(y, p),
                  rozet: _rozetCizimi(y),
                  zemin: p.sayfa,
                  metinRengi: p.metin,
                  tonRengi: p.ton,
                  tonKenari: p.tonKenari,
                  surum: _kare.value,
                ),
              ),
            ),
          ),

          // 5) Görünmez kod alanı (klavye, yapıştırma, SMS'ten doldurma).
          if (_evre != _Evre.sifre && !basarili)
            Positioned(
              key: const ValueKey('alan'),
              left: (y.w - y.satirGenisligi) / 2,
              top: y.kutuUst,
              width: y.satirGenisligi,
              height: y.kutuH,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _evre == _Evre.giris || _hataDondu
                    ? _kutularaDokunuldu
                    : null,
                child: IgnorePointer(
                  ignoring: _evre != _Evre.giris,
                  child: Opacity(
                    opacity: 0,
                    alwaysIncludeSemantics: true,
                    child: Semantics(
                      label: 'Doğrulama kodu, 6 hane',
                      child: TextField(
                        key: const ValueKey('kod-alani'),
                        controller: _alan,
                        focusNode: _alanOdak,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: _alanDegisti,
                        showCursor: false,
                        enableInteractiveSelection: false,
                        autocorrect: false,
                        enableSuggestions: false,
                        cursorColor: Colors.transparent,
                        style: const TextStyle(
                          color: Colors.transparent,
                          fontSize: 16,
                        ),
                        decoration: const InputDecoration.collapsed(
                          hintText: '',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 6) Yeniden gönderme.
          Positioned(
            key: const ValueKey('tekrar'),
            left: 24,
            right: 24,
            top: y.tekrarUst,
            child: _Soluk(
              opaklik: tekrarGorunur,
              child: Transform.translate(
                offset: Offset(0, 6 * (1 - tekrarG)),
                child: Center(child: _tekrarSatiri(p)),
              ),
            ),
          ),

          // 7) Şifre yenileme formu.
          if (_evre == _Evre.sifre) _sifreBolumu(y, p),

          // 8) Doğrulandı: devam düğmesi.
          if (_evre == _Evre.basari && !_sifreAmaci)
            _devamDugmesi(y, p, mq, tb),

          // 9) Geri.
          Positioned(
            key: const ValueKey('geri'),
            left: 8,
            top: y.ust + 6,
            child: _Soluk(
              opaklik: geriGorunur,
              child: _GeriDugmesi(
                renk: p.metin,
                onTap: _mesgul ? null : () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// İki yazı arasında yumuşak geçiş: eskisi söner, yenisi hafifçe yükselerek
  /// belirir. [t] değişimden bu yana geçen süre (negatifse henüz eski).
  Widget _gecisli<T>(T eski, T yeni, double t, Widget Function(T) kur) {
    final c = _ar(t, 0, _Zaman.yaziGecisi);
    if (c >= 1 || eski == yeni) return kur(yeni);
    final cikis = 1 - _ar(c, 0, 0.55, Curves.easeIn);
    final giris = _ar(c, 0.35, 1, Curves.easeOut);
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Opacity(opacity: cikis, child: kur(eski)),
        Opacity(
          opacity: giris,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - giris)),
            child: kur(yeni),
          ),
        ),
      ],
    );
  }

  Widget _altMetin(_Alt a, _KodPaleti p) {
    final gri = GirisYazi.stil(13.5, renk: p.ikincil, yukseklik: 1.4);
    Widget tek(String m, TextStyle s) => Text(
      m,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: s,
    );
    return switch (a.tur) {
      _AltTur.kod || _AltTur.yeniKod => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tek(
            a.tur == _AltTur.kod
                ? 'Kodu şu adrese gönderdik'
                : 'Yeni kodu şu adrese gönderdik',
            gri,
          ),
          Text(
            widget.eposta,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GirisYazi.stil(
              13.5,
              kalinlik: 600,
              renk: p.metin,
              yukseklik: 1.4,
            ),
          ),
        ],
      ),
      _AltTur.bos => const SizedBox(height: 38),
      _AltTur.hata => tek(
        a.mesaj,
        GirisYazi.stil(13.5, kalinlik: 500, renk: p.hata, yukseklik: 1.4),
      ),
      _AltTur.basari => tek('E-posta adresin onaylandı.', gri),
      _AltTur.sifreOnay => tek('Şimdi yeni şifreni belirleyebilirsin.', gri),
      _AltTur.sifre => tek('En az 6 karakterli yeni bir şifre seç.', gri),
    };
  }

  Widget _tekrarSatiri(_KodPaleti p) {
    return ValueListenableBuilder<int>(
      valueListenable: _kalan,
      builder: (context, kalan, _) {
        final stil = GirisYazi.stil(
          13,
          renk: p.ikincil,
        ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
        if (_gonderiliyor) return Text('Gönderiliyor…', style: stil);
        if (kalan > 0) {
          return Text('Kodu tekrar gönder ($kalan sn)', style: stil);
        }
        return GirisBaglantisi(
          metin: 'Kodu tekrar gönder',
          onTap: _tekrarGonder,
        );
      },
    );
  }

  Widget _sifreBolumu(_Yerlesim y, _KodPaleti p) {
    final ts = _simdi - _sifreZamani;
    final g = _ar(ts, 0.10, _Zaman.sifreSure, Curves.easeOut);
    return Positioned(
      key: const ValueKey('sifre'),
      left: 28,
      right: 28,
      top: y.kutuUst - 10,
      child: _Soluk(
        opaklik: g,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - g)),
          child: AutofillGroup(
            child: Form(
              key: _sifreFormu,
              autovalidateMode: _sifreDenetimi
                  ? AutovalidateMode.onUserInteraction
                  : AutovalidateMode.disabled,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GirisAlani(
                    anahtar: const ValueKey('alan-yeni-sifre'),
                    denetleyici: _yeniSifre,
                    odak: _yeniOdak,
                    etiket: 'Yeni şifre',
                    ikon: Icons.lock_rounded,
                    sifre: true,
                    otomatikDoldurma: const [AutofillHints.newPassword],
                    gonderilince: (_) => _yeni2Odak.requestFocus(),
                    denetim: (v) {
                      final s = v ?? '';
                      if (s.length < 6) return 'En az 6 karakter olmalı.';
                      if (s.length > 128) {
                        return 'En fazla 128 karakter olabilir.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 6),
                  GirisAlani(
                    anahtar: const ValueKey('alan-yeni-sifre2'),
                    denetleyici: _yeniSifre2,
                    odak: _yeni2Odak,
                    etiket: 'Yeni şifre tekrar',
                    ikon: Icons.verified_user_rounded,
                    sifre: true,
                    otomatikDoldurma: const [AutofillHints.newPassword],
                    eylem: TextInputAction.done,
                    gonderilince: (_) => _sifreyiKaydet(),
                    denetim: (v) =>
                        v != _yeniSifre.text ? 'Şifreler aynı değil.' : null,
                  ),
                  const SizedBox(height: 22),
                  GirisButonu(
                    anlam: 'Şifreyi kaydet',
                    yukleniyor: _mesgul,
                    onPressed: _mesgul ? null : _sifreyiKaydet,
                    etiket: const Text('Şifreyi kaydet'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _devamDugmesi(
    _Yerlesim y,
    _KodPaleti p,
    MediaQueryData mq,
    double tb,
  ) {
    final g = _ar(tb, _Zaman.dugmeBas, _Zaman.dugmeSon, Curves.easeOut);
    return Positioned(
      key: const ValueKey('devam'),
      left: 24,
      right: 24,
      bottom: mq.padding.bottom + 24,
      child: _Soluk(
        opaklik: g,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - g)),
          child: GirisButonu(
            anlam: 'Devam et',
            yukleniyor: _mesgul,
            onPressed: _mesgul ? null : () => _bitir(null),
            etiket: const Text('Devam et'),
          ),
        ),
      ),
    );
  }

  // ── Kutu çizimleri ───────────────────────────────────────────────────────

  static const _egim = -0.35;

  List<KutuCizimi> _kutuCizimleri(_Yerlesim y, _KodPaleti p) {
    final at = _simdi - _acilisBas;
    final adim = y.kutuH * 0.62;
    final r0 = Radius.circular(y.kutuW * 0.2);
    final sonuc = <KutuCizimi>[];
    final tk = _simdi - _kontrolZamani;

    for (var i = 0; i < 6; i++) {
      final k = _kutular[i];
      var merkez = y.kutuMerkezi(i.toDouble());
      var boyut = Size(y.kutuW, y.kutuH);
      var yaricap = r0;
      var aci = 0.0;
      var dolgu = 0.0;
      var tonlama = 0.0;
      var opaklik = 1.0;
      var rakamOp = 1.0;

      // Açılış: sağdan, eğik ve basamak basamak gelir.
      final ti = at - (_Zaman.kutuBas + i * _Zaman.kutuAdim);
      final g = GirisHareket.kubikCikis.transform(
        (ti / _Zaman.kutuSure).clamp(0.0, 1.0),
      );
      if (g < 1) {
        merkez += Offset(46, -22 - 5.0 * i) * y.s * (1 - g);
        aci = 0.30 * (1 - g);
        opaklik = _ar(ti, 0, _Zaman.kutuSure * 0.6);
      }

      if (_evre == _Evre.basari || _evre == _Evre.sifre) {
        // Halka içe toplanır, hapçıklar çiçek yaprağına döner; rozet örter.
        final t = _simdi - _basariZamani;
        final c = GirisHareket.gecis.transform(_ar(t, 0, _Zaman.toplanma));
        final r = ui.lerpDouble(y.halkaR, y.rozetR * 0.60, c)!;
        final fi = _donusBas + _donusHizi0 * 0.30 * (1 - math.exp(-t / 0.30));
        final teta = (i - 2.5) * math.pi / 3 + fi;
        merkez = y.halka + Offset(math.sin(teta), -math.cos(teta)) * r;
        boyut = Size.lerp(y.hapcik, Size(y.rozetR * 0.86, y.rozetR * 0.66), c)!;
        yaricap = Radius.elliptical(boyut.width / 2, boyut.height / 2);
        aci = teta + _egim * (1 - c);
        dolgu = 1;
        tonlama = 1;
        rakamOp = 0;
        opaklik = 1 - _ar(t, _Zaman.rozetBas + 0.08, _Zaman.rozetSon);
      } else if (_evre == _Evre.kontrol || _evre == _Evre.hata) {
        double e;
        double kayma;
        final dalga = 0.10 * math.sin(2 * math.pi * 0.75 * tk + i * 1.3);
        if (_evre == _Evre.kontrol) {
          e = GirisHareket.gecis.transform(
            _ar(tk, _Zaman.kivrilmaBas, _Zaman.kivrilmaSon),
          );
          kayma = (_kontrolDonusu(tk) + dalga * e) * y.halkaR;
          tonlama = _ar(tk, 0, 0.18);
          dolgu = _ar(tk, 0.06 + i * 0.035, 0.40 + i * 0.035, Curves.easeInOut);
          rakamOp = 1 - _ar(tk, 0.20 + i * 0.03, 0.48 + i * 0.03);
        } else {
          final th = _simdi - _hataZamani;
          final s = _ar(th, 0, _hataSuresi);
          e = 1 - GirisHareket.gecis.transform(s);
          // Dönüş, başlangıç hızıyla sürüp tam turda durur (Hermite).
          final u = _ar(th, 0, _hataSuresi * 0.8);
          final mesafe = _donusHedef - _donusBas;
          final sure = _hataSuresi * 0.8;
          final fi =
              _donusBas +
              mesafe * (3 * u * u - 2 * u * u * u) +
              _donusHizi0 * sure * (u * u * u - 2 * u * u + u);
          kayma = (fi - _donusHedef + dalga * e) * y.halkaR;
          final ters = 5 - i;
          dolgu =
              1 -
              _ar(s, 0.25 + ters * 0.03, 0.75 + ters * 0.03, Curves.easeInOut);
          tonlama = 1 - _ar(s, 0.5, 1);
          rakamOp = _ar(s, 0.45, 0.9);
        }
        final (konum, teta) = _kivrim(y, i, e, kayma);
        merkez = konum;
        boyut = Size.lerp(Size(y.kutuW, y.kutuH), y.hapcik, e)!;
        yaricap = Radius.elliptical(
          ui.lerpDouble(r0.x, boyut.width / 2, e)!,
          ui.lerpDouble(r0.y, boyut.height / 2, e)!,
        );
        aci = teta + _egim * e;
      }

      final dolu =
          k.rakam != null ||
          (k.giden != null && _simdi < k.cikisZamani + _Zaman.ruloCikis * 0.5);
      final kenar = _hataKenari && dolu
          ? p.hata
          : (dolu ? p.doluKenar : p.bosKenar);
      sonuc.add(
        KutuCizimi(
          merkez: merkez,
          boyut: boyut,
          yaricap: yaricap,
          aci: aci,
          dolgu: dolgu,
          renk: KodRenkleri.hapcik[i],
          tonlama: tonlama,
          kenar: kenar,
          kenarKalinlik: 1.3,
          rakamlar: rakamOp > 0 ? _rakamCizimleri(k, adim, rakamOp) : const [],
          opaklik: opaklik,
        ),
      );
    }
    return sonuc;
  }

  /// Satırın bir çember yayına kıvrılması: [e] 0'da düz satır, 1'de halka.
  /// [kayma] hapçıkların yay boyunca kayması (halkada dönüş).
  static (Offset, double) _kivrim(_Yerlesim y, int i, double e, double kayma) {
    final r = y.halkaR;
    final d = ui.lerpDouble(y.kutuW + y.aralik, r * math.pi / 3, e)!;
    final s = (i - 2.5) * d + kayma * e;
    final ustY = ui.lerpDouble(y.kutuMerkezY, y.halka.dy - r, e)!;
    if (e < 1e-4) return (Offset(y.w / 2 + s, ustY), 0);
    final k = e / r;
    final teta = s * k;
    final merkez = Offset(y.w / 2, ustY + 1 / k);
    return (merkez + Offset(math.sin(teta), -math.cos(teta)) / k, teta);
  }

  /// Slot makinesi: yazılan rakam, önceki iki rakamı geçerek aşağıdan gelir;
  /// silinen rakam aşağı kayarak çıkar.
  List<RakamCizimi> _rakamCizimleri(_Kutu k, double adim, double op) {
    final liste = <RakamCizimi>[];
    final r = k.rakam;
    if (r != null) {
      final t = _simdi - k.girisZamani;
      if (t >= _Zaman.ruloGiris) {
        liste.add(RakamCizimi(r, 0, op));
      } else if (t >= 0) {
        final u = GirisHareket.kubikCikis.transform(t / _Zaman.ruloGiris);
        final d = int.parse(r);
        for (var j = 0; j < 3; j++) {
          liste.add(
            RakamCizimi(
              '${(d - j + 10) % 10}',
              -j * adim + 3 * adim * (1 - u),
              op * (j == 0 ? ui.lerpDouble(0.3, 1, u)! : 0.38),
            ),
          );
        }
      }
    }
    final giden = k.giden;
    if (giden != null) {
      final t = _simdi - k.cikisZamani;
      if (t < 0) {
        liste.add(RakamCizimi(giden, 0, op));
      } else if (t < _Zaman.ruloCikis) {
        final u = Curves.easeInCubic.transform(t / _Zaman.ruloCikis);
        final d = int.parse(giden);
        for (var j = 0; j < 3; j++) {
          liste.add(
            RakamCizimi(
              '${(d - j + 10) % 10}',
              -j * adim + 3 * adim * u,
              op * (j == 0 ? ui.lerpDouble(1, 0.2, u)! : 0.38 * (1 - u / 2)),
            ),
          );
        }
      }
    }
    return liste;
  }

  OdakCizimi? _odakCizimi(_Yerlesim y, _KodPaleti p) {
    final at = _simdi - _acilisBas;
    final giris = _ar(
      at,
      _Zaman.kutuBas + _Zaman.kutuSure * 0.7,
      _Zaman.kutuBas + _Zaman.kutuSure * 0.7 + 0.15,
    );
    final gz = _ar(_simdi - _odakGorunurZamani, 0, 0.12);
    final op = giris * (_odakGorunur ? gz : 1 - gz);
    if (op <= 0) return null;
    final x = y.kutuMerkezi(_odakKonumu()).dx;
    final imlec = _rakamlar.length < 6
        ? (() {
            final c = _ar(_simdi - _imlecZamani, 0, _Zaman.imlec);
            return _imlecAcik ? c : 1 - c;
          })()
        : 0.0;
    return OdakCizimi(
      alan: Rect.fromCenter(
        center: Offset(x, y.kutuMerkezY),
        width: y.kutuW,
        height: y.kutuH,
      ),
      yaricap: y.kutuW * 0.2,
      renk: p.vurgu,
      opaklik: op,
      imlec: imlec,
    );
  }

  RozetCizimi? _rozetCizimi(_Yerlesim y) {
    if (_evre != _Evre.basari && _evre != _Evre.sifre) return null;
    final t = _simdi - _basariZamani;
    // Şifre formuna geçerken rozet küçülerek söner.
    final ts = _evre == _Evre.sifre ? _simdi - _sifreZamani : 0.0;
    final cik = _ar(ts, 0, _Zaman.sifreSure * 0.6, Curves.easeIn);
    return RozetCizimi(
      merkez: y.halka,
      yaricap: y.rozetR * (1 - 0.35 * cik),
      rozet: _ar(t, _Zaman.rozetBas, _Zaman.rozetSon, Curves.easeOut),
      nokta: _ar(t, _Zaman.noktaBas, _Zaman.noktaSon, Curves.easeOut),
      onay: _ar(t, _Zaman.onayBas, _Zaman.onaySon, Curves.easeInOut),
      opaklik: 1 - cik,
    );
  }
}

/// Küçük zarf (katlanma bittikten sonra).
class _ZarfBoyacisi extends CustomPainter {
  _ZarfBoyacisi(this.zarf);
  final Rect zarf;

  @override
  void paint(Canvas canvas, Size size) => zarfCiz(canvas, zarf);

  @override
  bool shouldRepaint(_ZarfBoyacisi eski) => eski.zarf != zarf;
}

/// Saydamlığa göre dokunmayı ve ekran okuyucuyu da kapatan sarmalayıcı.
class _Soluk extends StatelessWidget {
  const _Soluk({required this.opaklik, required this.child});

  final double opaklik;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gorunur = opaklik > 0.5;
    return IgnorePointer(
      ignoring: !gorunur,
      child: ExcludeSemantics(
        excluding: !gorunur,
        child: Opacity(opacity: opaklik.clamp(0.0, 1.0), child: child),
      ),
    );
  }
}

class _GeriDugmesi extends StatelessWidget {
  const _GeriDugmesi({required this.renk, required this.onTap});

  final Color renk;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Geri',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.arrow_back_rounded, size: 20, color: renk),
                const SizedBox(width: 6),
                Text(
                  'Geri',
                  style: GirisYazi.stil(14, kalinlik: 500, renk: renk),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
