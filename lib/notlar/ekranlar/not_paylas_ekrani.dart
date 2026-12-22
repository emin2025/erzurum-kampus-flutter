import 'dart:io';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestModel.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestService.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/esit_yazi.dart';
import 'package:erzurum_kampus/widgets/form_denetimi.dart';
import 'package:erzurum_kampus/widgets/kampus_ipucu.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../bilesenler/not_bilgi_formu.dart';
import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_servisi.dart';
import '../not_yukleyici.dart';
import 'not_detay_ekrani.dart';

/// Not paylaşma sihirbazı: Tür → Dosyalar → Bilgiler → Yayınla.
/// [istek] verilirse bir not isteği karşılanıyordur: bilgiler hazır gelir,
/// yayınlanınca isteyen kişiye haber gider.
class NotPaylasEkrani extends StatefulWidget {
  const NotPaylasEkrani({super.key, this.istek});

  final NoteRequest? istek;

  @override
  State<NotPaylasEkrani> createState() => _NotPaylasEkraniState();
}

class _NotPaylasEkraniState extends State<NotPaylasEkrani> {
  static const _adimAdlari = ['Tür', 'Dosyalar', 'Bilgiler', 'Yayınla'];
  static const _mb = 1024 * 1024;

  int _adim = 0;
  bool _geriGidiyor = false;

  final _t = NotTaslagi();
  late final NotBilgileri _b = NotBilgileri(
    baslik: _ilkBaslik,
    ders: widget.istek?.dersAdi ?? '',
    bolum: widget.istek?.bolum ?? '',
    donem: widget.istek?.donem ?? '',
  );

  /// İsteğe göre başlık önerisi: "Fizik I vize notları".
  late final String _ilkBaslik = switch (widget.istek) {
    null => '',
    NoteRequest(sinavTipi: 'Genel', :final dersAdi) => '$dersAdi notları',
    NoteRequest(:final sinavTipi, :final dersAdi) =>
      '$dersAdi ${Turkce.kucuk(sinavTipi)} notları',
  };
  final _bilgiFormu = GlobalKey<FormState>();
  final _yayinFormu = GlobalKey<FormState>();
  final _secici = ImagePicker();
  bool _onay = false;

  int? _pdfSayfa;
  int _pdfBoyut = 0;
  bool _pdfSayiliyor = false;

  NotYukleyici? _yukleyici;
  final _ilerleme = ValueNotifier<double>(0);
  bool _yukleniyor = false;

  @override
  void initState() {
    super.initState();
    _profiliDoldur();
  }

  @override
  void dispose() {
    _b.dispose();
    _ilerleme.dispose();
    super.dispose();
  }

  Future<void> _profiliDoldur() async {
    try {
      final p = await NotServisi.instance.profilim();
      if (!mounted) return;
      if (_b.bolum.text.isEmpty) _b.bolum.text = p.bolum;
      if (_b.universite.text.isEmpty) _b.universite.text = p.universite;
    } catch (_) {
      // Profil okunamazsa alanlar boş kalır; kullanıcı doldurur.
    }
  }

  bool get _degisti =>
      _t.pdf != null ||
      _t.fotograflar.isNotEmpty ||
      _t.onizlemeler.isNotEmpty ||
      _t.kapak != null ||
      _b.baslik.text != _ilkBaslik ||
      _b.aciklama.text.trim().isNotEmpty;

  // ── Adımlar arası ──────────────────────────────────────────────────────────

  (String, String)? _dosyaHatasi() {
    if (_t.tur == NotTuru.pdf) {
      if (_t.pdf == null) {
        return ('PDF seçmedin', 'Paylaşacağın PDF dosyasını seç.');
      }
      if (_t.satilik && _t.onizlemeler.isEmpty) {
        return (
          'Önizleme ekle',
          'Alıcıların satın almadan görebileceği en az bir sayfa görseli ekle.',
        );
      }
    } else {
      if (_t.fotograflar.isEmpty) {
        return ('Fotoğraf ekle', 'Notunun sayfalarını fotoğraf olarak ekle.');
      }
      if (_t.satilik && _t.fotograflar.length < 2) {
        return (
          'En az 2 sayfa gerekli',
          'Satılık notta en az bir sayfa önizlemede açık, en az bir sayfa kilitli olmalı.',
        );
      }
    }
    return null;
  }

