import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dostca_hata.dart';
import '../../core/sayfa_yonlendirici.dart';
import '../../screens/feed_screen.dart';
import '../../services/legal_service.dart';
import '../../widgets/kampus_bildirim.dart';
import '../bilesenler/giris_bilesenleri.dart';
import '../dalga/dalga.dart';
import '../giris_servisi.dart';
import '../giris_tasarimi.dart';
import '../kampus_isareti.dart';
import '../kare_olcumu.dart';
import '../kod/kod_ekrani.dart';
import '../kod/kod_servisi.dart';
import '../sozlesme.dart';
import 'sifre_sifirla_ekrani.dart';

enum GirisModu { giris, kayit }

/// Açılış, giriş ve kayıt tek ekranda.
///
/// * Açılışta logo parça parça toplanır, adı yazılır; sonra lacivert dalgalar
///   sol alttan ekrana yayılıp yatay katmanlara döner ve beyaz sayfa yükselir.
/// * Giriş ↔ kayıt geçişinde kayıt sahnesi sol alttan bir dalga gibi gelip
///   ekranı kaplar ve sağ üst köşeye yerleşir; geri dönüşte aynı hareket
///   tersinden oynar. Form alanları aynı anda açılıp kapanır.
class GirisEkrani extends StatefulWidget {
  const GirisEkrani({
    super.key,
    this.acilis = false,
    this.mod = GirisModu.giris,
    this.eposta,
    this.servis,
    this.kodServisi,
    this.akisEkrani,
  });

  /// Uygulama soğuk açıldığında tam açılış animasyonunu oynat. Oturum açıksa
  /// logo toplandıktan sonra doğrudan akışa geçilir.
  final bool acilis;
  final GirisModu mod;

  /// Önceden doldurulacak e-posta (doğrulama uyarısıyla birlikte).
  final String? eposta;

  final GirisServisi? servis;

  /// E-posta kodları (testlerde sahtesi verilir).
  final KodServisi? kodServisi;

  /// Giriş başarılı olunca açılacak ekran (testler için değiştirilebilir).
  final WidgetBuilder? akisEkrani;

  @override
  State<GirisEkrani> createState() => _GirisEkraniState();
}

/// Açılış zaman çizelgesi (milisaniye). Dalga ve sonrası referans videodan
/// ölçüldü: videodaki 3.43 sn → [dalgaBas], 1 sn video → 1.1 sn.
abstract final class _Acilis {
  static const toplam = 3000.0;
  static const isaretBas = 150.0, isaretSon = 820.0;
  static const imlecBas = 760.0, imlecSon = 1640.0;
  static const yaziBas = 840.0, yaziSon = 1420.0;
  static const yerlesimSon = 1620.0;
  static const tasimaBas = 1670.0, tasimaSon = 2510.0;
  static const dalgaBas = 1650.0, dalgaSon = 2750.0;
  static const sayfaBas = 2020.0, sayfaSon = 2940.0;
  static const baslikBas = 2190.0, baslikSon = 2410.0;
  static const altBaslikBas = 2350.0, altBaslikSon = 2720.0;

  /// Kısa giriş (oturum kapatınca, menüden açılınca) buradan başlar.
  static const kisaBaslangic = 1750.0;

  /// Oturum açıksa açılış burada biter ve akışa geçilir.
  static const oturumAcikBitis = 1600.0;
}