  void _ileri() {
    FocusScope.of(context).unfocus();
    _b.etiketiTamamla();
    if (_adim == 1) {
      final hata = _dosyaHatasi();
      if (hata != null) {
        KampusToast.uyari(hata.$1, mesaj: hata.$2, context: context);
        return;
      }
    }
    if (_adim == 2 && !formuDenetle(_bilgiFormu)) {
      KampusToast.uyari(
        'Eksik bilgi var',
        mesaj: 'İşaretli alanlara bir bak.',
        context: context,
      );
      return;
    }
    if (_adim == 3) {
      _yayinla();
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _geriGidiyor = false;
      _adim++;
    });
  }

  void _onceki() {
    FocusScope.of(context).unfocus();
    if (_adim == 0) return;
    setState(() {
      _geriGidiyor = true;
      _adim--;
    });
  }

  Future<void> _kapat() async {
    if (_yukleniyor) {
      await _iptalSor();
      return;
    }
    if (_degisti) {
      final evet = await notOnayi(
        context,
        baslik: 'Paylaşmaktan vazgeç?',
        mesaj: 'Girdiğin bilgiler ve seçtiğin dosyalar kaydedilmeyecek.',
        onay: 'Vazgeç',
        vazgec: 'Devam et',
        tehlikeli: true,
      );
      if (!evet) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _iptalSor() async {
    final evet = await notOnayi(
      context,
      baslik: 'Yüklemeyi iptal et?',
      mesaj:
          'Şu ana kadar yüklenen dosyalar silinir; bilgilerin ekranda kalır.',
      onay: 'İptal et',
      vazgec: 'Devam et',
      tehlikeli: true,
    );
    if (evet) _yukleyici?.iptalEt();
  }

  // ── Dosya seçimi ───────────────────────────────────────────────────────────

  Future<void> _pdfSec() async {
    try {
      final r = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      final yol = r?.files.single.path;
      if (yol == null || !mounted) return;
      if (!yol.toLowerCase().endsWith('.pdf')) {
        KampusToast.uyari(
          'PDF seçmelisin',
          mesaj: 'Yalnızca PDF dosyaları yüklenebilir.',
          context: context,
        );
        return;
      }
      final dosya = File(yol);
      final boyut = await dosya.length();
      if (!mounted) return;
      if (boyut > NotKurallari.enFazlaPdfMb * _mb) {
        KampusToast.uyari(
          'Dosya çok büyük',
          mesaj:
              'PDF en fazla ${NotKurallari.enFazlaPdfMb} MB olabilir. Sıkıştırıp tekrar dene.',
          context: context,
        );
        return;
      }
      setState(() {
        _t.pdf = dosya;
        _pdfBoyut = boyut;
        _pdfSayfa = null;
        _pdfSayiliyor = boyut <= 30 * _mb;
      });
      if (_pdfSayiliyor) {
        final bayt = await dosya.readAsBytes();
        final sayi = await compute(NotKurallari.pdfSayfaSayisi, bayt);
        if (mounted && _t.pdf == dosya) {
          setState(() {
            _pdfSayfa = sayi;
            _pdfSayiliyor = false;
          });
        }
      }
    } catch (e) {
      debugPrint('PDF seçilemedi: $e');
      if (mounted) {
        setState(() => _pdfSayiliyor = false);
        KampusToast.hata(
          'Dosya açılamadı',
          mesaj: 'Dosyalara erişim izni vermen gerekebilir.',
          context: context,
        );
      }
    }
  }

  /// Galeriden ya da kameradan görsel seçer; en fazla [kalan] tane döner.
  Future<List<File>> _gorselSec(
    ImageSource kaynak,
    int kalan, {
    double enGenislik = 2200,
    int kalite = 85,
  }) async {
    if (kalan <= 0) return const [];
    try {
      final List<XFile> secilen;
      if (kaynak == ImageSource.camera || kalan == 1) {
        final f = await _secici.pickImage(
          source: kaynak,
          maxWidth: enGenislik,
          imageQuality: kalite,
        );
        secilen = [?f];
      } else {
        secilen = await _secici.pickMultiImage(
          maxWidth: enGenislik,
          imageQuality: kalite,
          limit: kalan,
        );
      }
      if (secilen.length > kalan && mounted) {
        KampusToast.uyari(
          'Sınıra ulaştın',
          mesaj: 'İlk $kalan görsel eklendi.',
          context: context,
        );
      }
      return [for (final x in secilen.take(kalan)) File(x.path)];
    } on PlatformException catch (e) {
      debugPrint('Görsel seçilemedi: $e');
      if (mounted) {
        KampusToast.hata(
          kaynak == ImageSource.camera
              ? 'Kamera açılamadı'
              : 'Fotoğraflara erişilemedi',
          mesaj: 'Ayarlar\'dan izin vermen gerekebilir.',
          context: context,
        );
      }
      return const [];
    }
  }

  Future<void> _fotografEkle(ImageSource kaynak) async {
    final yeni = await _gorselSec(
      kaynak,
      NotKurallari.enFazlaFotograf - _t.fotograflar.length,
    );
    if (yeni.isEmpty || !mounted) return;
    setState(() => _t.fotograflar.addAll(yeni));
  }

  Future<void> _onizlemeEkle() async {
    final yeni = await _gorselSec(
      ImageSource.gallery,
      NotKurallari.enFazlaOnizleme - _t.onizlemeler.length,
      enGenislik: 1600,
      kalite: 80,
    );
    if (yeni.isEmpty || !mounted) return;
    setState(() => _t.onizlemeler.addAll(yeni));
  }

  Future<void> _kapakSec() async {
    final yeni = await _gorselSec(ImageSource.gallery, 1, enGenislik: 1200);
    if (yeni.isEmpty || !mounted) return;
    setState(() => _t.kapak = yeni.first);
  }

  // ── Yayınla ────────────────────────────────────────────────────────────────

  Future<void> _yayinla() async {
    if (!formuDenetle(_yayinFormu)) {
      KampusToast.uyari(
        'Fiyatı kontrol et',
        mesaj: NotBilgileri.fiyatHatasi(_b.fiyatDegeri),
        context: context,
      );
      return;
    }
    if (!_onay) {
      KampusToast.uyari(
        'Onay kutusunu işaretle',
        mesaj: 'Notu paylaşma hakkın olduğunu onaylaman gerekiyor.',
        context: context,
      );
      return;
    }
    _t
      ..baslik = _b.baslik.text.trim()
      ..ders = _b.ders.text.trim()
      ..bolum = _b.bolum.text.trim()
      ..universite = _b.universite.text.trim()
      ..donem = _b.donem
      ..aciklama = _b.aciklama.text.trim()
      ..etiketler = [..._b.etiketler]
      ..fiyat = _t.satilik ? _b.fiyatDegeri : null;

    setState(() => _yukleniyor = true);
    _ilerleme.value = 0;
    final yukleyici = _yukleyici = NotYukleyici();
    try {
      final profil = await NotServisi.instance.profilim();
      final id = await yukleyici.yukle(
        _t,
        profil,
        ilerleme: (v) => _ilerleme.value = v,
      );
      await NotServisi.instance.bolumuHatirla(_t.bolum);
      final karsilama = await _istegiKarsila(id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      KampusToast.basari(
        'Notun yayında!',
        mesaj: switch (karsilama) {
          KarsilamaSonucu.tamam => 'Notu isteyen öğrenciye haber verdik.',
          KarsilamaSonucu.baskasiKarsiladi =>
            'Bu isteği senden önce biri karşılamış; notun yine de herkese açık.',
          _ when _t.satilik =>
            'Satın alma talepleri geldiğinde sana bildirim göndereceğiz.',
          _ => 'Arkadaşların artık notuna ulaşabilir.',
        },
        context: context,
      );
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => NotDetayEkrani(notId: id)),
      );
    } on NotYuklemeIptal {
      if (!mounted) return;
      setState(() => _yukleniyor = false);
      KampusToast.bilgi(
        'Yükleme iptal edildi',
        mesaj: 'Bilgilerin duruyor; istediğinde tekrar dene.',
        context: context,
      );
    } catch (e) {
      debugPrint('Not yayınlanamadı: $e');
      if (!mounted) return;
      setState(() => _yukleniyor = false);
      KampusToast.hata(
        'Not yayınlanamadı',
        mesaj: DostcaHata.metin(e),
        context: context,
      );
    } finally {
      _yukleyici = null;
    }
  }

  /// Not bir istek üzerine paylaşıldıysa isteği karşılar. Olmazsa not yine
  /// de yayındadır; paylaşan kişi hatayla karşılaşmaz.
  Future<KarsilamaSonucu?> _istegiKarsila(String notId) async {
    final istek = widget.istek;
    if (istek == null) return null;
    try {
      return await NoteRequestService.instance.karsila(
        istekId: istek.id,
        notId: notId,
        baslik: _t.baslik,
        paylasimTuru: _t.paylasim.kayit,
        fiyat: _t.fiyat,
      );
    } catch (e) {
      debugPrint('Not isteği güncellenemedi: $e');
      return null;
    }
  }

  // ── Ekran ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_yukleniyor && _adim == 0 && !_degisti,
      onPopInvokedWithResult: (geriDondu, _) {
        if (geriDondu) return;
        if (_adim > 0 && !_yukleniyor) {
          _onceki();
        } else {
          _kapat();
        }
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: context.kcBg,
            appBar: AppBar(
              backgroundColor: context.kcSurf,
              surfaceTintColor: Colors.transparent,
              leading: IconButton(
                tooltip: 'Kapat',
                icon: const Icon(Icons.close_rounded),
                onPressed: _kapat,
              ),
              title: Text(
                widget.istek != null ? 'İsteği karşıla' : 'Not paylaş',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(46),
                child: _AdimGostergesi(adim: _adim, adlar: _adimAdlari),
              ),
            ),
            body: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  final yon = _geriGidiyor ? -1.0 : 1.0;
                  final giren = child.key == ValueKey(_adim);
                  final kayma = Tween<Offset>(
                    begin: Offset((giren ? 0.08 : -0.08) * yon, 0),
                    end: Offset.zero,
                  ).animate(anim);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(position: kayma, child: child),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey(_adim),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: switch (_adim) {
                      0 => _turAdimi(),
                      1 => _dosyaAdimi(),
                      2 => _bilgiAdimi(),
                      _ => _yayinAdimi(),
                    },
                  ),
                ),
              ),
            ),
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: context.kcSurf,
                border: Border(
                  top: BorderSide(color: context.kcBord.withValues(alpha: 0.5)),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      if (_adim > 0) ...[
                        Expanded(
                          flex: 2,
                          child: NotButonu(
                            etiket: 'Geri',
                            ikon: Icons.arrow_back_rounded,
                            ikincil: true,
                            onPressed: _onceki,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 3,
                        child: NotButonu(
                          etiket: _adim == 3 ? 'Yayınla' : 'Devam',
                          ikon: _adim == 3
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          onPressed: _ileri,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_yukleniyor)
            _YuklemeKatmani(ilerleme: _ilerleme, iptal: _iptalSor),
        ],
      ),
    );
  }

  // ── 1. Tür ─────────────────────────────────────────────────────────────────

  List<Widget> _turAdimi() => [
    if (widget.istek case final istek?) ...[
      KampusIpucu(
        baslik: '"${istek.dersAdi}" isteğini karşılıyorsun',
        mesaj: istek.aciklama.isEmpty
            ? 'Notun yayınlanınca isteyen öğrenciye haber vereceğiz.'
            : 'Aradığı: ${istek.aciklama}',
        ton: KampusTon.sihir,
        ikon: Icons.campaign_rounded,
        yogun: true,
      ),
      const SizedBox(height: 20),
    ],
    const _AdimBasligi('Ne paylaşıyorsun?', 'Notunun biçimini seç.'),
    // Yan yana kartlar, metinleri farklı uzunlukta olsa da eşit boyda durur.
    IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _SecimKarti(
              ikon: Icons.picture_as_pdf_rounded,
              baslik: 'PDF',
              metin:
                  'Dijital ya da taranmış not, en fazla ${NotKurallari.enFazlaPdfMb} MB',
              secili: _t.tur == NotTuru.pdf,
              onTap: () => setState(() => _t.tur = NotTuru.pdf),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _SecimKarti(
              ikon: Icons.photo_library_rounded,
              baslik: 'Fotoğraf',
              metin:
                  'Defter sayfalarının fotoğrafları, en fazla ${NotKurallari.enFazlaFotograf} sayfa',
              secili: _t.tur == NotTuru.fotograf,
              onTap: () => setState(() => _t.tur = NotTuru.fotograf),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 28),
    const _AdimBasligi('Nasıl paylaşacaksın?', 'Daha sonra değiştirilemez.'),
    IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _SecimKarti(
              ikon: Icons.volunteer_activism_rounded,
              baslik: 'Ücretsiz',
              metin: 'Herkes hemen açıp okuyabilir',
              renk: const Color(0xFF059669),
              secili: _t.paylasim == PaylasimTuru.ucretsiz,
              onTap: () => setState(() => _t.paylasim = PaylasimTuru.ucretsiz),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _SecimKarti(
              ikon: Icons.sell_rounded,
              baslik: 'Satılık',
              metin: 'Önizleme açık, tamamı satın alınca',
              secili: _t.paylasim == PaylasimTuru.satilik,
              onTap: () => setState(() => _t.paylasim = PaylasimTuru.satilik),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 18),
    AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _t.satilik
          ? const _MaddeKutusu(
              key: ValueKey('satilik'),
              maddeler: [
                (
                  Icons.payments_rounded,
                  'Fiyatı sen belirlersin; ödeme alıcıyla aranızda yapılır.',
                ),
                (
                  Icons.lock_rounded,
                  'Herkes yalnızca seçtiğin önizleme sayfalarını görür.',
                ),
                (
                  Icons.verified_rounded,
                  'Ödemeyi aldığın talebi onaylarsın, not o kişiye açılır.',
                ),
              ],
            )
          : const _MaddeKutusu(
              key: ValueKey('ucretsiz'),
              maddeler: [
                (
                  Icons.public_rounded,
                  'Notun herkese açık olur, isteyen hemen açar.',
                ),
                (
                  Icons.favorite_rounded,
                  'Beğeni ve açılma sayılarını takip edebilirsin.',
                ),
              ],
            ),
    ),
  ];

  // ── 2. Dosyalar ────────────────────────────────────────────────────────────

  List<Widget> _dosyaAdimi() {
    if (_t.tur == NotTuru.pdf) {
      final pdf = _t.pdf;
      return [
        const _AdimBasligi(
          'PDF dosyan',
          'En fazla ${NotKurallari.enFazlaPdfMb} MB.',
        ),
        if (pdf == null)
          _BosAlan(
            ikon: Icons.upload_file_rounded,
            baslik: 'PDF seç',
            metin: 'Telefonundaki dosyalardan bir PDF seç',
            onTap: _pdfSec,
          )
        else
          _PdfSatiri(
            ad: pdf.path.split(RegExp(r'[\\/]')).last,
            boyut: _pdfBoyut,
            sayfa: _pdfSayiliyor
                ? 'Sayfalar sayılıyor…'
                : (_pdfSayfa ?? 0) > 0
                ? '$_pdfSayfa sayfa'
                : null,
            degistir: _pdfSec,
            kaldir: () => setState(() {
              _t.pdf = null;
              _pdfSayfa = null;
            }),
          ),
        if (_t.satilik) ...[
          const SizedBox(height: 28),
          _AdimBasligi(
            'Önizleme görselleri',
            'Alıcıların satın almadan göreceği sayfalar (1–${NotKurallari.enFazlaOnizleme}). '
                'Notun tamamını koyma; birkaç örnek sayfa yeterli.',
          ),
          _GorselIzgarasi(
            dosyalar: _t.onizlemeler,
            enFazla: NotKurallari.enFazlaOnizleme,
            ekle: _onizlemeEkle,
            kaldir: (i) => setState(() => _t.onizlemeler.removeAt(i)),
          ),
        ],
        const SizedBox(height: 28),
        const _AdimBasligi(
          'Kapak (isteğe bağlı)',
          'Listelerde notunu temsil eder. Eklemezsen ders adından bir kapak oluşturulur.',
        ),
        Row(
          children: [
            SizedBox(
              width: 96,
              height: 128,
              child: _t.kapak == null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: UretilenKapak(
                        anahtar: _b.ders.text.isNotEmpty ? _b.ders.text : 'Not',
                        tur: NotTuru.pdf,
                        kucuk: true,
                      ),
                    )
                  : _GorselKutusu(
                      dosya: _t.kapak!,
                      kaldir: () => setState(() => _t.kapak = null),
                    ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: NotButonu(
                etiket: _t.kapak == null ? 'Kapak seç' : 'Değiştir',
                ikon: Icons.image_rounded,
                ikincil: true,
                onPressed: _kapakSec,
              ),
            ),
          ],
        ),
      ];
    }

    final foto = _t.fotograflar;
    final bolum = NotKurallari.fotograflariBol(
      foto.length,
      satilik: _t.satilik,
      acikSayfa: _t.acikSayfa,
    );
    final dolu = foto.length >= NotKurallari.enFazlaFotograf;
    return [
      _AdimBasligi(
        'Sayfa fotoğrafları',
        'Sayfaları sırayla ekle; basılı tutup sürükleyerek sırasını değiştirebilirsin. '
            'En fazla ${NotKurallari.enFazlaFotograf} sayfa.',
      ),
      Row(
        children: [
          Expanded(
            child: NotButonu(
              etiket: 'Galeriden',
              ikon: Icons.photo_library_rounded,
              ikincil: true,
              onPressed: dolu ? null : () => _fotografEkle(ImageSource.gallery),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NotButonu(
              etiket: 'Kamerayla',
              ikon: Icons.photo_camera_rounded,
              ikincil: true,
              onPressed: dolu ? null : () => _fotografEkle(ImageSource.camera),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (foto.isEmpty)
        _BosAlan(
          ikon: Icons.add_photo_alternate_rounded,
          baslik: 'Henüz sayfa eklemedin',
          metin: 'Işığı iyi bir ortamda, sayfayı tam kadraja alarak çek',
          onTap: () => _fotografEkle(ImageSource.gallery),
        )
      else ...[
        SizedBox(
          height: 172,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: foto.length,
            proxyDecorator: (child, _, _) =>
                Material(color: Colors.transparent, child: child),
            onReorder: (eski, yeni) => setState(() {
              if (yeni > eski) yeni--;
              foto.insert(yeni, foto.removeAt(eski));
            }),
            itemBuilder: (_, i) => Padding(
              key: ObjectKey(foto[i]),
              padding: const EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 129,
                child: _GorselKutusu(
                  dosya: foto[i],
                  sira: i + 1,
                  kilitli: i >= bolum.acik,
                  kaldir: () => setState(() => foto.removeAt(i)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${foto.length} / ${NotKurallari.enFazlaFotograf} sayfa',
          style: TextStyle(fontSize: 12.5, color: context.kcSub),
        ),
      ],
      if (_t.satilik) ...[
        const SizedBox(height: 24),
        if (foto.length >= 2)
          _AcikSayfaSecici(
            acik: bolum.acik,
            kilitli: bolum.kilitli,
            enFazla: NotKurallari.fotograflariBol(
              foto.length,
              satilik: true,
              acikSayfa: 99,
            ).acik,
            degisti: (v) => setState(() => _t.acikSayfa = v),
          )
        else
          const KampusIpucu(
            baslik: 'Satılık notta en az 2 sayfa olmalı',
            mesaj:
                'İlk sayfalar önizlemede herkese açık olur, gerisi satın alınca açılır.',
            ton: KampusTon.bilgi,
            ikon: Icons.lock_rounded,
            yogun: true,
          ),
      ],
    ];
  }

  // ── 3. Bilgiler ────────────────────────────────────────────────────────────

  List<Widget> _bilgiAdimi() => [
    const _AdimBasligi(
      'Notunu tanıt',
      'Açık bir başlık ve doğru ders adı, notunun aramada bulunmasını sağlar.',
    ),
    Form(
      key: _bilgiFormu,
      child: NotBilgiFormu(bilgi: _b),
    ),
  ];

  // ── 4. Yayınla ─────────────────────────────────────────────────────────────

  List<Widget> _yayinAdimi() {
    final bolum = NotKurallari.fotograflariBol(
      _t.fotograflar.length,
      satilik: _t.satilik,
      acikSayfa: _t.acikSayfa,
    );
    final icerik = _t.tur == NotTuru.pdf
        ? 'PDF${(_pdfSayfa ?? 0) > 0 ? ' · $_pdfSayfa sayfa' : ''}'
              '${_t.satilik ? ' · ${_t.onizlemeler.length} önizleme' : ''}'
        : 'Fotoğraf · ${_t.fotograflar.length} sayfa'
              '${_t.satilik ? ' (${bolum.acik} açık, ${bolum.kilitli} kilitli)' : ''}';
    return [
      Form(
        key: _yayinFormu,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_t.satilik) ...[
              const _AdimBasligi('Fiyatın', 'Notun için istediğin tutarı yaz.'),
              NotFiyatAlani(bilgi: _b),
              const SizedBox(height: 24),
            ],
            const _AdimBasligi('Son kontrol', 'Her şey doğruysa yayınla.'),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.kcSurf,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : AppColors.border,
                ),
              ),
              child: Column(
                children: [
                  _OzetSatiri('Başlık', _b.baslik.text.trim()),
                  _OzetSatiri('Ders', _b.ders.text.trim()),
                  if (_b.donem.isNotEmpty) _OzetSatiri('Dönem', _b.donem),
                  _OzetSatiri('İçerik', icerik),
                  _OzetSatiri('Paylaşım', _t.satilik ? 'Satılık' : 'Ücretsiz'),
                  if (_b.etiketler.isNotEmpty)
                    _OzetSatiri(
                      'Etiketler',
                      _b.etiketler.map((e) => '#$e').join(' '),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Material(
              color: context.kcSurf,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _onay = !_onay),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: _onay,
                        activeColor: AppColors.accent,
                        onChanged: (v) => setState(() => _onay = v ?? false),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 11),
                          child: Text(
                            'Bu not bana ait ya da paylaşma hakkım var. Kişisel bilgi, sınav '
                            'kurallarına aykırı ya da uygunsuz içerik yok.',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: context.kcText,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_t.satilik) ...[
              const SizedBox(height: 16),
              const KampusIpucu(
                baslik: 'Satın alma nasıl işler?',
                mesaj:
                    'Talepler sana bildirim olarak gelir. Ödemeyi aldıktan sonra talebi onayla; '
                    'not o kişiye hemen açılır.',
                ton: KampusTon.bilgi,
                ikon: Icons.info_rounded,
                yogun: true,
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Parçalar
// ─────────────────────────────────────────────────────────────────────────────

class _AdimGostergesi extends StatelessWidget {
  const _AdimGostergesi({required this.adim, required this.adlar});
  final int adim;
  final List<String> adlar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: EsitYazi(
        etiketler: adlar,
        stil: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
        bosluk: 6,
        child: Row(
          children: [
            for (var i = 0; i < adlar.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= adim
                            ? AppColors.accent
                            : context.kcBord.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      adlar[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: i == adim
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: i <= adim ? context.kcVurgu : context.kcMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AdimBasligi extends StatelessWidget {
  const _AdimBasligi(this.baslik, this.metin);
  final String baslik;
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          baslik,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: context.kcText,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          metin,
          style: TextStyle(fontSize: 13.5, height: 1.45, color: context.kcSub),
        ),
      ],
    ),
  );
}

class _SecimKarti extends StatelessWidget {
  const _SecimKarti({
    required this.ikon,
    required this.baslik,
    required this.metin,
    required this.secili,
    required this.onTap,
    this.renk = AppColors.accent,
  });

  final IconData ikon;
  final String baslik;
  final String metin;
  final bool secili;
  final VoidCallback onTap;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: secili,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: secili
              ? renk.withValues(alpha: context.isDark ? 0.16 : 0.06)
              : context.kcSurf,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: secili
                ? renk
                : (context.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : AppColors.border),
            width: secili ? 1.6 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: secili ? renk : renk.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          ikon,
                          size: 21,
                          color: secili ? Colors.white : renk,
                        ),
                      ),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: secili ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: renk,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    baslik,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: context.kcText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    metin,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: context.kcSub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MaddeKutusu extends StatelessWidget {
  const _MaddeKutusu({super.key, required this.maddeler});
  final List<(IconData, String)> maddeler;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.kcAlan,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        for (final (ikon, metin) in maddeler)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(ikon, size: 17, color: context.kcVurgu),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    metin,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: context.kcText,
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

class _BosAlan extends StatelessWidget {
  const _BosAlan({
    required this.ikon,
    required this.baslik,
    required this.metin,
    required this.onTap,
  });
  final IconData ikon;
  final String baslik;
  final String metin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.isDark
          ? const Color(0xFF16152E)
          : AppColors.accentSoft.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: CustomPaint(
          painter: _KesikKenar(renk: AppColors.accent.withValues(alpha: 0.45)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
            child: Column(
              children: [
                Icon(ikon, size: 36, color: AppColors.accent),
                const SizedBox(height: 10),
                Text(
                  baslik,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: context.kcText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metin,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: context.kcSub),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KesikKenar extends CustomPainter {
  _KesikKenar({required this.renk});
  final Color renk;

  @override
  void paint(Canvas canvas, Size size) {
    final yol = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(18),
        ).deflate(0.75),
      );
    final kalem = Paint()
      ..color = renk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in yol.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 6), kalem);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _KesikKenar eski) => eski.renk != renk;
}

class _PdfSatiri extends StatelessWidget {
  const _PdfSatiri({
    required this.ad,
    required this.boyut,
    required this.sayfa,
    required this.degistir,
    required this.kaldir,
  });

  final String ad;
  final int boyut;
  final String? sayfa;
  final VoidCallback degistir;
  final VoidCallback kaldir;

  String get _boyut => boyut >= 1024 * 1024
      ? '${(boyut / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB'
      : '${(boyut / 1024).ceil()} KB';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.picture_as_pdf_rounded,
              color: AppColors.error,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: context.kcText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [_boyut, ?sayfa].join(' · '),
                  style: TextStyle(fontSize: 12.5, color: context.kcSub),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: degistir,
            style: TextButton.styleFrom(
              foregroundColor: context.kcVurgu,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Değiştir'),
          ),
          IconButton(
            tooltip: 'Kaldır',
            onPressed: kaldir,
            icon: Icon(Icons.close_rounded, color: context.kcSub),
          ),
        ],
      ),
    );
  }
}

class _GorselKutusu extends StatelessWidget {
  const _GorselKutusu({
    required this.dosya,
    required this.kaldir,
    this.sira,
    this.kilitli = false,
  });
  final File dosya;
  final VoidCallback kaldir;
  final int? sira;
  final bool kilitli;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(dosya, fit: BoxFit.cover, cacheWidth: 360),
          if (kilitli)
            ColoredBox(
              color: const Color(0xFF1E1B4B).withValues(alpha: 0.55),
              child: const Center(
                child: Icon(Icons.lock_rounded, color: Colors.white, size: 26),
              ),
            ),
          if (sira != null)
            Positioned(
              left: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$sira',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          Positioned(
            right: 2,
            top: 2,
            child: IconButton(
              tooltip: 'Kaldır',
              onPressed: kaldir,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.55),
                minimumSize: const Size(32, 32),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(
                Icons.close_rounded,
                color: Colors.white,
                size: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GorselIzgarasi extends StatelessWidget {
  const _GorselIzgarasi({
    required this.dosyalar,
    required this.enFazla,
    required this.ekle,
    required this.kaldir,
  });

  final List<File> dosyalar;
  final int enFazla;
  final VoidCallback ekle;
  final ValueChanged<int> kaldir;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 3 / 4,
      children: [
        for (var i = 0; i < dosyalar.length; i++)
          _GorselKutusu(
            dosya: dosyalar[i],
            sira: i + 1,
            kaldir: () => kaldir(i),
          ),
        if (dosyalar.length < enFazla)
          Material(
            color: context.isDark
                ? const Color(0xFF16152E)
                : AppColors.accentSoft.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: ekle,
              borderRadius: BorderRadius.circular(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_photo_alternate_rounded,
                    color: AppColors.accent,
                    size: 28,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ekle',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: context.kcVurgu,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AcikSayfaSecici extends StatelessWidget {
  const _AcikSayfaSecici({
    required this.acik,
    required this.kilitli,
    required this.enFazla,
    required this.degisti,
  });

  final int acik;
  final int kilitli;
  final int enFazla;
  final ValueChanged<int> degisti;

  @override
  Widget build(BuildContext context) {
    Widget dugme(IconData ikon, VoidCallback? onTap, String ipucu) =>
        IconButton.filledTonal(
          tooltip: ipucu,
          onPressed: onTap,
          icon: Icon(ikon),
          style: IconButton.styleFrom(
            minimumSize: const Size(44, 44),
            foregroundColor: context.kcVurgu,
            backgroundColor: context.kcVurguZemin,
            disabledForegroundColor: context.kcMuted,
            disabledBackgroundColor: context.kcAlan,
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Önizlemede açık sayfa',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: context.kcText,
                  ),
                ),
              ),
              dugme(
                Icons.remove_rounded,
                acik > 1 ? () => degisti(acik - 1) : null,
                'Azalt',
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '$acik',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: context.kcText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              dugme(
                Icons.add_rounded,
                acik < enFazla ? () => degisti(acik + 1) : null,
                'Artır',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'İlk $acik sayfayı herkes görür; kalan $kilitli sayfa satın alınca açılır.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: context.kcSub,
            ),
          ),
        ],
      ),
    );
  }
}

class _OzetSatiri extends StatelessWidget {
  const _OzetSatiri(this.etiket, this.deger);
  final String etiket;
  final String deger;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            etiket,
            style: TextStyle(fontSize: 13.5, color: context.kcSub),
          ),
        ),
        Expanded(
          child: Text(
            deger.isEmpty ? '–' : deger,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: context.kcText,
            ),
          ),
        ),
      ],
    ),
  );
}

class _YuklemeKatmani extends StatelessWidget {
  const _YuklemeKatmani({required this.ilerleme, required this.iptal});
  final ValueNotifier<double> ilerleme;
  final VoidCallback iptal;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.55),
        child: Center(
          child: Container(
            width: 280,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
            decoration: BoxDecoration(
              color: context.kcSurf,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ValueListenableBuilder<double>(
                valueListenable: ilerleme,
                builder: (context, v, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 88,
                      height: 88,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: v),
                            duration: const Duration(milliseconds: 250),
                            builder: (_, d, _) => CircularProgressIndicator(
                              value: d <= 0 ? null : d,
                              strokeWidth: 6,
                              strokeCap: StrokeCap.round,
                              color: AppColors.accent,
                              backgroundColor: context.kcBord.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          Center(
                            child: Text(
                              '%${(v * 100).round()}',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: context.kcText,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      v >= 1 ? 'Son dokunuşlar…' : 'Notun yükleniyor',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: context.kcText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bitene kadar uygulamadan çıkma.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, color: context.kcSub),
                    ),
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: v >= 1 ? null : iptal,
                      style: TextButton.styleFrom(
                        foregroundColor: context.kcHata,
                        minimumSize: const Size(88, 44),
                      ),
                      child: const Text(
                        'İptal et',
                        style: TextStyle(fontWeight: FontWeight.w700),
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