class _GirisEkraniState extends State<GirisEkrani>
    with TickerProviderStateMixin {
  /// Isınma karelerinde yazıların saydamlığı: çizilir ama görünmez.
  static const _isinmaOpakligi = 1 / 255;

  late final GirisServisi _servis = widget.servis ?? GirisServisi.instance;
  late final KodServisi _kodServisi = widget.kodServisi ?? KodServisi.instance;

  late final AnimationController _acilis = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _Acilis.toplam.round()),
  );
  late final AnimationController _mod = AnimationController(
    vsync: this,
    duration: GirisHareket.modDegisimi,
    reverseDuration: GirisHareket.modDonusu,
    value: widget.mod == GirisModu.kayit ? 1 : 0,
  );

  /// Form öğeleri için yöne duyarlı mod ilerlemesi (bkz. [_YonluMod]).
  late final Animation<double> _formModu = _YonluMod(_mod);
  late final AnimationController _klavye = AnimationController(
    vsync: this,
    duration: GirisHareket.klavye,
  );

  /// Kod ekranına geçiş: form, başlıklar ve logo yazısı söner; dalgalar ve
  /// işaret kalır, kod ekranı katlanmayı tam bu kareden başlatır.
  late final AnimationController _kodCikisi = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    reverseDuration: const Duration(milliseconds: 280),
  );

  // Hata yazıları gösterildiyse mod değişince form yeni bir anahtarla baştan
  // kurulur ve önceki modun hataları kalmaz (metinler denetleyicilerde
  // korunur). Hata yoksa form yerinde kalır: baştan kurmak geçişin ilk
  // karesini ~30 ms uzatır.
  var _formAnahtari = GlobalKey<FormState>();
  final _kaydirma = ScrollController();
  final _adSoyad = TextEditingController();
  final _eposta = TextEditingController();
  final _sifre = TextEditingController();
  final _sifre2 = TextEditingController();
  final _adSoyadOdak = FocusNode();
  final _epostaOdak = FocusNode();
  final _sifreOdak = FocusNode();
  final _sifre2Odak = FocusNode();

  late GirisModu _hedef = widget.mod;
  bool _tamAcilis = false;
  bool _oturumAcik = false;
  bool _hareketsiz = false;
  bool _gecildi = false;
  bool _otoDenetim = false;
  bool _dogrulamaUyarisi = false;
  bool _sozlesme = false;
  bool _sozlesmeHatasi = false;
  bool _klavyeAcik = false;
  _Islem? _islem;

  bool get _kayitMi => _hedef == GirisModu.kayit;
  bool get _mesgul => _islem != null;
  double get _t => _acilis.value * _Acilis.toplam;

  @override
  void initState() {
    super.initState();
    SayfaYonlendirici.girisAcildi(this);
    if (widget.eposta case final e? when e.isNotEmpty) {
      _eposta.text = e;
      _dogrulamaUyarisi = true;
    }

    _tamAcilis = widget.acilis;
    // Dalga tabloları logo toplanırken kurulur; ilk dalga karesi beklemez.
    DalgaPozlari.hazirla();
    KareOlcumu.baslat();
    if (widget.acilis) {
      final k = _servis.mevcutKullanici;
      if (k != null) {
        if (GirisServisi.oturumGecerli(k)) {
          _oturumAcik = true;
          unawaited(_servis.pushKimliginiYaz(k.uid));
        } else {
          // Doğrulanmamış e-posta hesabı: oturumu kapat, uyarıyı göster.
          _dogrulamaUyarisi = true;
          _eposta.text = k.email ?? _eposta.text;
          unawaited(_servis.auth.signOut());
        }
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_acilis.isAnimating || _acilis.value > 0 || _gecildi) return;
    _hareketsiz = MediaQuery.disableAnimationsOf(context);
    _baslat();
  }

  void _baslat() {
    if (_oturumAcik) {
      if (_hareketsiz) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _akisaGec());
        _acilis.value = _Acilis.oturumAcikBitis / _Acilis.toplam;
        return;
      }
      _acilisiSur(
        _Acilis.oturumAcikBitis / _Acilis.toplam,
      ).whenCompleteOrCancel(_akisaGec);
      return;
    }
    if (_hareketsiz) {
      _acilis.value = 1;
      return;
    }
    if (!_tamAcilis) _acilis.value = _Acilis.kisaBaslangic / _Acilis.toplam;
    _acilisiSur(1);
  }

  /// Açılışı bugünkü konumundan [hedef]e kare adımlı sürer (bkz.
  /// [AdimliIlerleme]): ana iş parçacığı takılsa da hareket sıçramaz.
  TickerFuture _acilisiSur(double hedef) {
    final bas = _acilis.value;
    final sure = (hedef - bas).abs() * _Acilis.toplam;
    return _acilis.animateWith(
      AdimliIlerleme(
        bas: bas,
        son: hedef,
        sure: Duration(microseconds: (sure * 1000).round()),
      ),
    );
  }

  @override
  void dispose() {
    SayfaYonlendirici.girisKapandi(this);
    _acilis.dispose();
    _mod.dispose();
    _klavye.dispose();
    _kodCikisi.dispose();
    _kaydirma.dispose();
    for (final c in [_adSoyad, _eposta, _sifre, _sifre2]) {
      c.dispose();
    }
    for (final f in [_adSoyadOdak, _epostaOdak, _sifreOdak, _sifre2Odak]) {
      f.dispose();
    }
    super.dispose();
  }

  // ── Akış ───────────────────────────────────────────────────────────────────

  void _akisaGec() {
    if (!mounted || _gecildi) return;
    _gecildi = true;
    final hedef = widget.akisEkrani ?? (_) => const FeedScreen();
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (c, _, _) => hedef(c),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
      (_) => false,
    );
    // Bildirim ya da bağlantıyla istenen sayfa akışın üstünde açılsın.
    SayfaYonlendirici.girisKapandi(this);
  }

  /// Açılışta ekrana dokunulursa animasyon hızla sonuna atlar.
  void _acilisiHizlandir() {
    if (_oturumAcik) {
      _acilis.stop();
      _akisaGec();
      return;
    }
    _acilis.animateTo(
      1,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
    );
  }

  void _modDegistir(GirisModu yeni) {
    // Geçiş sürerken yön değiştirilmez: ileri ve geri zamanlamaları farklı.
    if (_hedef == yeni || _mod.isAnimating) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (_otoDenetim) _formAnahtari = GlobalKey<FormState>();
      _hedef = yeni;
      _otoDenetim = false;
      _sozlesmeHatasi = false;
    });
    if (_hareketsiz) {
      _mod.value = yeni == GirisModu.kayit ? 1 : 0;
    } else if (yeni == GirisModu.kayit) {
      _mod.animateWith(
        AdimliIlerleme(bas: _mod.value, son: 1, sure: GirisHareket.modDegisimi),
      );
    } else {
      // Geri yön: durum "reverse" olur, değerler geri zamanlamayı kullanır.
      _mod.animateBackWith(
        AdimliIlerleme(bas: _mod.value, son: 0, sure: GirisHareket.modDonusu),
      );
    }
    if (_kaydirma.hasClients) {
      _kaydirma.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  // ── İşlemler ───────────────────────────────────────────────────────────────

  Future<void> _gonder() => _kayitMi ? _kayitOl() : _girisYap();

  bool _formGecerli() {
    final gecerli = _formAnahtari.currentState?.validate() ?? false;
    if (!gecerli) setState(() => _otoDenetim = true);
    return gecerli;
  }

  Future<void> _girisYap() async {
    FocusScope.of(context).unfocus();
    if (!_formGecerli()) return;
    await _calistir(_Islem.eposta, () async {
      final sonuc = await _servis.epostaIleGir(_eposta.text, _sifre.text);
      if (!mounted) return;
      switch (sonuc) {
        case GirisSonucu.basarili:
          TextInput.finishAutofillContext();
          _akisaGec();
        case GirisSonucu.dogrulamaBekliyor:
          final kod = await _kodlaDevam(
            KodAmaci.dogrulama,
            _eposta.text.trim(),
            sifre: _sifre.text,
          );
          if (!mounted || kod == _KodSonucu.acildi) return;
          setState(() => _dogrulamaUyarisi = true);
          if (kod == _KodSonucu.ulasilamadi) {
            KampusToast.uyari(
              'E-postanı doğrulaman gerekiyor',
              mesaj:
                  'Gelen kutundaki bağlantıya dokun, sonra tekrar giriş yap.',
              ikon: Icons.mark_email_unread_rounded,
            );
          }
        case GirisSonucu.vazgecildi:
          break;
      }
    });
  }

  Future<void> _kayitOl() async {
    FocusScope.of(context).unfocus();
    final formTamam = _formGecerli();
    if (!_sozlesme) setState(() => _sozlesmeHatasi = true);
    if (!formTamam) return;
    if (!_sozlesme) {
      KampusToast.uyari(
        'Sözleşmeyi onaylaman gerekiyor',
        mesaj: 'Kullanıcı Sözleşmesi kutusunu işaretleyip devam et.',
        ikon: Icons.gavel_rounded,
      );
      return;
    }
    await _calistir(_Islem.eposta, () async {
      final e = _eposta.text.trim();
      final s = _sifre.text;
      await _servis.kayitOl(
        adSoyad: _adSoyad.text,
        eposta: e,
        sifre: s,
        baglantiGonder: false,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext();
      // Kod ekranı açıldıysa alttaki ekran oradan giriş moduna alınır.
      final kod = await _kodlaDevam(KodAmaci.dogrulama, e, sifre: s);
      if (!mounted || kod == _KodSonucu.acildi) return;
      if (kod == _KodSonucu.ulasilamadi) {
        // Kod akışına ulaşılamazsa eski yöntem: doğrulama bağlantısı.
        try {
          await _servis.dogrulamaGonder(e, s);
        } catch (_) {
          // Girişteki uyarıdan yeniden istenebilir.
        }
        if (!mounted) return;
        KampusToast.basari(
          'Hesabın hazır',
          mesaj:
              '$e adresine doğrulama bağlantısı gönderdik. '
              'Bağlantıya dokunduktan sonra giriş yapabilirsin.',
          ikon: Icons.mark_email_read_rounded,
        );
      }
      setState(() {
        _dogrulamaUyarisi = true;
        _sifre2.clear();
      });
      _modDegistir(GirisModu.giris);
    });
  }

  Future<void> _dogrulamaGonder() async {
    final e = _eposta.text.trim();
    if (!GirisServisi.epostaGecerli(e) || _sifre.text.isEmpty) {
      KampusToast.bilgi(
        'Önce e-posta ve şifreni yaz',
        mesaj: 'Doğrulama için ikisi de gerekli.',
        ikon: Icons.edit_rounded,
      );
      return;
    }
    await _calistir(_Islem.dogrulama, () async {
      final kod = await _kodlaDevam(KodAmaci.dogrulama, e, sifre: _sifre.text);
      if (kod != _KodSonucu.ulasilamadi) return;
      await _servis.dogrulamaGonder(e, _sifre.text);
      KampusToast.basari(
        'Bağlantı yeniden gönderildi',
        mesaj: 'Birkaç dakika içinde gelmezse spam klasörüne bak.',
        ikon: Icons.send_rounded,
      );
    });
  }

  Future<bool> _sozlesmeOnayi() async {
    if (!mounted) return false;
    final onay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ContractDialog(),
    );
    return onay == true;
  }

  Future<void> _sosyal(_Islem islem) async {
    FocusScope.of(context).unfocus();
    await _calistir(islem, () async {
      final sonuc = islem == _Islem.google
          ? await _servis.googleIleGir(sozlesmeOnayi: _sozlesmeOnayi)
          : await _servis.appleIleGir(sozlesmeOnayi: _sozlesmeOnayi);
      if (sonuc == GirisSonucu.basarili) _akisaGec();
    });
  }

  Future<void> _calistir(_Islem islem, Future<void> Function() yap) async {
    if (_mesgul) return;
    setState(() => _islem = islem);
    try {
      await yap();
    } on GirisHatasi catch (e) {
      if (mounted) {
        KampusToast.hata(switch (islem) {
          _Islem.eposta when _kayitMi => 'Hesap oluşturulamadı',
          _Islem.dogrulama => 'Bağlantı gönderilemedi',
          _Islem.kod => 'Kod gönderilemedi',
          _ => 'Giriş yapılamadı',
        }, mesaj: e.mesaj);
      }
    } catch (e) {
      debugPrint('Giriş işlemi ($islem): $e');
      if (mounted) {
        KampusToast.hata('Bir şeyler ters gitti', mesaj: DostcaHata.metin(e));
      }
    } finally {
      if (mounted && !_gecildi) setState(() => _islem = null);
    }
  }

  Future<void> _sifremiUnuttum() async {
    FocusScope.of(context).unfocus();
    final e = _eposta.text.trim();
    if (!GirisServisi.epostaGecerli(e)) {
      KampusToast.bilgi(
        'Önce e-posta adresini yaz',
        mesaj: 'Şifre yenileme kodunu bu adrese göndereceğiz.',
        ikon: Icons.mail_rounded,
      );
      _epostaOdak.requestFocus();
      return;
    }
    await _calistir(_Islem.kod, () async {
      final kod = await _kodlaDevam(KodAmaci.sifre, e);
      if (kod == _KodSonucu.ulasilamadi && mounted) _baglantiEkrani();
    });
  }

  /// Kod akışına ulaşılamazsa eski yöntem: şifre yenileme bağlantısı.
  void _baglantiEkrani() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) =>
            SifreSifirlaEkrani(eposta: _eposta.text.trim(), servis: _servis),
        transitionsBuilder: (_, a, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  // ── Kod ekranı ─────────────────────────────────────────────────────────────

  /// Kodu gönderip kod ekranını açar. Kod akışı henüz yayında değilse ya da
  /// sunucuya ulaşılamazsa [_KodSonucu.ulasilamadi] döner; çağıran eski
  /// bağlantı yöntemine düşer.
  Future<_KodSonucu> _kodlaDevam(
    KodAmaci amac,
    String eposta, {
    String? sifre,
  }) async {
    int bekle;
    try {
      bekle = await _kodServisi.gonder(eposta, amac);
    } on KodHatasi catch (e) {
      if (e.tur == KodHatasiTuru.ulasilamiyor) return _KodSonucu.ulasilamadi;
      if (e.tur == KodHatasiTuru.bekle && (e.bekle ?? 0) <= 60) {
        // Az önce gönderilen kod hâlâ geçerli: ekran onunla açılır.
        bekle = e.bekle ?? 30;
      } else {
        if (mounted) {
          KampusToast.hata(
            e.tur == KodHatasiTuru.hesapYok
                ? 'Hesap bulunamadı'
                : 'Kod gönderilemedi',
            mesaj: e.mesaj,
          );
        }
        return _KodSonucu.hata;
      }
    }
    if (!mounted) return _KodSonucu.hata;
    await _kodEkraninaGec(amac, eposta, bekle, sifre);
    return _KodSonucu.acildi;
  }

  Future<void> _kodEkraninaGec(
    KodAmaci amac,
    String eposta,
    int bekle,
    String? sifre,
  ) async {
    FocusScope.of(context).unfocus();
    // Klavye kapanıp başlık tam boyuna dönsün: katlanma tam başlıktan başlar.
    for (var i = 0; i < 40; i++) {
      if (!mounted) return;
      if (_klavye.value == 0 && MediaQuery.viewInsetsOf(context).bottom == 0) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    if (!mounted) return;
    final sahne = _kayitMi ? KodSahnesi.kayit : KodSahnesi.giris;
    if (_hareketsiz) {
      _kodCikisi.value = 1;
    } else {
      await _kodCikisi.animateTo(1, curve: Curves.easeIn);
    }
    if (!mounted) return;
    final rotam = ModalRoute.of(context);
    final donus = Navigator.of(context).push(
      KodEkrani.rota(
        KodEkrani(
          eposta: eposta,
          amac: amac,
          servis: _kodServisi,
          sahne: sahne,
          bekle: bekle,
          bitince: (yeni) => _koddanSonra(amac, eposta, sifre, yeni, rotam),
        ),
      ),
    );
    // Alttaki ekran görünmezken hazırlanır: geri dönülürse giriş formu,
    // e-posta ve doğrulama uyarısıyla karşılar.
    if (amac == KodAmaci.dogrulama) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _gecildi) return;
        setState(() {
          if (_kayitMi && _otoDenetim) _formAnahtari = GlobalKey<FormState>();
          _hedef = GirisModu.giris;
          _otoDenetim = false;
          _sozlesmeHatasi = false;
          _dogrulamaUyarisi = true;
          _sifre2.clear();
        });
        _mod.value = 0;
      });
    }
    unawaited(donus.then((_) => _koddanDonuldu()));
  }

  void _koddanDonuldu() {
    if (!mounted || _gecildi) return;
    if (_hareketsiz) {
      _kodCikisi.value = 0;
    } else {
      _kodCikisi.animateBack(0, curve: Curves.easeOut);
    }
  }

  /// Kod doğrulandı (ya da yeni şifre kaydedildi): oturum açılıp akışa
  /// geçilir. Olmazsa giriş ekranına dönülür; e-posta ve şifre hazırdır.
  Future<void> _koddanSonra(
    KodAmaci amac,
    String eposta,
    String? sifre,
    String? yeniSifre,
    ModalRoute<Object?>? rotam,
  ) async {
    final s = yeniSifre ?? sifre;
    GirisSonucu? sonuc;
    String? hata;
    if (s != null && s.isNotEmpty) {
      try {
        sonuc = await _servis.epostaIleGir(eposta, s);
      } on GirisHatasi catch (e) {
        hata = e.mesaj;
      } catch (e) {
        debugPrint('Koddan sonra giriş: $e');
        hata = DostcaHata.metin(e);
      }
    }
    if (!mounted) return;
    if (sonuc == GirisSonucu.basarili) {
      TextInput.finishAutofillContext();
      if (yeniSifre != null) {
        KampusToast.basari('Şifren yenilendi', ikon: Icons.lock_reset_rounded);
      }
      _akisaGec();
      return;
    }
    _eposta.text = eposta;
    if (yeniSifre != null) _sifre.text = yeniSifre;
    setState(() {
      _dogrulamaUyarisi = sonuc == GirisSonucu.dogrulamaBekliyor;
    });
    if (rotam != null) Navigator.of(context).popUntil((r) => r == rotam);
    if (hata != null) {
      KampusToast.hata('Giriş yapılamadı', mesaj: hata);
    } else {
      KampusToast.basari(
        yeniSifre != null ? 'Şifren yenilendi' : 'E-postan doğrulandı',
        mesaj: 'Şimdi giriş yapabilirsin.',
        ikon: Icons.verified_rounded,
      );
    }
  }

  // ── Denetimler ─────────────────────────────────────────────────────────────

  String? _adSoyadDenetimi(String? v) {
    if (!_kayitMi) return null;
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'Adını ve soyadını yaz.';
    final (ad, soyad) = GirisServisi.adSoyadAyir(s);
    if (soyad.isEmpty) return 'Soyadını da ekler misin?';
    if ((ad + soyad).replaceAll(' ', '').length > 23) {
      return 'Ad ve soyad en fazla 23 harf olabilir.';
    }
    return null;
  }

  String? _epostaDenetimi(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return 'E-posta adresini yaz.';
    if (!GirisServisi.epostaGecerli(s)) {
      return 'Bu e-posta adresi geçerli görünmüyor.';
    }
    return null;
  }

  String? _sifreDenetimi(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return _kayitMi ? 'Bir şifre belirle.' : 'Şifreni yaz.';
    if (_kayitMi && s.length < 6) return 'En az 6 karakter olmalı.';
    return null;
  }

  String? _sifre2Denetimi(String? v) {
    if (!_kayitMi) return null;
    if ((v ?? '').isEmpty) return 'Şifreni bir kez daha yaz.';
    if (v != _sifre.text) return 'Şifreler aynı değil.';
    return null;
  }

  // ── Arayüz ─────────────────────────────────────────────────────────────────

  void _klavyeyiIzle(bool acik) {
    if (acik == _klavyeAcik) return;
    _klavyeAcik = acik;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_hareketsiz) {
        _klavye.value = acik ? 1 : 0;
      } else if (acik) {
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
    final form = _form(p);
    final geriDonebilir = Navigator.of(context).canPop();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: p.sayfa,
        systemNavigationBarIconBrightness: p == GirisPaleti.koyu
            ? Brightness.light
            : Brightness.dark,
      ),
      child: PopScope(
        canPop: !_kayitMi,
        onPopInvokedWithResult: (bastirildi, _) {
          if (!bastirildi && _kayitMi) _modDegistir(GirisModu.giris);
        },
        child: Scaffold(
          backgroundColor: p.sayfa,
          resizeToAvoidBottomInset: true,
          body: LayoutBuilder(
            builder: (context, kisit) => AnimatedBuilder(
              animation: Listenable.merge([_acilis, _mod, _klavye, _kodCikisi]),
              child: form,
              builder: (context, form) =>
                  _sahne(context, kisit, mq, p, form!, geriDonebilir),
            ),
          ),
        ),
      ),
    );
  }

  double _a(double bas, double son, [Curve egri = Curves.linear]) =>
      GirisHareket.aralik(_t, bas, son, egri);

  Widget _sahne(
    BuildContext context,
    BoxConstraints kisit,
    MediaQueryData mq,
    GirisPaleti p,
    Widget form,
    bool geriDonebilir,
  ) {
    final w = kisit.maxWidth;
    final ekranH = mq.size.height;
    final ust = mq.padding.top;
    final m = _mod.value;
    final k = GirisHareket.gecis.transform(_klavye.value);

    // Başlık yüksekliği: ekranın ~%42'si; klavye açılınca daralır.
    final tamBaslik = (ekranH * 0.42).clamp(250.0, 400.0);
    final hb = ui.lerpDouble(tamBaslik, ust + 64, k)!;
    final sy = hb / kRefYukseklik;

    // Isınma: açılışın ilk iki karesinde (ekran düz mavi) sonradan belirecek
    // yazılar ve form yerinde, neredeyse saydam çizilir. GPU yazı atlasını ve
    // çizim programlarını şimdi hazırlar; yazılar ekrana geldiğinde kare
    // takılmaz. Daha uzun sürmesi gereksiz: saydam tam ekran katman pahalı.
    final isinma = _tamAcilis && !_hareketsiz && _t <= 0;
    final sayfaIsinma = isinma && !_oturumAcik;

    // ── Dalgalar ─────────────────────────────────────────────────────────
    final dalgaG = _a(
      _Acilis.dalgaBas,
      _Acilis.dalgaSon,
      GirisHareket.dalgaAcilisi,
    );
    final (girisPozu, girisKirpma) = dalgaG >= 1
        ? (DalgaPozlari.giris, null)
        // Açılışta sayfa henüz yok: şeritler ekranın dibinden girer.
        : DalgaPozlari.acilis(dalgaG, alt: ekranH / sy);
    final md = _ModDegerleri.hesapla(
      m,
      geri: _mod.status == AnimationStatus.reverse,
    );
    final dalgaK = md.dalga;
    final (kayitPozu, kayitKirpma) = DalgaPozlari.kayitGecisi(dalgaK);
    final kayitTamamOrtuyor = dalgaK > 0 && kayitKirpma == null;

    // ── Beyaz sayfa ─────────────────────────────────────────────────────
    final kenarKayit = md.kenar;
    final salinim = md.salinim;
    final sayfaY = _a(
      _Acilis.sayfaBas,
      _Acilis.sayfaSon,
      GirisHareket.sayfaYukselisi,
    );
    // Başlangıçta sayfanın ortası (ve kenar şeritleri) ekranın hemen altında.
    final sayfaKayma = sayfaIsinma
        ? 0.0
        : (1 - sayfaY) * (ekranH - hb * 0.945 + 10);
    // Yükselirken orta önde gelir, kenarlar sarkar; kenarda iki renkli şerit
    // taşır. Sayfa oturdukça ikisi de kaybolur.
    final sarkma = SayfaKenari.acilisSarkmasi(sayfaKayma / sy);
    final seritKalinligi = sayfaY >= 1 || sayfaIsinma
        ? 0.0
        : GirisHareket.anahtar(const [
            (0, 10),
            (0.45, 36),
            (0.83, 13),
            (0.97, 4),
            (1, 0),
          ], sayfaY);
    final formUst = SayfaKenari.enAlt(md.formKenari, 0) * sy + 18;
    // Sayfa kenarının en alçak noktası: dalgalar bunun altını boyamaz (orası
    // beyaz sayfanın altında kalır; gereksiz boyama GPU'yu yorar). Isınmada
    // sayfa saydam olduğundan dalgalar tam boyanır.
    final dalgaAlti = sayfaIsinma
        ? double.infinity
        : sayfaKayma +
              (SayfaKenari.enAlt(kenarKayit, salinim) + sarkma) * sy +
              2;

    // ── Başlıklar ───────────────────────────────────────────────────────
    final baslikG = _a(_Acilis.baslikBas, _Acilis.baslikSon, Curves.easeOut);
    final altBaslikG = _a(
      _Acilis.altBaslikBas,
      _Acilis.altBaslikSon,
      Curves.easeOut,
    );
    final girisCikis = md.girisCikis;
    // Kod ekranına geçerken başlık, form ve logo yazısı söner.
    final kodSonumu = 1 - _kodCikisi.value;
    final baslikGorunur = (1 - k) * kodSonumu;

    // Yığındaki her katmanın sabit bir kimliği var: bazı katmanlar duruma göre
    // eklenip çıkarılır; kimliksiz olsalar Flutter katmanları sıraya göre
    // eşler ve beyaz sayfa (formla birlikte) her seferinde baştan kurulur.
    // Bu tek karede ~40 ms tutar ve geçişte "tık" diye okunur.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 1) Giriş sahnesi (açılışta mavinin üstüne süpürülür).
        if (!kayitTamamOrtuyor)
          Positioned.fill(
            key: const ValueKey('giris-dalga'),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: DalgaBoyacisi(
                  sahne: DalgaSahnesi.giris,
                  poz: girisPozu,
                  kirpma: girisKirpma,
                  baslikYuksekligi: hb,
                  gorunurAlt: dalgaAlti,
                  altRenk: girisKirpma != null ? GirisRenkleri.acilis : null,
                ),
              ),
            ),
          ),

        // 2) Giriş başlığı ve logo (kayıt dalgası bunların üstünden geçer).
        if (!kayitTamamOrtuyor) ...[
          Positioned(
            key: const ValueKey('giris-baslik'),
            left: 28,
            right: 28,
            top: 0,
            height: hb * 262 / kRefYukseklik,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: IgnorePointer(
                child: _GirisBasligi(
                  baslik: sayfaIsinma ? 1 : baslikG * md.girisBaslik,
                  altBaslik: sayfaIsinma ? 1 : altBaslikG * md.girisAltBaslik,
                  opaklik: sayfaIsinma
                      ? _isinmaOpakligi
                      : (1 - girisCikis) * baslikGorunur,
                  cikis: girisCikis,
                ),
              ),
            ),
          ),
          _logo(w, ekranH, ust),
        ],

        // 3) Kayıt sahnesi.
        if (dalgaK > 0)
          Positioned.fill(
            key: const ValueKey('kayit-dalga'),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: DalgaBoyacisi(
                  sahne: DalgaSahnesi.kayit,
                  poz: kayitPozu,
                  kirpma: kayitKirpma,
                  baslikYuksekligi: hb,
                  gorunurAlt: dalgaAlti,
                ),
              ),
            ),
          ),

        // 4) Kayıt başlığı ve geri bağlantısı.
        if (md.kayitSatirlari.any((g) => g > 0) ||
            md.geriDugmesi > 0 ||
            sayfaIsinma) ...[
          Positioned(
            key: const ValueKey('kayit-baslik'),
            left: 28,
            right: 28,
            top: 0,
            height: hb * SayfaKenari.kayitY / kRefYukseklik - 26,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: IgnorePointer(
                child: Opacity(
                  opacity: sayfaIsinma ? _isinmaOpakligi : 1,
                  child: _KayitBasligi(
                    satirlar: sayfaIsinma ? const [1, 1, 1] : md.kayitSatirlari,
                    gorunur: sayfaIsinma ? 1 : baslikG * baslikGorunur,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('geri'),
            left: 12,
            top: ust + 8,
            child: Opacity(
              opacity: md.geriDugmesi * baslikG.clamp(0.0, 1.0) * kodSonumu,
              child: _UstButon(
                ikon: Icons.arrow_back_rounded,
                etiket: 'Geri',
                onTap: () => _modDegistir(GirisModu.giris),
              ),
            ),
          ),
        ],

        // 5) Beyaz sayfa ve form (açılışta kenar şeritleriyle yükselir).
        if (seritKalinligi > 0)
          Positioned.fill(
            key: const ValueKey('seritler'),
            child: Transform.translate(
              offset: Offset(0, sayfaKayma),
              child: IgnorePointer(
                child: CustomPaint(
                  painter: SayfaSeritleri(
                    baslikYuksekligi: hb,
                    kalinlik: seritKalinligi,
                    sarkma: sarkma,
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          key: const ValueKey('sayfa'),
          child: Opacity(
            opacity: sayfaIsinma ? _isinmaOpakligi : 1,
            child: Transform.translate(
              offset: Offset(0, sayfaKayma),
              child: ClipPath(
                clipper: SayfaKirpici(
                  baslikYuksekligi: hb,
                  kayit: kenarKayit,
                  salinim: salinim,
                  sarkma: sarkma,
                ),
                // Sayfa kayarken ve kenarı dalgalanırken form yeniden
                // çizilmez; kendi katmanı yalnızca taşınır.
                child: RepaintBoundary(
                  child: ColoredBox(
                    color: p.sayfa,
                    child: SingleChildScrollView(
                      controller: _kaydirma,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        28,
                        formUst,
                        28,
                        20 + mq.padding.bottom,
                      ),
                      child: kodSonumu < 1
                          ? Opacity(opacity: kodSonumu, child: form)
                          : form,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        // 6) Kapat (menüden ya da akıştan açıldıysa).
        if (geriDonebilir && !_tamAcilis)
          Positioned(
            key: const ValueKey('kapat'),
            right: 8,
            top: ust + 8,
            child: Opacity(
              opacity: baslikG.clamp(0.0, 1.0) * kodSonumu,
              child: _UstButon(
                ikon: Icons.close_rounded,
                etiket: 'Kapat',
                yalnizIkon: true,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),

        // 7) Açılış sürerken dokunuş animasyonu hızlandırır.
        if (_acilis.value < 0.78 && !_hareketsiz)
          Positioned.fill(
            key: const ValueKey('hizlandir'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _acilisiHizlandir,
            ),
          ),
      ],
    );
  }

  /// Açılışta ekranın ortasında toplanan, sonra sol üste küçülerek yerleşen
  /// logo. Kısa girişte doğrudan yerinde belirir.
  Widget _logo(double w, double ekranH, double ust) {
    const isaretH = 40.0;
    const olcekSon = 0.55;
    final birlesme = _a(_Acilis.isaretBas, _Acilis.isaretSon);
    final yazi = _a(_Acilis.yaziBas, _Acilis.yaziSon);
    // İmleç yumuşakça belirir, yazının ucunda kayar, bitince söner (yanıp
    // sönme yok: açık/kapalı geçişi gözde takılma gibi okunur).
    final imlec =
        _a(_Acilis.imlecBas, _Acilis.imlecBas + 90, Curves.easeOut) *
        (1 - _a(_Acilis.yaziSon + 40, _Acilis.imlecSon, Curves.easeIn));

    final tasima = _tamAcilis
        ? _a(_Acilis.tasimaBas, _Acilis.tasimaSon, GirisHareket.gecis)
        : 1.0;
    final olcek = ui.lerpDouble(1, olcekSon, tasima)!;
    // Videodaki gibi: yazı uzadıkça grup harf harf değil, tek bir yumuşak
    // hareketle sola kayıp ortalanır (imleçle başlar, yazıdan biraz sonra
    // oturur).
    final yerlesim = _tamAcilis
        ? _a(_Acilis.imlecBas, _Acilis.yerlesimSon, GirisHareket.kubikCikis)
        : 1.0;
    final gw = ui.lerpDouble(
      KampusLogosu.genislik(isaretYuksekligi: isaretH, yazili: false),
      KampusLogosu.genislik(isaretYuksekligi: isaretH),
      yerlesim,
    )!;
    final ortaSol = (w - gw) / 2;
    final ortaUst = ekranH * 0.47 - isaretH / 2;
    final sonUst = ust + 30 - isaretH * olcekSon / 2;
    final sol = ui.lerpDouble(ortaSol, 28, tasima)!;
    final ustY = ui.lerpDouble(ortaUst, sonUst, tasima)!;
    final opaklik = _tamAcilis
        ? 1.0
        : _a(_Acilis.baslikBas - 200, _Acilis.baslikSon - 200).clamp(0.0, 1.0);

    return Positioned(
      key: const ValueKey('logo'),
      left: sol,
      top: ustY,
      child: IgnorePointer(
        child: Opacity(
          opacity: opaklik,
          child: Transform.scale(
            scale: olcek,
            alignment: Alignment.topLeft,
            // Küçülürken logo tek parça bir görüntü gibi ölçeklenir: yazı her
            // karede yeni bir boyutta yeniden çizilmez (GPU yazı atlası
            // şişmez). Yerine oturunca yeniden keskin çizilir.
            filterQuality: tasima > 0 && tasima < 1 ? FilterQuality.low : null,
            child: KampusLogosu(
              isaretYuksekligi: isaretH,
              birlesme: _tamAcilis ? birlesme : 1,
              yazi: _tamAcilis ? yazi : 1,
              imlec: _tamAcilis ? imlec : 0,
              onIsitma: _tamAcilis,
              yaziOpakligi: 1 - _kodCikisi.value,
            ),
          ),
        ),
      ),
    );
  }

  // ── Form ───────────────────────────────────────────────────────────────────

  Widget _form(GirisPaleti p) {
    // Apple ile giriş yalnızca Apple cihazlarda (Android'de ayrıca web
    // yapılandırması gerekir).
    final ios =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

    return AutofillGroup(
      child: Form(
        key: _formAnahtari,
        autovalidateMode: _otoDenetim
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Doğrulama uyarısı (yalnızca girişte).
            _Acilir(
              mod: _formModu,
              bas: 0,
              son: 0.3,
              kayittaGorunur: false,
              gizli: !_dogrulamaUyarisi,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KampusIpucu(
                  baslik: 'E-postanı doğrula',
                  mesaj:
                      'Hesabını açmak için e-posta adresini doğrulaman '
                      'gerekiyor. Göremiyorsan spam klasörüne bak.',
                  ton: KampusTon.uyari,
                  ikon: Icons.mark_email_unread_rounded,
                  yogun: true,
                  kapatilabilir: true,
                  yukleniyor: _islem == _Islem.dogrulama,
                  onKapat: () => setState(() => _dogrulamaUyarisi = false),
                  aksiyonlar: [
                    KampusIpucuAksiyonu(
                      etiket: 'Tekrar gönder',
                      ikon: Icons.refresh_rounded,
                      onTap: _dogrulamaGonder,
                    ),
                  ],
                ),
              ),
            ),
            _Acilir(
              mod: _formModu,
              bas: 0.35,
              son: 0.75,
              kayittaGorunur: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GirisAlani(
                  anahtar: const ValueKey('alan-adsoyad'),
                  denetleyici: _adSoyad,
                  odak: _adSoyadOdak,
                  etiket: 'Ad Soyad',
                  ikon: Icons.person_rounded,
                  buyukHarf: TextCapitalization.words,
                  otomatikDoldurma: const [AutofillHints.name],
                  gonderilince: (_) => _epostaOdak.requestFocus(),
                  denetim: _adSoyadDenetimi,
                ),
              ),
            ),
            GirisAlani(
              anahtar: const ValueKey('alan-eposta'),
              denetleyici: _eposta,
              odak: _epostaOdak,
              etiket: 'E-posta',
              ikon: Icons.mail_rounded,
              klavye: TextInputType.emailAddress,
              otomatikDoldurma: const [AutofillHints.email],
              gonderilince: (_) => _sifreOdak.requestFocus(),
              denetim: _epostaDenetimi,
            ),
            const SizedBox(height: 6),
            GirisAlani(
              anahtar: const ValueKey('alan-sifre'),
              denetleyici: _sifre,
              odak: _sifreOdak,
              etiket: 'Şifre',
              ikon: Icons.lock_rounded,
              sifre: true,
              otomatikDoldurma: [
                _kayitMi ? AutofillHints.newPassword : AutofillHints.password,
              ],
              eylem: _kayitMi ? TextInputAction.next : TextInputAction.done,
              gonderilince: (_) =>
                  _kayitMi ? _sifre2Odak.requestFocus() : _gonder(),
              denetim: _sifreDenetimi,
            ),
            _Acilir(
              mod: _formModu,
              bas: 0.4,
              son: 0.8,
              kayittaGorunur: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: GirisAlani(
                  anahtar: const ValueKey('alan-sifre2'),
                  denetleyici: _sifre2,
                  odak: _sifre2Odak,
                  etiket: 'Şifre tekrar',
                  ikon: Icons.verified_user_rounded,
                  sifre: true,
                  otomatikDoldurma: const [AutofillHints.newPassword],
                  eylem: TextInputAction.done,
                  gonderilince: (_) => _gonder(),
                  denetim: _sifre2Denetimi,
                ),
              ),
            ),
            _Acilir(
              mod: _formModu,
              bas: 0.05,
              son: 0.4,
              kayittaGorunur: false,
              child: Align(
                alignment: Alignment.centerRight,
                child: GirisBaglantisi(
                  metin: _islem == _Islem.kod
                      ? 'Kod gönderiliyor…'
                      : 'Şifremi unuttum?',
                  onTap: () {
                    if (!_mesgul) _sifremiUnuttum();
                  },
                ),
              ),
            ),
            _Acilir(
              mod: _formModu,
              bas: 0.45,
              son: 0.85,
              kayittaGorunur: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SozlesmeOnayi(
                  onayli: _sozlesme,
                  hatali: _sozlesmeHatasi && !_sozlesme,
                  degisti: (v) => setState(() {
                    _sozlesme = v;
                    if (v) _sozlesmeHatasi = false;
                  }),
                  sozlesmeyiAc: () async {
                    final onay = await _sozlesmeOnayi();
                    if (onay && mounted) {
                      setState(() {
                        _sozlesme = true;
                        _sozlesmeHatasi = false;
                      });
                    }
                  },
                  aydinlatmayiAc: openAydinlatmaMetni,
                ),
              ),
            ),
            const SizedBox(height: 18),
            AnimatedBuilder(
              animation: _formModu,
              builder: (context, _) {
                final x = GirisHareket.aralik(_formModu.value, 0.4, 0.6);
                return GirisButonu(
                  anlam: _kayitMi ? 'Hesap oluştur' : 'Giriş yap',
                  yukleniyor: _islem == _Islem.eposta,
                  onPressed: _mesgul ? null : _gonder,
                  etiket: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(opacity: 1 - x, child: const Text('Giriş yap')),
                      Opacity(opacity: x, child: const Text('Hesap oluştur')),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 26),
            const GirisAyiraci(),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SosyalGirisButonu(
                    etiket: ios ? 'Google' : 'Google ile devam et',
                    simge: const GoogleSimgesi(),
                    yukleniyor: _islem == _Islem.google,
                    onPressed: _mesgul ? null : () => _sosyal(_Islem.google),
                  ),
                ),
                if (ios) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: SosyalGirisButonu(
                      etiket: 'Apple',
                      simge: Icon(Icons.apple, size: 23, color: p.metin),
                      yukleniyor: _islem == _Islem.apple,
                      onPressed: _mesgul ? null : () => _sosyal(_Islem.apple),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            AnimatedBuilder(
              animation: _formModu,
              builder: (context, _) {
                final x = GirisHareket.aralik(_formModu.value, 0.4, 0.6);
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    _Soluk(
                      opaklik: 1 - x,
                      child: GirisBaglantisi(
                        on: 'Hesabın yok mu?',
                        metin: 'Kayıt ol',
                        onTap: () => _modDegistir(GirisModu.kayit),
                      ),
                    ),
                    _Soluk(
                      opaklik: x,
                      child: GirisBaglantisi(
                        on: 'Zaten hesabın var mı?',
                        metin: 'Giriş yap',
                        onTap: () => _modDegistir(GirisModu.giris),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum _Islem { eposta, google, apple, dogrulama, kod }

enum _KodSonucu { acildi, ulasilamadi, hata }

// ─────────────────────────────────────────────────────────────────────────────
//  Yardımcı parçalar
// ─────────────────────────────────────────────────────────────────────────────

class _GirisBasligi extends StatelessWidget {
  const _GirisBasligi({
    required this.baslik,
    required this.altBaslik,
    required this.opaklik,
    required this.cikis,
  });

  /// Başlığın ve alt başlığın soldan sağa açılma ilerlemesi (açılışta).
  final double baslik;
  final double altBaslik;

  /// Kayda geçerken ya da klavye açılınca solma.
  final double opaklik;

  /// Kayda geçiş: başlık sola kayarak çıkar.
  final double cikis;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opaklik.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(-30 * cikis, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Silme(
              ilerleme: baslik,
              child: Text(
                'Tekrar hoş geldin',
                style: GirisYazi.baslik(Colors.white),
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ),
            const SizedBox(height: 6),
            _Silme(
              ilerleme: altBaslik,
              child: Text(
                'Kaldığın yerden devam et.',
                style: GirisYazi.altBaslik(
                  Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KayitBasligi extends StatelessWidget {
  const _KayitBasligi({required this.satirlar, required this.gorunur});

  /// Her satırın soldan sağa açılma ilerlemesi.
  final List<double> satirlar;
  final double gorunur;

  static const _satirlar = ['Kampüste', 'yeni bir', 'başlangıç'];

  @override
  Widget build(BuildContext context) {
    final stil = GirisYazi.baslik(Colors.white);
    return Semantics(
      header: true,
      label: _satirlar.join(' '),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _satirlar.length; i++)
            _Silme(
              ilerleme: satirlar[i] * gorunur,
              child: Text(_satirlar[i], style: stil),
            ),
        ],
      ),
    );
  }
}

class _UstButon extends StatelessWidget {
  const _UstButon({
    required this.ikon,
    required this.etiket,
    required this.onTap,
    this.yalnizIkon = false,
  });

  final IconData ikon;
  final String etiket;
  final VoidCallback onTap;
  final bool yalnizIkon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: etiket,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: yalnizIkon ? 10 : 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ikon, size: 20, color: Colors.white),
                if (!yalnizIkon) ...[
                  const SizedBox(width: 6),
                  Text(
                    etiket,
                    style: GirisYazi.stil(
                      14,
                      kalinlik: 500,
                      renk: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Metni soldan sağa yumuşak bir kenarla açar (videodaki başlık girişi:
/// yazı yerinde durur, görünürlüğü soldan sağa ilerler).
class _Silme extends StatelessWidget {
  const _Silme({required this.ilerleme, required this.child});

  final double ilerleme;
  final Widget child;

  /// Yumuşak kenarın genişliği (metin genişliğine oranla).
  static const _kenar = 0.35;

  @override
  Widget build(BuildContext context) {
    if (ilerleme >= 1) return child;
    if (ilerleme <= 0) return Opacity(opacity: 0, child: child);
    final on = ilerleme * (1 + _kenar);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (alan) => LinearGradient(
        colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        stops: [(on - _kenar).clamp(0.0, 1.0), on.clamp(0.0, 1.0)],
      ).createShader(alan),
      child: child,
    );
  }
}

/// Moda göre yüksekliği açılıp kapanan bölüm (kayıt alanları, "şifremi
/// unuttum" gibi). Kapalıyken odak ve ekran okuyucu dışında kalır.
class _Acilir extends StatelessWidget {
  const _Acilir({
    required this.mod,
    required this.bas,
    required this.son,
    required this.kayittaGorunur,
    required this.child,
    this.gizli = false,
  });

  final Animation<double> mod;
  final double bas;
  final double son;
  final bool kayittaGorunur;
  final bool gizli;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (gizli) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: mod,
      child: child,
      builder: (context, child) {
        final g = GirisHareket.aralik(mod.value, bas, son, GirisHareket.gecis);
        final s = kayittaGorunur ? g : 1 - g;
        // Yükseklik önce açılır, içerik ardından belirir (kapanırken tersi).
        final opaklik = kayittaGorunur
            ? GirisHareket.aralik(s, 0.35, 1)
            : GirisHareket.aralik(s, 0.5, 1);
        return Visibility(
          visible: s > 0,
          maintainState: true,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: s,
              child: Opacity(opacity: opaklik, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Saydamlığa göre dokunmayı da kapatan sarmalayıcı.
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
        child: Opacity(opacity: opaklik, child: child),
      ),
    );
  }
}

/// Giriş ↔ kayıt geçişinin anlık değerleri. İki yönün zamanlaması videodaki
/// gibi farklıdır:
/// * İleri (giriş → kayıt): kayıt dalgası sol alttan gelir, sayfa kenarı hemen
///   düzleşir, kayıt başlığı satır satır açılır.
/// * Geri (kayıt → giriş): önce kayıt başlığı kapanır, dalga sol alta çekilir,
///   sayfa kenarı dalgalanır, en son giriş başlığı soldan açılır.
/// Uç değerler (0 ve 1) iki yönde de aynıdır.
class _ModDegerleri {
  const _ModDegerleri({
    required this.dalga,
    required this.kenar,
    required this.salinim,
    required this.formKenari,
    required this.girisBaslik,
    required this.girisAltBaslik,
    required this.girisCikis,
    required this.kayitSatirlari,
    required this.geriDugmesi,
  });

  /// Kayıt sahnesinin geçiş ilerlemesi ([DalgaPozlari.kayitGecisi]).
  final double dalga;

  /// Sayfa kenarı: 0 giriş dalgası, 1 kayıt düz kenarı.
  final double kenar;
  final double salinim;

  /// Formun üst boşluğunu belirleyen kenar ilerlemesi (form kenardan sonra
  /// yerleşir).
  final double formKenari;
  final double girisBaslik;
  final double girisAltBaslik;

  /// İleri geçişte giriş başlığının sola kayıp solması.
  final double girisCikis;
  final List<double> kayitSatirlari;
  final double geriDugmesi;

  static _ModDegerleri hesapla(double m, {required bool geri}) {
    double ar(double t, double a, double b, [Curve e = Curves.linear]) =>
        GirisHareket.aralik(t, a, b, e);
    // Salınım uçlarda sıfır hızla başlayıp biter (sin'in içi ease-in-out).
    double salin(double x) =>
        7 * math.sin(math.pi * Curves.easeInOut.transform(x));
    if (!geri) {
      return _ModDegerleri(
        dalga: ar(m, 0, 0.86, GirisHareket.kayitGelisi),
        kenar: ar(m, 0.04, 0.32, GirisHareket.gecis),
        salinim: salin(ar(m, 0.04, 0.6)),
        formKenari: ar(m, 0.15, 0.7, GirisHareket.gecis),
        girisBaslik: 1,
        girisAltBaslik: 1,
        girisCikis: ar(m, 0, 0.22, Curves.easeIn),
        kayitSatirlari: [
          for (var i = 0; i < 3; i++)
            ar(m, 0.34 + i * 0.07, 0.52 + i * 0.07, Curves.easeOut),
        ],
        geriDugmesi: ar(m, 0.35, 0.55),
      );
    }
    final g = 1 - m;
    return _ModDegerleri(
      // Videoda yığın yerinden kalkıp hızla sol alta çekilir.
      dalga: 1 - ar(g, 0.02, 0.85, GirisHareket.kayitDonusu),
      kenar: 1 - ar(g, 0.3, 0.62, GirisHareket.gecis),
      salinim: salin(ar(g, 0.25, 0.75)),
      formKenari: 1 - ar(g, 0.1, 0.6, GirisHareket.gecis),
      girisBaslik: ar(g, 0.62, 0.92, Curves.easeOut),
      girisAltBaslik: ar(g, 0.7, 1, Curves.easeOut),
      girisCikis: 0,
      // Son satır önce kapanır.
      kayitSatirlari: [
        for (var i = 0; i < 3; i++)
          1 - ar(g, 0.05 * (2 - i), 0.05 * (2 - i) + 0.16, Curves.easeIn),
      ],
      geriDugmesi: 1 - ar(g, 0, 0.15),
    );
  }
}

/// Form öğeleri için mod ilerlemesi: ileride aynen [parent], geride daha
/// erken biter (kayıt alanları videodaki gibi hemen toplanır).
class _YonluMod extends Animation<double>
    with AnimationWithParentMixin<double> {
  _YonluMod(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value {
    final m = parent.value;
    if (parent.status != AnimationStatus.reverse) return m;
    return 1 - GirisHareket.aralik(1 - m, 0, 0.4);
  }
}
