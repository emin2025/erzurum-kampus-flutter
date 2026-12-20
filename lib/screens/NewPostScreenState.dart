import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/ilan_kurallari.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/LocationService.dart';
import 'package:erzurum_kampus/screens/MapPickerScreen.dart';
import 'package:erzurum_kampus/screens/OcrService.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:erzurum_kampus/services/hassas_gorsel_gizleyici.dart';
import 'package:erzurum_kampus/services/kayip_esya_service.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/reklam_sdk.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NewPostScreen — ilan ver / ilanı düzenle
//
//  Adım 0: medya + ilan türü (kayıp eşyada "Buldum / Kaybettim" ve isim)
//  Adım 1: kategori      Adım 2: detaylar
//
//  • Kayıp eşyada isim okuma ekranı hiç kilitlemez: tarama arka planda sürer,
//    sonucu (bulundu / öneri / yazı yok / okunamadı) tatlı bir kartla söyler.
//  • Hatalar alanın hemen altında, nazik bir dille gösterilir; ekran ilk
//    hatalı alana kayar.
//  • Yarım ilandan çıkarken onay istenir; yükleme sırasında geri tuşu kilitli.
//  • Kayıp eşya fotoğraflarındaki kişisel veriler yüklemeden önce cihazda
//    gizlenir: kimlik / banka kartı / ehliyette yalnızca isim okunur kalır,
//    diğer eşyalarda T.C. no, kart no, IBAN, telefon ve MRZ satırları gizlenir.
// ─────────────────────────────────────────────────────────────────────────────

/// Giriş animasyonlarının ortak eğrisi (ease-out-quart).
const _egri = Cubic(0.25, 1, 0.5, 1);

// ─────────────────────────────────────────────────────────────────────────────
// Sabit Veriler
// ─────────────────────────────────────────────────────────────────────────────

class _CategoryItem {
  final String label;
  final IconData icon;
  final Color color;
  const _CategoryItem(this.label, this.icon, this.color);
}

const List<_CategoryItem> _allCategoryMeta = [
  _CategoryItem('Elektronik',        Icons.devices_rounded,           Color(0xFF6366F1)),
  _CategoryItem('Kitap / Kırtasiye', Icons.menu_book_rounded,         Color(0xFFF59E0B)),
  _CategoryItem('Giyim / Aksesuar',  Icons.checkroom_rounded,         Color(0xFFEC4899)),
  _CategoryItem('Kimlik / Kart',     Icons.credit_card_rounded,       Color(0xFF14B8A6)),
  _CategoryItem('Spor / Outdoor',    Icons.sports_basketball_rounded, Color(0xFF22C55E)),
  _CategoryItem('Ev / Yaşam',        Icons.home_rounded,              Color(0xFF8B5CF6)),
  _CategoryItem('Araç / Gereç',      Icons.build_rounded,             Color(0xFF64748B)),
  _CategoryItem('Anahtar / Kilit',   Icons.key_rounded,               Color(0xFFEF4444)),
  _CategoryItem('Diğer',             Icons.more_horiz_rounded,        Color(0xFF94A3B8)),
];

_CategoryItem _metaFor(String label) =>
    _allCategoryMeta.firstWhere(
      (c) => c.label == label,
      orElse: () => const _CategoryItem('Diğer', Icons.more_horiz_rounded, Color(0xFF94A3B8)),
    );

const List<String> _universities = [
  'Erzurum Teknik Üniversitesi',
  'Atatürk Üniversitesi',
  'Tümü',
];

class _PostTypeData {
  final PostTypeEnum type;
  final String label;
  final String sublabel;
  final IconData icon;
  final List<Color> gradient;
  const _PostTypeData(this.type, this.label, this.sublabel, this.icon, this.gradient);
}

const List<_PostTypeData> _postTypes = [
  _PostTypeData(PostTypeEnum.ikinciEl,  'İkinci El',  'Satılık ürün',     Icons.sell_rounded,               [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
  _PostTypeData(PostTypeEnum.kayipEsya, 'Kayıp Eşya', 'Bulunan / Aranan', Icons.search_rounded,             [Color(0xFFF59E0B), Color(0xFFEF4444)]),
  _PostTypeData(PostTypeEnum.bagis,     'Bağış',       'Ücretsiz ver',     Icons.volunteer_activism_rounded, [Color(0xFF10B981), Color(0xFF0EA5E9)]),
];

const List<Color> _kayipGradient = [Color(0xFFF59E0B), Color(0xFFEF4444)];

// ─────────────────────────────────────────────────────────────────────────────
// Medya
// ─────────────────────────────────────────────────────────────────────────────

enum _MedyaTuru { resim, video }

/// Ekrandaki tek bir medya: yeni seçilmiş dosya ya da düzenlemede gelen URL.
/// (Eskiden 8 ayrı paralel liste vardı; silme/sıralama kolayca bozuluyordu.)
class _MedyaOgesi {
  _MedyaOgesi.yeniResim(File this.dosya)
      : tur = _MedyaTuru.resim, url = null, kapakDosyasi = null, kapakUrl = null;
  _MedyaOgesi.yeniVideo(File this.dosya, File this.kapakDosyasi)
      : tur = _MedyaTuru.video, url = null, kapakUrl = null;
  _MedyaOgesi.mevcutResim(String this.url)
      : tur = _MedyaTuru.resim, dosya = null, kapakDosyasi = null, kapakUrl = null;
  _MedyaOgesi.mevcutVideo(String this.url, this.kapakUrl)
      : tur = _MedyaTuru.video, dosya = null, kapakDosyasi = null;

  final _MedyaTuru tur;
  final File? dosya;
  final File? kapakDosyasi;
  final String? url;
  final String? kapakUrl;

  bool get resim => tur == _MedyaTuru.resim;
  bool get video => tur == _MedyaTuru.video;

  /// Önizleme: fotoğrafın kendisi, videoda kapak görseli.
  String? get onizlemeYolu =>
      resim ? (dosya?.path ?? url) : (kapakDosyasi?.path ?? kapakUrl);
  bool get onizlemeAgdan => resim ? dosya == null : kapakDosyasi == null;
}

typedef _Yukleme = ({double oran, YuklemeAsamasi asama});

/// Bir fotoğrafın kişisel veri gizleme işi. [anahtar] (mod + isim) değişince
/// fotoğraf yeniden işlenir; o sırada önizleme eski sonucu göstermeye devam eder.
class _GizlemeIsi {
  _GizlemeIsi({required this.anahtar, required this.mod, this.onceki});

  final String anahtar;
  final GizlemeModu mod;
  final GizlemeSonucu? onceki;
  late final Future<GizlemeSonucu?> gelecek;
  GizlemeSonucu? sonuc;
  bool bitti = false;
  bool hata  = false;

  /// Önizlemede gösterilen sonuç (yenisi hazır değilse aynı moddaki eskisi).
  GizlemeSonucu? get gorunen => sonuc ?? onceki;
}

/// Fotoğrafın üstündeki gizleme rozeti.
enum _GizlemeRozeti { gizleniyor, gizlendi, kisiselGizlendi, gizlenemedi }

// ═════════════════════════════════════════════════════════════════════════════
//  NewPostScreen
// ═════════════════════════════════════════════════════════════════════════════

class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key, this.editPostId});
  final String? editPostId;

  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen>
    with TickerProviderStateMixin {

  // ── Servisler ─────────────────────────────────────────────────────────────
  final _uploader = PostUploadService.instance;
  final _ocr      = OcrService.instance;
  final _picker   = ImagePicker();
  final _auth     = FirebaseAuth.instance;

  // ── Adım ──────────────────────────────────────────────────────────────────
  int  _step = 0;
  bool _adimDegisiyor = false;
  late final AnimationController _stepAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final CurvedAnimation _stepFade =
      CurvedAnimation(parent: _stepAnim, curve: Curves.easeOut);

  // ── Form Kontrolcüleri ────────────────────────────────────────────────────
  final _konumCtrl    = TextEditingController();
  final _fiyatCtrl    = TextEditingController();
  final _aciklamaCtrl = TextEditingController();
  final _etiketCtrl   = TextEditingController();
  final _sahipCtrl    = TextEditingController();

  late final List<TextEditingController> _metinAlanlari =
      [_konumCtrl, _fiyatCtrl, _aciklamaCtrl, _etiketCtrl, _sahipCtrl];

  // ── Hata olunca ekranın kaydırılacağı bölümler ────────────────────────────
  final _medyaKey     = GlobalKey();
  final _kayipTuruKey = GlobalKey();
  final _sahipKey     = GlobalKey();
  final _konumKey     = GlobalKey();
  final _fiyatKey     = GlobalKey();
  final _aciklamaKey  = GlobalKey();

  // ── Medya ─────────────────────────────────────────────────────────────────
  final List<_MedyaOgesi> _medya = [];
  // keepPage: false — form kaydırmasının PageStorage kaydını sayfa sanmasın.
  final PageController _mediaPager = PageController(keepPage: false);

  // ── Seçimler ──────────────────────────────────────────────────────────────
  PostTypeEnum _postType         = PostTypeEnum.ikinciEl;
  String?      _kayipTuru;
  bool         _kayipTuruKilitli = false;
  String?      _category;
  String?      _subCategory;
  bool         _kategoriOtomatik = false;
  String       _university       = _universities[0];
  String       _condition        = '';
  String       _audience         = 'Herkes';

  // ── Gönderim ──────────────────────────────────────────────────────────────
  bool _isSubmitting = false;
  final _yukleme = ValueNotifier<_Yukleme>((oran: 0, asama: YuklemeAsamasi.medya));

  // ── Düzenleme ─────────────────────────────────────────────────────────────
  bool   _duzenlemeYukleniyor   = false;
  bool   _dokunuldu             = false;
  String _yuklenenSahipAnahtari = '';

  // ── İsim okuma (OCR) ──────────────────────────────────────────────────────
  bool       _ocrCalisiyor = false;
  OcrSonucu? _ocrSonucu;
  String?    _otomatikAd; // OCR'nin (ya da öneriden seçilen) alana yazdığı isim
  final Set<String> _taranmisYollar = {};

  // ── Kişisel veri gizleme (yalnızca kayıp eşya, tamamen cihazda) ───────────
  final Map<String, _GizlemeIsi> _gizleme = {}; // kaynak yol → iş
  bool _gizlemeBekleniyor = false;               // yayında gizlemenin bitmesi bekleniyor

  // ── Konum koordinatları (harita pin ile ayarlandığında dolu, opsiyonel) ────
  double? _konumLat;
  double? _konumLng;
  bool    _gpsLoading = false;

  // ── Doğrulama ─────────────────────────────────────────────────────────────
  // Hatalar ilk denemeden sonra görünür; sonra yazdıkça canlı güncellenir.
  bool    _adim0Denendi  = false;
  bool    _adim2Denendi  = false;
  bool    _kayipTuruHata = false;
  String? _sahipHata;
  String? _konumHata;
  String? _fiyatHata;
  String? _aciklamaHata;

  // ── Reklam ────────────────────────────────────────────────────────────────
  static final _adUnitId = Platform.isIOS
      ? 'ca-app-pub-6471838151370976/3307233929'
      : 'ca-app-pub-6471838151370976/8647190518';
  InterstitialAd? _interstitialAd;

  // ── Türetilmiş durumlar ───────────────────────────────────────────────────
  bool get _isEdit => widget.editPostId != null;
  bool get _kayip  => _postType == PostTypeEnum.kayipEsya;

  /// Bulunan eşyada (ya da türü bilinmeyen eski ilanda) üzerindeki isim sorulur.
  bool get _sahipBolumuGorunur =>
      _kayip && (_kayipTuru == KayipTuru.buldum || (_kayipTuru == null && _isEdit));

  /// İsim okuma yalnızca bulunan eşyanın fotoğraflarında anlamlı.
  bool get _ocrUygun => _kayip && _kayipTuru == KayipTuru.buldum;

  int get _resimSayisi => _medya.where((m) => m.resim).length;
  int get _videoSayisi => _medya.where((m) => m.video).length;
  bool get _dahaEklenebilir =>
      _resimSayisi < IlanKurallari.enFazlaFotograf ||
      _videoSayisi < IlanKurallari.enFazlaVideo;

  List<File> get _yeniResimDosyalari =>
      [for (final m in _medya) if (m.resim && m.dosya != null) m.dosya!];

  GizlemeModu get _gizlemeModu => HassasVeri.mod(
      kayip: _kayip, kategori: _category, altKategori: _subCategory);

  /// Kimlik, banka kartı, ehliyet: fotoğraf bulanık, yalnızca isim okunur.
  bool get _kartGizleniyor => _gizlemeModu == GizlemeModu.tam;

  /// Öğrenci kartı olduğu gibi paylaşılır (yalnızca kimlik/kart no gizlenir).
  bool get _ogrenciKartiSecili =>
      _kayip &&
      _category == HassasVeri.kartKategorisi &&
      _subCategory == HassasVeri.ogrenciKarti;

  Map<String, List<String>> get _categoryMap => AppCategories.forEnum(_postType);
  List<String> get _categoryKeys             => _categoryMap.keys.toList();
  List<String> get _subCategoryList          =>
      _category == null ? const [] : (_categoryMap[_category] ?? const []);

  bool get _degisiklikVar => _isEdit
      ? _dokunuldu
      : _medya.isNotEmpty ||
          _category != null ||
          _metinAlanlari.any((c) => c.text.trim().isNotEmpty);

  String get _konumIpucu => !_kayip
      ? 'Konum yaz (ör: ETÜ Mühendislik Fakültesi)'
      : _kayipTuru == KayipTuru.kaybettim
          ? 'Kaybettiğin yer (ör: ETÜ Kütüphane 3. Kat)'
          : 'Bulduğun yer (ör: ETÜ Kütüphane 3. Kat)';

  String get _aciklamaIpucu => switch (_postType) {
        PostTypeEnum.ikinciEl =>
          'Ürünün durumu, kullanım süresi, varsa kusurları… (ne kadar detaylı, o kadar iyi)',
        PostTypeEnum.bagis =>
          'Eşyanın durumu ve nasıl teslim edeceğin… (ör: kampüste elden teslim)',
        PostTypeEnum.kayipEsya => _kayipTuru == KayipTuru.kaybettim
            ? 'En son nerede gördün? Rengi, markası, ayırt edici özellikleri…'
            : 'Nerede, ne zaman buldun? Şu an nerede duruyor? (ör: güvenliğe teslim ettim)',
      };

  // ══════════════════════════════════════════════════════════════════════════
  //  YAŞAM DÖNGÜSÜ
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    for (final c in _metinAlanlari) {
      c.addListener(_metinDegisti);
    }
    if (_isEdit) {
      _duzenlemeYukleniyor = true;
      _loadEdit();
    }
    _loadInterstitialAd();
  }

  @override
  void dispose() {
    _ocr.iptalEt(); // okuyucu paylaşılıyor; kapatılmaz, yalnızca tarama bırakılır
    HassasGorselGizleyici.instance.temizle();
    for (final c in _metinAlanlari) {
      c.removeListener(_metinDegisti);
      c.dispose();
    }
    _stepFade.dispose();
    _stepAnim.dispose();
    _mediaPager.dispose();
    _yukleme.dispose();
    _interstitialAd?.dispose();
    super.dispose();
  }

  /// Alt bileşenler ekranı bu yolla günceller (setState korumalı bir üyedir).
  void _guncelle(VoidCallback degisiklik) {
    if (mounted) setState(degisiklik);
  }

  /// Formdaki bir seçimi değiştirir ve "kaydedilmemiş değişiklik" diye işaretler.
  void _formuGuncelle(VoidCallback degisiklik) {
    _dokunuldu = true;
    _guncelle(degisiklik);
  }

  void _metinDegisti() {
    if (!_duzenlemeYukleniyor) _dokunuldu = true;
    if (_adim0Denendi || _adim2Denendi) _hatalariGuncelle();
  }

  // ── Reklam ────────────────────────────────────────────────────────────────

  Future<void> _loadInterstitialAd() async {
    await ReklamSdk.hazir();
    if (!mounted) return;
    await InterstitialAd.load(
      adUnitId: _adUnitId,
      request: AdConsentService.instance.buildRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (_) => _interstitialAd = null,
      ),
    );
  }

  /// Geçiş reklamını gösterir; reklam kapanınca (ya da gösterilemezse) biter.
  Future<void> _reklamGoster() async {
    final reklam = _interstitialAd;
    if (reklam == null) return;
    _interstitialAd = null;

    final bitti = Completer<void>();
    void tamamla() {
      if (!bitti.isCompleted) bitti.complete();
    }

    reklam.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        tamamla();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        tamamla();
      },
    );
    try {
      await reklam.show();
    } catch (_) {
      reklam.dispose();
      tamamla();
    }
    await bitti.future.timeout(const Duration(minutes: 2), onTimeout: () {});
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  NAVİGASYON
  // ══════════════════════════════════════════════════════════════════════════

  void _goNext() {
    if (_isSubmitting || _duzenlemeYukleniyor || _adimDegisiyor) return;
    if (_step == 0 && !_adim0Gecerli()) return;
    if (_step == 1 && !_adim1Gecerli()) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    _gizlemeyiGuncelle(); // eşya sahibinin adı değişmiş olabilir
    _animateStep(_step + 1);
  }

  void _oncekiAdim() {
    if (_step == 0 || _isSubmitting || _adimDegisiyor) return;
    FocusScope.of(context).unfocus();
    _animateStep(_step - 1);
  }

  /// Hem başlıktaki geri oku hem sistemin geri tuşu/hareketi buraya gelir.
  Future<void> _geriTusu() async {
    if (_isSubmitting) {
      KampusToast.bilgi(
        'İlanın yükleniyor',
        mesaj: 'Birkaç saniye bekler misin? Bitince seni otomatik yönlendireceğiz.',
      );
      return;
    }
    if (_step > 0) {
      _oncekiAdim();
      return;
    }
    FocusScope.of(context).unfocus();
    if (_degisiklikVar && !await _cikisOnayi()) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _cikisOnayi() async {
    HapticFeedback.mediumImpact();
    final cik = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _CikisOnaySayfasi(duzenleme: _isEdit),
    );
    return cik ?? false;
  }

  void _animateStep(int next) {
    _adimDegisiyor = true;
    _stepAnim.reverse().then((_) {
      if (!mounted) return;
      setState(() => _step = next);
      _stepAnim.forward().whenCompleteOrCancel(() => _adimDegisiyor = false);
    });
  }

  void _gorunureKaydir(GlobalKey anahtar) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = anahtar.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 320),
        curve: _egri,
        alignment: 0.15,
      );
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DOĞRULAMA
  // ══════════════════════════════════════════════════════════════════════════

  bool _adim0Gecerli() {
    if (_resimSayisi == 0) {
      HapticFeedback.mediumImpact();
      KampusToast.uyari(
        'En az bir fotoğraf ekler misin?',
        mesaj: 'İlk fotoğraf ilanının vitrini olur; net bir fotoğraf ilgiyi katlar.',
      );
      _gorunureKaydir(_medyaKey);
      return false;
    }
    if (_kayip && _kayipTuru == null && !_isEdit) {
      HapticFeedback.mediumImpact();
      _guncelle(() => _kayipTuruHata = true);
      KampusToast.uyari(
        'Eşyayı buldun mu, kaybettin mi?',
        mesaj: 'Seçimine göre ilanını doğru kişilere ulaştıracağız.',
      );
      _gorunureKaydir(_kayipTuruKey);
      return false;
    }
    _adim0Denendi = true;
    _hatalariGuncelle();
    if (_sahipHata != null) {
      HapticFeedback.mediumImpact();
      _gorunureKaydir(_sahipKey);
      return false;
    }
    return true;
  }

  bool _adim1Gecerli() {
    if (_category == null) {
      HapticFeedback.mediumImpact();
      KampusToast.uyari(
        'Bir kategori seçer misin?',
        mesaj: 'Doğru kategori, ilanının doğru kişilere görünmesini sağlar.',
      );
      return false;
    }
    if (_kartGizleniyor && _videoSayisi > 0) {
      HapticFeedback.mediumImpact();
      KampusToast.uyari(
        'Kart ilanlarında video paylaşılmaz',
        mesaj: 'Videodaki kişisel bilgileri gizleyemiyoruz. Videoyu kaldırıp fotoğrafla devam edebilirsin.',
        ikon: Icons.videocam_off_rounded,
        aksiyonEtiketi: 'Videoyu Kaldır',
        aksiyon: _videolariKaldir,
      );
      return false;
    }
    return true;
  }

  /// Denenmiş adımların alan hatalarını yeniden hesaplar; değiştiyse çizer.
  /// Hiç hata yoksa true döner.
  bool _hatalariGuncelle() {
    final sahip = _adim0Denendi && _sahipBolumuGorunur
        ? IlanKurallari.sahipAdiHatasi(_sahipCtrl.text)
        : null;
    final konum = _adim2Denendi ? IlanKurallari.konumHatasi(_konumCtrl.text) : null;
    final aciklama =
        _adim2Denendi ? IlanKurallari.aciklamaHatasi(_aciklamaCtrl.text) : null;
    final fiyat = _adim2Denendi && _postType == PostTypeEnum.ikinciEl
        ? IlanKurallari.fiyatHatasi(_fiyatCtrl.text)
        : null;

    if (sahip != _sahipHata ||
        konum != _konumHata ||
        aciklama != _aciklamaHata ||
        fiyat != _fiyatHata) {
      _guncelle(() {
        _sahipHata    = sahip;
        _konumHata    = konum;
        _aciklamaHata = aciklama;
        _fiyatHata    = fiyat;
      });
    }
    return sahip == null && konum == null && aciklama == null && fiyat == null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SEÇİMLER
  // ══════════════════════════════════════════════════════════════════════════

  void _turSec(PostTypeEnum tur) {
    if (_isSubmitting) return;
    if (_isEdit) {
      if (tur != _postType) {
        KampusToast.bilgi(
          'İlan türü değiştirilemez',
          mesaj: 'Yayındaki ilanın türü sabit kalır. Farklı türde bir ilan için yeni ilan oluşturabilirsin.',
        );
      }
      return;
    }
    if (tur == _postType) return;
    HapticFeedback.selectionClick();
    _ocr.iptalEt();
    _formuGuncelle(() {
      _postType         = tur;
      _category         = null;
      _subCategory      = null;
      _kategoriOtomatik = false;
      _ocrCalisiyor     = false;
      _kayipTuruHata    = false;
    });
    _gizlemeyiGuncelle();
    if (_ocrUygun && _ocrSonucu == null) _ocrBaslat();
  }

  void _kayipTuruSec(String tur) {
    if (_isSubmitting) return;
    if (_kayipTuruKilitli) {
      if (tur != _kayipTuru) {
        KampusToast.bilgi(
          'Bu seçim değiştirilemez',
          mesaj: 'Yayındaki ilanın "buldum / kaybettim" bilgisi sabit kalır.',
        );
      }
      return;
    }
    if (tur == _kayipTuru) return;
    HapticFeedback.selectionClick();
    if (tur == KayipTuru.kaybettim) _ocr.iptalEt();
    _formuGuncelle(() {
      _kayipTuru     = tur;
      _kayipTuruHata = false;
      if (tur == KayipTuru.kaybettim) {
        _ocrCalisiyor = false;
        _sahipHata    = null;
      }
    });
    _gizlemeyiGuncelle();
    if (_ocrUygun && _ocrSonucu == null) _ocrBaslat();
  }

  void _kategoriSec(String etiket) {
    HapticFeedback.selectionClick();
    _formuGuncelle(() {
      _category         = _category == etiket ? null : etiket;
      _subCategory      = null;
      _kategoriOtomatik = false;
    });
    _gizlemeyiGuncelle();
  }

  void _altKategoriSec(String alt) {
    HapticFeedback.selectionClick();
    _formuGuncelle(() {
      _subCategory      = _subCategory == alt ? null : alt;
      _kategoriOtomatik = false;
    });
    _gizlemeyiGuncelle();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  MEDYA
  // ══════════════════════════════════════════════════════════════════════════

  void _showMediaPicker() {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _MediaPickerSheet(
        onSelect: _pickMedia,
        resimKalan: IlanKurallari.enFazlaFotograf - _resimSayisi,
        videoKalan: IlanKurallari.enFazlaVideo - _videoSayisi,
      ),
    );
  }

  Future<void> _pickMedia(String type) async {
    Navigator.pop(context);
    try {
      switch (type) {
        case 'photo':
          await _fotografSec();
        case 'camera':
          await _fotografCek();
        default:
          await _videoSec();
      }
    } on PlatformException catch (e) {
      _medyaHatasi(e, kamera: type == 'camera');
    } catch (e) {
      debugPrint('Medya eklenemedi: $e');
      KampusToast.hata('Medya eklenemedi', mesaj: 'Bir aksilik oldu, tekrar dener misin?');
    }
  }

  Future<void> _fotografSec() async {
    final kalan = IlanKurallari.enFazlaFotograf - _resimSayisi;
    if (kalan <= 0) {
      _limitDoldu(video: false);
      return;
    }
    final List<XFile> secilen;
    if (kalan == 1) {
      // pickMultiImage'in sınırı en az 2 olmalı; tek hak kaldıysa tekli seçim.
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: IlanKurallari.fotografKalite,
        maxWidth: IlanKurallari.fotografGenislik.toDouble(),
        maxHeight: IlanKurallari.fotografGenislik.toDouble(),
      );
      secilen = x == null ? const [] : [x];
    } else {
      secilen = await _picker.pickMultiImage(
        imageQuality: IlanKurallari.fotografKalite,
        maxWidth: IlanKurallari.fotografGenislik.toDouble(),
        maxHeight: IlanKurallari.fotografGenislik.toDouble(),
        limit: kalan,
      );
    }
    if (secilen.isEmpty || !mounted) return;

    if (secilen.length > kalan) {
      KampusToast.bilgi(
        'En fazla ${IlanKurallari.enFazlaFotograf} fotoğraf ekleyebilirsin',
        mesaj: 'Seçtiklerinin ilk $kalan tanesini ekledik.',
      );
    }
    _yeniResimleriEkle([for (final x in secilen.take(kalan)) File(x.path)]);
  }

  Future<void> _fotografCek() async {
    if (_resimSayisi >= IlanKurallari.enFazlaFotograf) {
      _limitDoldu(video: false);
      return;
    }
    final x = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: IlanKurallari.fotografKalite,
      maxWidth: IlanKurallari.fotografGenislik.toDouble(),
      maxHeight: IlanKurallari.fotografGenislik.toDouble(),
    );
    if (x == null || !mounted) return;
    _yeniResimleriEkle([File(x.path)]);
  }

  void _yeniResimleriEkle(List<File> dosyalar) {
    final ilkYeni = _medya.length;
    _formuGuncelle(() => _medya.addAll(dosyalar.map(_MedyaOgesi.yeniResim)));
    _sayfayaGit(ilkYeni);
    _gizlemeyiGuncelle();
    if (_ocrUygun) _ocrBaslat();
  }

  Future<void> _videoSec() async {
    if (_kartGizleniyor) {
      KampusToast.bilgi(
        'Kart ilanlarında video eklenemez',
        mesaj: 'Videodaki kişisel bilgileri gizleyemiyoruz; fotoğraf eklemen yeterli.',
        ikon: Icons.videocam_off_rounded,
      );
      return;
    }
    if (_videoSayisi >= IlanKurallari.enFazlaVideo) {
      _limitDoldu(video: true);
      return;
    }
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x == null || !mounted) return;

    final dosya = File(x.path);
    final mb = await dosya.length() / (1024 * 1024);
    if (!mounted) return;
    if (mb > IlanKurallari.enBuyukVideoMb) {
      KampusToast.uyari(
        'Bu video biraz büyük',
        mesaj: 'En fazla ${IlanKurallari.enBuyukVideoMb} MB video ekleyebilirsin. Daha kısa bir video dener misin?',
      );
      return;
    }

    final kapak = await _videoKapagi(x.path);
    if (!mounted) return;
    if (kapak == null) {
      KampusToast.uyari(
        'Videoyu hazırlayamadık',
        mesaj: 'Bu video biçimi desteklenmiyor olabilir. Başka bir video dener misin?',
      );
      return;
    }
    final index = _medya.length;
    _formuGuncelle(() => _medya.add(_MedyaOgesi.yeniVideo(dosya, kapak)));
    _sayfayaGit(index);
  }

  Future<File?> _videoKapagi(String videoYolu) async {
    try {
      final dir  = await getTemporaryDirectory();
      final yol = await VideoThumbnail.thumbnailFile(
        video: videoYolu,
        thumbnailPath: dir.path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 720,
        quality: 75,
      ).timeout(const Duration(seconds: 15));
      return yol == null ? null : File(yol);
    } catch (e) {
      debugPrint('Video kapağı oluşturulamadı: $e');
      return null;
    }
  }

  void _medyaHatasi(PlatformException e, {required bool kamera}) {
    debugPrint('Medya seçici: ${e.code} ${e.message}');
    final izin = e.code.contains('access_denied') || e.code.contains('permission');
    if (izin) {
      KampusToast.uyari(
        kamera ? 'Kameraya erişemedik' : 'Galeriye erişemedik',
        mesaj: 'Ayarlardan ${kamera ? 'kamera' : 'fotoğraf'} iznini açıp tekrar dener misin?',
      );
    } else {
      KampusToast.hata('Medya eklenemedi', mesaj: 'Bir aksilik oldu, tekrar dener misin?');
    }
  }

  void _limitDoldu({required bool video}) {
    KampusToast.bilgi(
      video ? 'Video sınırına ulaştın' : 'Fotoğraf sınırına ulaştın',
      mesaj: video
          ? 'Bir ilana en fazla ${IlanKurallari.enFazlaVideo} video eklenebilir. Yenisi için birini kaldırabilirsin.'
          : 'Bir ilana en fazla ${IlanKurallari.enFazlaFotograf} fotoğraf eklenebilir. Yenisi için birini kaldırabilirsin.',
    );
  }

  void _medyaSil(int index) {
    if (_isSubmitting || index >= _medya.length) return;
    HapticFeedback.selectionClick();
    final silinen = _medya[index];
    _formuGuncelle(() {
      _medya.removeAt(index);
      final yol = silinen.dosya?.path;
      if (yol != null) _taranmisYollar.remove(yol);
      // Yeni fotoğraf kalmadıysa eski "yazı bulamadık" gibi sonuçlar anlamsızlaşır.
      if (_yeniResimDosyalari.isEmpty) {
        _ocr.iptalEt();
        _ocrCalisiyor = false;
        if (_ocrSonucu?.adaylar.isEmpty ?? false) _ocrSonucu = null;
      }
    });
    _gizlemeyiGuncelle();

    KampusToast.goster(
      baslik: silinen.resim ? 'Fotoğraf kaldırıldı' : 'Video kaldırıldı',
      ton: KampusTon.bilgi,
      ikon: Icons.delete_outline_rounded,
      sure: const Duration(seconds: 4),
      aksiyonEtiketi: 'Geri Al',
      aksiyon: () {
        if (!mounted || _isSubmitting) return;
        final dolu = silinen.resim
            ? _resimSayisi >= IlanKurallari.enFazlaFotograf
            : _videoSayisi >= IlanKurallari.enFazlaVideo;
        if (dolu) return;
        final yer = index.clamp(0, _medya.length);
        _formuGuncelle(() => _medya.insert(yer, silinen));
        _sayfayaGit(yer);
        _gizlemeyiGuncelle();
      },
    );
  }

  void _videolariKaldir() {
    if (!mounted || _isSubmitting || _videoSayisi == 0) return;
    HapticFeedback.selectionClick();
    final adet = _videoSayisi;
    _formuGuncelle(() => _medya.removeWhere((m) => m.video));
    KampusToast.basari(
      adet > 1 ? 'Videolar kaldırıldı' : 'Video kaldırıldı',
      mesaj: 'Fotoğraflarla devam edebilirsin.',
    );
  }

  void _sayfayaGit(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_mediaPager.hasClients) return;
      final azHareket = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (azHareket) {
        _mediaPager.jumpToPage(index);
      } else {
        _mediaPager.animateToPage(index,
            duration: const Duration(milliseconds: 320), curve: _egri);
      }
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  İSİM OKUMA (OCR) — ekranı asla kilitlemez
  // ══════════════════════════════════════════════════════════════════════════

  /// Henüz taranmamış yeni fotoğraflarda isim arar. [hepsi] true ise
  /// ("Tekrar Dene") tüm yeni fotoğraflar baştan taranır.
  Future<void> _ocrBaslat({bool hepsi = false}) async {
    if (!_ocrUygun) return;
    if (hepsi) _taranmisYollar.clear();
    final hedef = [
      for (final f in _yeniResimDosyalari)
        if (!_taranmisYollar.contains(f.path)) f,
    ];
    if (hedef.isEmpty) return;

    _guncelle(() => _ocrCalisiyor = true);
    final sonuc = await _ocr.isimAra(hedef);
    // Daha yeni bir tarama başladıysa bu sonuç sessizce bırakılır.
    if (!mounted || sonuc.durum == OcrDurumu.iptal) return;
    _taranmisYollar.addAll(hedef.take(3).map((f) => f.path));
    _ocrSonucuIsle(sonuc);
  }

  void _ocrSonucuIsle(OcrSonucu sonuc) {
    final yazilan     = Turkce.sadelestir(_sahipCtrl.text);
    final elleYazildi = yazilan.isNotEmpty && yazilan != _otomatikAd;

    // İsim çıksın çıkmasın, fotoğraf bir karta benziyorsa kategoriyi öner.
    _kartKategorisiniOner(sonuc);

    // Yeni fotoğrafta isim çıkmadıysa önceki olumlu sonucu ya da yazılanı ezme.
    final oncekiOlumlu = _ocrSonucu?.adaylar.isNotEmpty ?? false;
    if (sonuc.adaylar.isEmpty && (oncekiOlumlu || yazilan.isNotEmpty)) {
      _guncelle(() => _ocrCalisiyor = false);
      _gizlemeyiGuncelle();
      return;
    }

    final kesin = sonuc.kesinIsim;
    var dolduruldu = false;
    if (kesin != null && !elleYazildi) {
      _otomatikAd = kesin.isim;
      _sahipCtrl.value = TextEditingValue(
        text: kesin.isim,
        selection: TextSelection.collapsed(offset: kesin.isim.length),
      );
      dolduruldu = true;
      HapticFeedback.lightImpact();
    }
    _guncelle(() {
      _ocrCalisiyor = false;
      _ocrSonucu    = sonuc;
    });
    _gizlemeyiGuncelle(); // isim ve kategori değişmiş olabilir

    // Kullanıcı sonraki adımlara geçtiyse sonucu küçük bir bildirimle söyle.
    if (_step != 0 && !elleYazildi) {
      if (dolduruldu) {
        KampusToast.sihir(
          'İsmi fotoğraftan okuduk',
          mesaj: '"${kesin!.isim}" olarak ekledik. Yanlışsa ilk adımdan düzeltebilirsin.',
        );
      } else if (sonuc.adaylar.isNotEmpty) {
        KampusToast.sihir(
          'Fotoğrafta bir isim olabilir',
          mesaj: 'İlk adımdaki "Eşya Sahibi" bölümünden bakabilirsin.',
        );
      }
    }
  }

  /// Fotoğraf bir karta benziyorsa ve kategori seçilmemişse onu önerir.
  /// Öğrenci kartı → "Öğrenci Kartı" (fotoğraf olduğu gibi kalır);
  /// kimlik, banka kartı, ehliyet → bilgiler gizlenir.
  void _kartKategorisiniOner(OcrSonucu sonuc) {
    if (_category != null || !_kayip) return;
    final tur = sonuc.kart ??
        switch (sonuc.kesinIsim?.kaynak) {
          IsimKaynagi.kimlikKarti || IsimKaynagi.mrz => KartTuru.kimlik,
          IsimKaynagi.ehliyet                        => KartTuru.ehliyet,
          _                                          => null,
        };
    final altlar = _categoryMap[HassasVeri.kartKategorisi];
    if (tur == null || altlar == null) return;
    final alt = HassasVeri.altKategori(tur);
    _category         = HassasVeri.kartKategorisi;
    _subCategory      = altlar.contains(alt) ? alt : null;
    _kategoriOtomatik = true;
  }

  String get _otomatikKategoriMesaji {
    final ne = switch (_subCategory) {
      'Öğrenci Kartı'     => 'bir öğrenci kartı',
      'Banka Kartı'       => 'bir banka kartı',
      'Kimlik / Pasaport' => 'bir kimlik',
      'Ehliyet'           => 'bir ehliyet',
      _                   => 'bir kimlik/kart',
    };
    return 'Fotoğrafta $ne gördük. Farklıysa değiştirmen yeterli.';
  }

  void _adayiSec(IsimAdayi aday) {
    HapticFeedback.selectionClick();
    _otomatikAd = aday.isim;
    _sahipCtrl.value = TextEditingValue(
      text: aday.isim,
      selection: TextSelection.collapsed(offset: aday.isim.length),
    );
    _formuGuncelle(() {});
  }

  void _otomatikAdiGeriAl() {
    HapticFeedback.selectionClick();
    _sahipCtrl.clear();
    _formuGuncelle(() => _otomatikAd = null);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  KİŞİSEL VERİ GİZLEME — yüklemeden önce, cihazda, ücretsiz
  // ══════════════════════════════════════════════════════════════════════════

  String _gizlemeAnahtari(GizlemeModu mod) => mod == GizlemeModu.tam
      ? 'tam|${_sahipBolumuGorunur ? Turkce.aramaAnahtari(_sahipCtrl.text) : ''}'
      : mod.name;

  /// Fotoğraflara güncel seçimlere göre gizleme uygular. Seçimler değiştikçe
  /// çağrılır; aynı iş tekrarlanmaz, işler arka planda sırayla yürür.
  void _gizlemeyiGuncelle() {
    final mod      = _gizlemeModu;
    final dosyalar = _yeniResimDosyalari;
    final yollar   = {for (final f in dosyalar) f.path};
    final oncekiAdet = _gizleme.length;
    _gizleme.removeWhere((yol, _) => !yollar.contains(yol));

    if (mod == GizlemeModu.yok) {
      if (oncekiAdet > 0) _guncelle(_gizleme.clear);
      return;
    }

    final anahtar = _gizlemeAnahtari(mod);
    final isim = mod == GizlemeModu.tam && _sahipBolumuGorunur ? _sahipCtrl.text : null;
    var degisti = _gizleme.length != oncekiAdet;

    for (final f in dosyalar) {
      final eski = _gizleme[f.path];
      if (eski?.anahtar == anahtar) continue;
      final is_ = _GizlemeIsi(
        anahtar: anahtar,
        mod: mod,
        onceki: eski != null && eski.mod == mod ? eski.gorunen : null,
      );
      _gizleme[f.path] = is_;
      degisti = true;
      bool guncel() => mounted && identical(_gizleme[f.path], is_);
      is_.gelecek = HassasGorselGizleyici.instance
          .isle(f, mod: mod, isim: isim, gerekli: guncel)
          .then<GizlemeSonucu?>(
            (sonuc) => is_.sonuc = sonuc,
            onError: (Object e) {
              debugPrint('Fotoğraf gizlenemedi: $e');
              is_.hata = true;
              return null;
            },
          )
          .whenComplete(() {
            is_.bitti = true;
            if (guncel()) _guncelle(() {});
          });
    }
    if (degisti) _guncelle(() {});
  }

  /// Başarısız gizleme işlerini yeniden başlatır.
  void _gizlemeyiYenidenDene() {
    if (!mounted || _isSubmitting) return;
    _gizleme.removeWhere((_, i) => i.bitti && i.sonuc == null);
    _gizlemeyiGuncelle();
  }

  /// Yayından önce gizleme işlerinin bitmesini bekler. Kart ilanında bir
  /// fotoğraf gizlenemediyse yayını durdurur: bilgisi açık fotoğraf asla yüklenmez.
  Future<bool> _gizlemeyiTamamla() async {
    _gizlemeyiGuncelle();
    final mod = _gizlemeModu;
    if (mod == GizlemeModu.yok || _gizleme.isEmpty) return true;

    final isler = _gizleme.values.toList();
    if (isler.any((i) => !i.bitti)) {
      _guncelle(() => _gizlemeBekleniyor = true);
      try {
        await Future.wait(isler.map((i) => i.gelecek))
            .timeout(Duration(seconds: mod == GizlemeModu.tam ? 40 : 15));
      } on TimeoutException {
        debugPrint('Fotoğraf gizleme zaman aşımına uğradı');
      } finally {
        _guncelle(() => _gizlemeBekleniyor = false);
      }
      if (!mounted) return false;
    }

    // Güvenlik modunda (ör. cüzdan) yetişmeyen fotoğraf olduğu gibi yüklenir.
    if (mod != GizlemeModu.tam || isler.every((i) => i.sonuc != null)) return true;

    HapticFeedback.heavyImpact();
    final suruyor = isler.any((i) => !i.bitti);
    KampusToast.uyari(
      suruyor ? 'Kart bilgilerini gizlemek uzun sürdü' : 'Bir fotoğrafı gizleyemedik',
      mesaj: suruyor
          ? 'Fotoğraflar hâlâ hazırlanıyor. Birkaç saniye sonra tekrar dener misin?'
          : 'Güvenliğin için kart bilgisi görünebilecek fotoğrafı yayınlamadık. Tekrar deneyebilir ya da fotoğrafı yeniden ekleyebilirsin.',
      ikon: Icons.shield_outlined,
      aksiyonEtiketi: 'Tekrar Dene',
      aksiyon: suruyor ? _submit : _gizlemeyiYenidenDene,
    );
    return false;
  }

  /// Yüklenecek dosya: gizlenmiş hâli varsa o, yoksa orijinali.
  File _yayinDosyasi(_MedyaOgesi m) {
    final sonuc = _gizleme[m.dosya!.path]?.sonuc;
    return sonuc != null && sonuc.degisti ? sonuc.dosya : m.dosya!;
  }

  /// Önizlemede gösterilecek yol ve rozet: ilanda nasıl görünecekse öyle.
  ({String? yol, _GizlemeRozeti? rozet}) _gizlemeGorunumu(_MedyaOgesi m) {
    final kaynak = m.dosya?.path;
    final is_ = kaynak == null || !m.resim ? null : _gizleme[kaynak];
    if (is_ == null) return (yol: null, rozet: null);
    final sonuc = is_.gorunen;
    final yol = sonuc != null && sonuc.degisti ? sonuc.dosya.path : null;
    final tam = is_.mod == GizlemeModu.tam;
    if (!is_.bitti) return (yol: yol, rozet: tam ? _GizlemeRozeti.gizleniyor : null);
    if (is_.hata && tam) return (yol: yol, rozet: _GizlemeRozeti.gizlenemedi);
    if (yol == null) return (yol: null, rozet: null);
    return (yol: yol, rozet: tam ? _GizlemeRozeti.gizlendi : _GizlemeRozeti.kisiselGizlendi);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SUBMIT
  // ══════════════════════════════════════════════════════════════════════════

  IlanVerisi _ilanVerisi() {
    final ikinciEl = _postType == PostTypeEnum.ikinciEl;
    return IlanVerisi(
      paylasimTuru   : PostType.fromEnum(_postType),
      kategori       : _category ?? '',
      altKategori    : _subCategory ?? '',
      konum          : Turkce.sadelestir(_konumCtrl.text),
      konumLat       : _konumLat,
      konumLng       : _konumLng,
      fiyat          : ikinciEl ? IlanKurallari.fiyatSayi(_fiyatCtrl.text) : null,
      aciklama       : _aciklamaCtrl.text.trim(),
      esyaDurumu     : ikinciEl ? _condition : '',
      hedefKitle     : _audience,
      universite     : _university,
      etiketler      : IlanKurallari.etiketleriAyikla(_etiketCtrl.text),
      kayipEsyaSahibi: _sahipBolumuGorunur ? Turkce.isimFormatla(_sahipCtrl.text) : '',
      kayipTuru      : _kayip ? _kayipTuru : null,
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting || _duzenlemeYukleniyor) return;
    FocusScope.of(context).unfocus();

    // Önceki adımlar (geri dönülüp değiştirilmiş olabilir)
    if (!_adim0Gecerli()) {
      if (_step != 0) _animateStep(0);
      return;
    }
    if (!_adim1Gecerli()) {
      if (_step != 1) _animateStep(1);
      return;
    }

    _adim2Denendi = true;
    if (!_hatalariGuncelle()) {
      HapticFeedback.mediumImpact();
      KampusToast.uyari(
        'Birkaç alan eksik kaldı',
        mesaj: 'İşaretli alanlara bir göz atar mısın?',
      );
      _gorunureKaydir(_konumHata != null
          ? _konumKey
          : _fiyatHata != null
              ? _fiyatKey
              : _aciklamaKey);
      return;
    }

    _ocr.iptalEt();
    final veri       = _ilanVerisi();
    final duzenleme  = _isEdit;
    final tur        = _postType;
    final ilanSahibi = _auth.currentUser?.uid ?? '';

    HapticFeedback.lightImpact();
    _yukleme.value = (oran: 0, asama: YuklemeAsamasi.medya);
    setState(() {
      _isSubmitting = true;
      _ocrCalisiyor = false;
    });

    // Kişisel bilgiler gizlenmeden hiçbir fotoğraf yüklenmez.
    if (!await _gizlemeyiTamamla()) {
      if (mounted) setState(() => _isSubmitting = false);
      return;
    }
    if (!mounted) return;

    final resimler = [
      for (final m in _medya)
        if (m.resim)
          m.dosya != null ? ResimGirdisi.dosya(_yayinDosyasi(m)) : ResimGirdisi.url(m.url!),
    ];
    final videolar = [
      for (final m in _medya)
        if (m.video)
          m.dosya != null
              ? VideoGirdisi.dosya(m.dosya!, m.kapakDosyasi!)
              : VideoGirdisi.url(m.url!, m.kapakUrl),
    ];

    void ilerleme(double oran, YuklemeAsamasi asama) {
      if (!mounted) return;
      // %1'lik adımlar: her bayt olayında yeniden çizim yapılmaz.
      _yukleme.value = (oran: (oran * 100).floorToDouble() / 100, asama: asama);
    }

    try {
      final YayinSonucu sonuc;
      Future<KayipEsyaSonucu>? kayipIsi;

      if (duzenleme) {
        sonuc = await _uploader.updatePost(
          postId: widget.editPostId!,
          veri: veri,
          resimler: resimler,
          videolar: videolar,
          onIlerleme: ilerleme,
        );
        PostCacheService.instance.ilanDegisti(sonuc.postId);
        // İsim sonradan eklendi ya da değişti → yalnızca sahibine haber ver.
        final anahtar = Turkce.aramaAnahtari(veri.kayipEsyaSahibi);
        if (veri.kayipEsya &&
            veri.kayipTuru != KayipTuru.kaybettim &&
            anahtar.contains(' ') &&
            anahtar != _yuklenenSahipAnahtari) {
          kayipIsi = KayipEsyaService.instance.ilanYayinlandi(
            postId       : sonuc.postId,
            ilanSahibiUid: ilanSahibi,
            kayipTuru    : veri.kayipTuru,
            aciklama     : veri.aciklama,
            sahipAdi     : veri.kayipEsyaSahibi,
            kapakResmiUrl: sonuc.kapakResmi,
            tesekkurEt   : false,
          );
        }
      } else {
        sonuc = await _uploader.publishPost(
          veri: veri,
          resimler: resimler,
          videolar: videolar,
          onIlerleme: ilerleme,
        );
        if (veri.kayipEsya) {
          kayipIsi = KayipEsyaService.instance.ilanYayinlandi(
            postId       : sonuc.postId,
            ilanSahibiUid: ilanSahibi,
            kayipTuru    : veri.kayipTuru,
            aciklama     : veri.aciklama,
            sahipAdi     : veri.kayipEsyaSahibi,
            kapakResmiUrl: sonuc.kapakResmi,
          );
        }
      }

      // Eşleşme sonucunu en fazla 3 sn bekle ki tek bir bildirimde söyleyelim;
      // daha geç gelirse ayrı bir bildirimle haber veririz.
      final kayipBekle = kayipIsi == null
          ? Future<KayipEsyaSonucu?>.value()
          : Future.any<KayipEsyaSonucu?>([
              kayipIsi,
              Future<KayipEsyaSonucu?>.delayed(const Duration(seconds: 3)),
            ]);

      await _reklamGoster();
      final kayipSonucu = await kayipBekle;
      if (kayipIsi != null && kayipSonucu == null) {
        unawaited(kayipIsi.then(_gecGelenKayipSonucu));
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
      _basariBildirimi(duzenleme: duzenleme, tur: tur, veri: veri, kayip: kayipSonucu);
    } catch (e) {
      final hata = PostYuklemeHatasi.from(e);
      debugPrint('İlan kaydedilemedi: $hata');
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      HapticFeedback.heavyImpact();
      KampusToast.hata(hata.baslik, mesaj: hata.mesaj, aksiyonEtiketi: 'Tekrar Dene', aksiyon: _submit);
    }
  }

  static void _gecGelenKayipSonucu(KayipEsyaSonucu sonuc) {
    if (!sonuc.sahibineHaberVerildi) return;
    KampusToast.sihir(
      'Eşyanın sahibini bulduk!',
      mesaj: 'Üzerindeki isimle eşleşen kullanıcıya haber verdik. Teşekkürler.',
    );
  }

  static void _basariBildirimi({
    required bool duzenleme,
    required PostTypeEnum tur,
    required IlanVerisi veri,
    required KayipEsyaSonucu? kayip,
  }) {
    final sahibineHaber = kayip?.sahibineHaberVerildi ?? false;
    if (duzenleme) {
      if (sahibineHaber) {
        KampusToast.sihir(
          'Kaydedildi, sahibine haber verdik',
          mesaj: 'Eklediğin isimle eşleşen kullanıcıya bildirim gönderdik.',
        );
      } else {
        KampusToast.basari('Değişikliklerin kaydedildi', mesaj: 'İlanın güncel hâliyle yayında.');
      }
      return;
    }
    switch (tur) {
      case PostTypeEnum.ikinciEl:
        KampusToast.basari(
          'İlanın yayında!',
          mesaj: 'Alıcılar sana mesajla ulaşabilecek. Bildirimlerini açık tutmayı unutma.',
        );
      case PostTypeEnum.bagis:
        KampusToast.basari(
          'Bağış ilanın yayında',
          mesaj: 'İyiliğin için teşekkürler! İhtiyacı olan biri sana mesaj atabilir.',
        );
      case PostTypeEnum.kayipEsya:
        if (veri.kayipTuru == KayipTuru.kaybettim) {
          KampusToast.basari(
            'İlanın yayında',
            mesaj: 'Geçmiş olsun! Eşyanı gören ya da bulan biri sana hemen mesaj atabilir.',
          );
        } else if (sahibineHaber) {
          KampusToast.sihir(
            'Eşyanın sahibine haber verdik',
            mesaj: 'Üzerindeki isimle eşleşen bir kullanıcı bulduk. Eşyayı sahibine ulaştırdığın için teşekkürler.',
          );
        } else {
          KampusToast.basari(
            'İlanın yayında!',
            mesaj: 'Bulduğun eşyayı paylaştığın için teşekkürler. Sahibi gördüğünde sana mesaj atabilecek.',
          );
        }
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DÜZENLEME
  // ══════════════════════════════════════════════════════════════════════════

  static String _metin(Object? deger) => deger == null ? '' : deger.toString().trim();

  static List<String> _liste(Object? deger) => deger is List
      ? [for (final e in deger) if (e != null && e.toString().isNotEmpty) e.toString()]
      : const [];

  Future<void> _loadEdit() async {
    Map<String, dynamic>? veri;
    try {
      veri = await _uploader.fetchPostForEdit(widget.editPostId!);
    } catch (e) {
      debugPrint('Düzenlenecek ilan alınamadı: $e');
    }
    if (!mounted) return;

    final data = veri;
    if (data == null) {
      KampusToast.hata(
        'İlan açılamadı',
        mesaj: 'Silinmiş olabilir ya da bağlantın kopmuş olabilir. Birazdan tekrar dener misin?',
      );
      Navigator.of(context).pop();
      return;
    }
    if (data['userId'] != _auth.currentUser?.uid) {
      KampusToast.uyari('Bu ilan sana ait değil', mesaj: 'Yalnızca kendi ilanlarını düzenleyebilirsin.');
      Navigator.of(context).pop();
      return;
    }

    final imgs   = _liste(data['resimler']);
    final vids   = _liste(data['videolar']);
    final thumbs = _liste(data['video_resim']);
    final fiyat  = IlanKurallari.kayitliFiyatiOku(_metin(data['fiyat']));
    final kayipTuru  = _metin(data['kayipTuru']);
    final universite = _metin(data['universite']);
    final hedefKitle = _metin(data['hedefKitle']);

    setState(() {
      _postType = PostType.toEnum(_metin(data['paylasimTuru']));
      if (kayipTuru == KayipTuru.buldum || kayipTuru == KayipTuru.kaybettim) {
        _kayipTuru        = kayipTuru;
        _kayipTuruKilitli = true;
      }
      _category    = _metin(data['kategori']).isEmpty ? null : _metin(data['kategori']);
      _subCategory = _metin(data['altKategori']).isEmpty ? null : _metin(data['altKategori']);
      _university  = universite.isEmpty ? _universities[0] : universite;
      _audience    = hedefKitle.isEmpty ? 'Herkes' : hedefKitle;
      _condition   = _metin(data['esyaDurumu']);
      _konumLat    = (data['konumLat'] as num?)?.toDouble();
      _konumLng    = (data['konumLng'] as num?)?.toDouble();

      _konumCtrl.text    = _metin(data['konum']);
      _fiyatCtrl.text    = fiyat == null ? '' : BinlikAyiriciFormatter.bicimle('$fiyat');
      _aciklamaCtrl.text = _metin(data['aciklama']);
      _etiketCtrl.text   = _liste(data['etiketler']).join(', ');
      _sahipCtrl.text    = _metin(data['kayipEsyaSahibi']);
      _yuklenenSahipAnahtari = Turkce.aramaAnahtari(_sahipCtrl.text);

      _medya
        ..addAll(imgs.map(_MedyaOgesi.mevcutResim))
        ..addAll([
          for (var i = 0; i < vids.length; i++)
            _MedyaOgesi.mevcutVideo(vids[i], i < thumbs.length ? thumbs[i] : null),
        ]);
      _duzenlemeYukleniyor = false;
    });
    // Yükleme sırasında alanlara yazılan metinler "değişiklik" sayılmaz.
    _dokunuldu = false;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  KONUM
  // ══════════════════════════════════════════════════════════════════════════

  // GPS ile sadece koordinat al — konum metin alanına YAZMA
  Future<void> _getGpsPin() async {
    if (_gpsLoading) return;
    _guncelle(() => _gpsLoading = true);
    HapticFeedback.lightImpact();
    final result = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;

    if (result == null || !result.hasCoordinates) {
      _guncelle(() => _gpsLoading = false);
      final servisAcik = await LocationService.instance.isServiceEnabled();
      final kaliciRed  = await LocationService.instance.isPermissionDeniedForever();
      KampusToast.uyari(
        'Konumunu alamadık',
        mesaj: !servisAcik
            ? 'Telefonunun konum servisini açıp tekrar dener misin?'
            : kaliciRed
                ? 'Ayarlardan uygulamaya konum izni verip tekrar dener misin?'
                : 'Biraz sonra tekrar deneyebilir ya da haritadan seçebilirsin.',
      );
      return;
    }
    _formuGuncelle(() {
      _gpsLoading = false;
      _konumLat   = result.lat;
      _konumLng   = result.lng;
    });
    HapticFeedback.mediumImpact();
  }

  // Harita ekranını aç — kullanıcı haritada pin seçer — metin alanına YAZMA
  Future<void> _openMapPicker() async {
    FocusScope.of(context).unfocus();
    final initial = (_konumLat != null && _konumLng != null)
        ? LatLng(_konumLat!, _konumLng!)
        : null;
    final result = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initialPosition: initial,
          isKayipEsya: _kayip,
        ),
      ),
    );
    if (result == null || !mounted) return;
    _formuGuncelle(() {
      _konumLat = result.latitude;
      _konumLng = result.longitude;
    });
    HapticFeedback.mediumImpact();
  }

  void _konumuTemizle() {
    HapticFeedback.selectionClick();
    _formuGuncelle(() {
      _konumLat = null;
      _konumLng = null;
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _geriTusu();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Başlık koyu lacivert: durum çubuğu simgeleri açık renk olmalı.
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F6FA),
          body: Column(
            children: [
              RepaintBoundary(child: _buildHeader()),
              if (_isSubmitting) _buildProgressBar(),
              Expanded(
                child: _duzenlemeYukleniyor
                    ? const _GecikmeliGoster(
                        gecikme: Duration(milliseconds: 300),
                        child: _DuzenlemeYukleniyor(),
                      )
                    : AbsorbPointer(
                        absorbing: _isSubmitting,
                        child: AnimatedOpacity(
                          opacity: _isSubmitting ? 0.6 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: FadeTransition(
                            opacity: _stepFade,
                            child: _buildCurrentStep(),
                          ),
                        ),
                      ),
              ),
              RepaintBoundary(child: _BottomBar(state: this)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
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
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 16),
          child: Row(
            children: [
              IconButton(
                tooltip: _step > 0 ? 'Önceki adım' : 'Kapat',
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white70, size: 20),
                onPressed: _geriTusu,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isEdit ? 'İlanı Düzenle' : 'Yeni İlan',
                      style: const TextStyle(
                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.5,
                      ),
                    ),
                    Text(
                      const ['Medya & Tür Seç', 'Kategori Seç', 'Detayları Gir'][_step],
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Adım ${_step + 1} / 3',
                child: Row(
                  children: List.generate(3, (i) {
                    final active = i == _step;
                    final done   = i < _step;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: _egri,
                      margin: const EdgeInsets.only(left: 6),
                      width:  active ? 28 : 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: done
                            ? const Color(0xFF6EE7B7)
                            : active ? Colors.white : Colors.white24,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: done ? const Icon(Icons.check, size: 7, color: Color(0xFF064E3B)) : null,
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    return ValueListenableBuilder<_Yukleme>(
      valueListenable: _yukleme,
      builder: (_, y, _) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: y.oran),
        duration: const Duration(milliseconds: 250),
        builder: (_, v, _) => LinearProgressIndicator(
          value: v,
          backgroundColor: Colors.transparent,
          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
          minHeight: 2,
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    return switch (_step) {
      0 => _Step0(state: this),
      1 => _Step1(state: this),
      _ => _Step2(state: this),
    };
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _BottomBar — bağımsız widget; ilerleme yalnızca etiketi yeniden çizer
// ─────────────────────────────────────────────────────────────────────────────
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.state});
  final _NewPostScreenState state;

  String _etiket(_Yukleme y, bool isLast) {
    if (state._duzenlemeYukleniyor) return 'Yükleniyor…';
    if (state._isSubmitting) {
      if (state._gizlemeBekleniyor) return 'Bilgiler gizleniyor…';
      if (y.asama == YuklemeAsamasi.medya && y.oran < 1) {
        return 'Yükleniyor %${(y.oran * 100).round()}';
      }
      return state._isEdit ? 'Kaydediliyor…' : 'Yayınlanıyor…';
    }
    if (!isLast) return 'Devam Et';
    return state._isEdit ? 'Değişiklikleri Kaydet' : 'İlanı Yayınla';
  }

  @override
  Widget build(BuildContext context) {
    // MediaQuery.paddingOf → sadece safe-area değişince rebuild olur,
    // klavye açılınca (viewInsets değişimi) bu widget'ı tetiklemez.
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final isLast    = state._step == 2;
    final mesgul    = state._isSubmitting || state._duzenlemeYukleniyor;

    return Container(
      color: const Color(0xFFF4F6FA),
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPad + 16),
      child: Row(
        children: [
          if (state._step > 0) ...[
            Semantics(
              button: true,
              label: 'Önceki adım',
              child: _Basilabilir(
                onTap: mesgul ? null : state._oncekiAdim,
                child: Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                  ),
                  child: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: Color(0xFF475569)),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: _Basilabilir(
              onTap: mesgul ? null : (isLast ? state._submit : state._goNext),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 52,
                decoration: BoxDecoration(
                  gradient: mesgul
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight),
                  color: mesgul ? const Color(0xFFE2E8F0) : null,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: mesgul
                      ? null
                      : [
                          BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                              blurRadius: 16,
                              offset: const Offset(0, 6)),
                        ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (mesgul)
                      const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: Color(0xFF6366F1), strokeWidth: 2.5))
                    else
                      Icon(
                          isLast
                              ? (state._isEdit ? Icons.check_rounded : Icons.send_rounded)
                              : Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 20),
                    const SizedBox(width: 10),
                    ValueListenableBuilder<_Yukleme>(
                      valueListenable: state._yukleme,
                      builder: (_, y, _) => Text(
                        _etiket(y, isLast),
                        style: TextStyle(
                          color: mesgul ? const Color(0xFF64748B) : Colors.white,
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
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  ADIM 0
// ═════════════════════════════════════════════════════════════════════════════

class _Step0 extends StatelessWidget {
  const _Step0({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    const fotografIpucuAnahtari = 'ipucu_ilan_fotograf';
    final fotografIpucu = s._medya.isEmpty &&
        !s._isEdit &&
        KapatilanIpuclari.durum(fotografIpucuAnahtari) != true;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MediaStage(key: s._medyaKey, state: s),
          if (fotografIpucu) ...[
            const SizedBox(height: 12),
            KampusIpucu(
              hatirlaAnahtari: fotografIpucuAnahtari,
              ton: KampusTon.ipucu,
              ikon: Icons.photo_camera_rounded,
              parlaklik: Brightness.light,
              yogun: true,
              baslik: 'Net bir fotoğraf her şeyi değiştirir',
              mesaj: 'Aydınlık bir yerde, eşyanın tamamı görünecek şekilde çek. İlk fotoğraf ilanının vitrini olur.',
              onKapat: () => s._guncelle(() {}),
            ),
          ],
          const SizedBox(height: 24),
          const Row(children: [
            Text('İlan Türü', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
            SizedBox(width: 8),
            Text('Birini seç', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
          ]),
          const SizedBox(height: 14),
          if (s._isEdit) ...[
            const KampusIpucu(
              ton: KampusTon.bilgi,
              ikon: Icons.lock_outline_rounded,
              parlaklik: Brightness.light,
              yogun: true,
              baslik: 'İlan türü sabit kalır',
              mesaj: 'Fotoğrafları, kategoriyi ve tüm detayları güncelleyebilirsin.',
            ),
            const SizedBox(height: 12),
          ],
          ..._postTypes.map((pt) => _TypeCard(pt: pt, state: s)),
          if (s._kayip) ...[
            const SizedBox(height: 10),
            _KayipTuruSection(key: s._kayipTuruKey, state: s),
          ],
          if (s._sahipBolumuGorunur) ...[
            const SizedBox(height: 14),
            _OwnerSection(key: s._sahipKey, state: s),
          ],
          if (s._kayip && s._kayipTuru == KayipTuru.kaybettim) ...[
            const SizedBox(height: 14),
            const KampusIpucu(
              key: ValueKey('ipucu_kaybettim'),
              ton: KampusTon.ipucu,
              ikon: Icons.favorite_rounded,
              parlaklik: Brightness.light,
              baslik: 'Geçmiş olsun',
              mesaj: 'Eşyanın fotoğrafı yoksa benzer bir fotoğraf ekleyebilirsin. Detaylı açıklama, bulan kişinin seni hemen tanımasını sağlar.',
            ),
          ],
          if (s._postType == PostTypeEnum.ikinciEl) ...[
            const SizedBox(height: 20),
            _ConditionSection(state: s),
          ],
          if (s._postType == PostTypeEnum.bagis) ...[
            const SizedBox(height: 10),
            const KampusIpucu(
              key: ValueKey('ipucu_bagis'),
              ton: KampusTon.basari,
              ikon: Icons.volunteer_activism_rounded,
              parlaklik: Brightness.light,
              baslik: 'Ne güzel bir iyilik',
              mesaj: 'Bağış ilanları ücretsizdir. Eşyan, ihtiyacı olan bir öğrenciye ulaşacak.',
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ─ Medya Sahnesi ─────────────────────────────────────────────────────────────
class _MediaStage extends StatefulWidget {
  const _MediaStage({super.key, required this.state});
  final _NewPostScreenState state;

  @override
  State<_MediaStage> createState() => _MediaStageState();
}

// Sayfa göstergesi kendi state'ini yönetir; üst widget gereksiz yere çizilmez.
class _MediaStageState extends State<_MediaStage> {
  int _localPage = 0;

  @override
  void initState() {
    super.initState();
    widget.state._mediaPager.addListener(_onPageChanged);
    // Adımlar arasında dönüldüğünde sayfa geri yüklenmiş olabilir.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPageChanged());
  }

  @override
  void dispose() {
    widget.state._mediaPager.removeListener(_onPageChanged);
    super.dispose();
  }

  void _onPageChanged() {
    final pager = widget.state._mediaPager;
    if (!mounted || !pager.hasClients) return;
    final page = pager.page?.round() ?? 0;
    if (page != _localPage) setState(() => _localPage = page);
  }

  @override
  Widget build(BuildContext context) {
    final s      = widget.state;
    final medya  = s._medya;
    final adet   = medya.length;
    final aktif  = adet == 0 ? 0 : _localPage.clamp(0, adet - 1);
    final kapak  = medya.indexWhere((m) => m.resim);
    final silebilir = !s._isSubmitting;

    return RepaintBoundary(
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x261E1B4B), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              adet == 0
                  ? _EmptyStage(onTap: s._showMediaPicker)
                  : PageView.builder(
                      controller: s._mediaPager,
                      itemCount: adet,
                      itemBuilder: (_, i) {
                        final gizleme = s._gizlemeGorunumu(medya[i]);
                        return _MedyaSayfasi(
                          oge: medya[i],
                          kapak: adet > 1 && i == kapak,
                          silinebilir: silebilir,
                          onSil: () => s._medyaSil(i),
                          gizliYol: gizleme.yol,
                          gizlemeRozeti: gizleme.rozet,
                        );
                      },
                    ),
              if (s._ocrCalisiyor) const _TaramaKatmani(),
              if (adet > 0)
                Positioned(
                  bottom: 0, left: 0, right: 0,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Row(
                      children: [
                        if (adet > 1)
                          Expanded(
                            child: Row(
                              children: List.generate(adet, (i) {
                                final active = i == aktif;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  margin: const EdgeInsets.only(right: 5),
                                  width: active ? 18 : 6, height: 6,
                                  decoration: BoxDecoration(
                                    color: active ? Colors.white : Colors.white54,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                );
                              }),
                            ),
                          )
                        else
                          const Spacer(),
                        if (s._dahaEklenebilir && silebilir)
                          Semantics(
                            button: true,
                            label: 'Daha fazla medya ekle',
                            child: _Basilabilir(
                              onTap: s._showMediaPicker,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                  child: Container(
                                    constraints: const BoxConstraints(minHeight: 36),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    color: Colors.white.withValues(alpha: 0.2),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.add_rounded, color: Colors.white, size: 18),
                                        SizedBox(width: 4),
                                        Text(
                                          'Daha Ekle',
                                          style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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

class _MedyaSayfasi extends StatelessWidget {
  const _MedyaSayfasi({
    required this.oge,
    required this.kapak,
    required this.silinebilir,
    required this.onSil,
    this.gizliYol,
    this.gizlemeRozeti,
  });

  final _MedyaOgesi oge;
  final bool kapak;
  final bool silinebilir;
  final VoidCallback onSil;

  /// Kişisel bilgileri gizlenmiş hâli (ilanda bu görünecek).
  final String? gizliYol;
  final _GizlemeRozeti? gizlemeRozeti;

  static const _kalkan = Color(0xFF6EE7B7);

  Widget? _rozet() => switch (gizlemeRozeti) {
        _GizlemeRozeti.gizleniyor =>
          const _BulanikRozet(metin: 'Bilgiler gizleniyor…', yukleniyor: true),
        _GizlemeRozeti.gizlendi =>
          const _BulanikRozet(ikon: Icons.shield_rounded, ikonRengi: _kalkan, metin: 'Bilgiler gizlendi'),
        _GizlemeRozeti.kisiselGizlendi =>
          const _BulanikRozet(ikon: Icons.shield_rounded, ikonRengi: _kalkan, metin: 'Kişisel bilgi gizlendi'),
        _GizlemeRozeti.gizlenemedi =>
          const _BulanikRozet(ikon: Icons.error_outline_rounded, ikonRengi: Color(0xFFFCA5A5), metin: 'Gizlenemedi'),
        null => null,
      };

  static Widget _bozuk() => const ColoredBox(
        color: Color(0xFF1E1B4B),
        child: Center(child: Icon(Icons.broken_image_outlined, color: Colors.white38, size: 36)),
      );

  @override
  Widget build(BuildContext context) {
    final yol = gizliYol ?? oge.onizlemeYolu;
    final rozet = _rozet();
    final Widget gorsel;
    if (yol == null) {
      gorsel = const ColoredBox(color: Color(0xFF1E1B4B));
    } else if (gizliYol == null && oge.onizlemeAgdan) {
      gorsel = CachedNetworkImage(
        imageUrl     : yol,
        memCacheWidth: 900,
        fit          : BoxFit.cover,
        placeholder  : (_, _) => const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
        ),
        errorWidget  : (_, _, _) => _bozuk(),
      );
    } else {
      gorsel = Image.file(
        File(yol),
        fit: BoxFit.cover,
        cacheWidth: 900,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _bozuk(),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        gorsel,
        if (oge.video)
          const ColoredBox(
            color: Colors.black38,
            child: Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 60)),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xAA000000)],
              stops: [0.5, 1.0],
            ),
          ),
        ),
        if (kapak || rozet != null)
          Positioned(
            top: 12, left: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kapak) const _BulanikRozet(ikon: Icons.star_rounded, metin: 'Kapak'),
                if (kapak && rozet != null) const SizedBox(height: 6),
                ?rozet,
              ],
            ),
          ),
        if (silinebilir)
          Positioned(
            top: 4, right: 4,
            child: Semantics(
              button: true,
              label: oge.resim ? 'Fotoğrafı kaldır' : 'Videoyu kaldır',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onSil,
                child: Padding(
                  padding: const EdgeInsets.all(6), // 48 px dokunma alanı
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: const SizedBox(
                        width: 36, height: 36,
                        child: ColoredBox(
                          color: Colors.black38,
                          child: Icon(Icons.close_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fotoğraf üstünde küçük, buzlu cam rozet.
class _BulanikRozet extends StatelessWidget {
  const _BulanikRozet({
    required this.metin,
    this.ikon,
    this.ikonRengi = const Color(0xFFFBBF24),
    this.yukleniyor = false,
  });

  final String metin;
  final IconData? ikon;
  final Color ikonRengi;
  final bool yukleniyor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: Colors.black.withValues(alpha: 0.38),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (yukleniyor)
                const SizedBox(
                  width: 12, height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.8, color: Color(0xFFC4B5FD)),
                )
              else if (ikon != null)
                Icon(ikon, size: 13, color: ikonRengi),
              const SizedBox(width: 6),
              Text(
                metin,
                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// İsim aranırken fotoğrafın üstünde: hafif bir tarama çizgisi + rozet.
/// Dokunmaları engellemez; kısa taramalarda (<250 ms) hiç görünmez.
class _TaramaKatmani extends StatelessWidget {
  const _TaramaKatmani();

  @override
  Widget build(BuildContext context) {
    final azHareket = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      child: _GecikmeliGoster(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!azHareket) const _TaramaCizgisi(),
            const Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(top: 12),
                child: _BulanikRozet(metin: 'İsim aranıyor…', yukleniyor: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaramaCizgisi extends StatefulWidget {
  const _TaramaCizgisi();

  @override
  State<_TaramaCizgisi> createState() => _TaramaCizgisiState();
}

class _TaramaCizgisiState extends State<_TaramaCizgisi>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kontrol = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);
  late final CurvedAnimation _egriAnim =
      CurvedAnimation(parent: _kontrol, curve: Curves.easeInOutCubic);

  static const _bant = 26.0;

  @override
  void dispose() {
    _egriAnim.dispose();
    _kontrol.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, kisit) => AnimatedBuilder(
        animation: _egriAnim,
        builder: (_, cocuk) => Transform.translate(
          offset: Offset(0, _egriAnim.value * (kisit.maxHeight - _bant)),
          child: cocuk,
        ),
        child: const Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: _bant,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00A78BFA),
                    Color(0x40A78BFA),
                    Color(0xCCDDD6FE),
                    Color(0x40A78BFA),
                    Color(0x00A78BFA),
                  ],
                  stops: [0, 0.42, 0.5, 0.58, 1],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyStage extends StatelessWidget {
  const _EmptyStage({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Fotoğraf veya video ekle',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF1E1B4B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 64, height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 1.5),
                ),
                child: const Icon(Icons.add_photo_alternate_outlined, color: Colors.white70, size: 30),
              ),
              const SizedBox(height: 14),
              const Text('Fotoğraf veya Video Ekle', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Galeriden seç ya da fotoğraf çek', style: TextStyle(color: Colors.white38, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─ İlan Türü Kartı ────────────────────────────────────────────────────────────
class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.pt, required this.state});
  final _PostTypeData pt;
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final selected = state._postType == pt.type;
    final kilitli  = state._isEdit && !selected;
    return AnimatedOpacity(
      opacity: kilitli ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Semantics(
        button: true,
        selected: selected,
        child: _Basilabilir(
          olcek: 0.99,
          onTap: () => state._turSec(pt.type),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              gradient: selected ? LinearGradient(colors: pt.gradient, begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
              color: selected ? null : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? Colors.transparent : const Color(0xFFE8ECF4), width: 1.5),
              boxShadow: selected
                  ? [BoxShadow(color: pt.gradient.first.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))]
                  : [const BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 2))],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: selected ? Colors.white.withValues(alpha: 0.2) : pt.gradient.first.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(pt.icon, size: 22, color: selected ? Colors.white : pt.gradient.first),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pt.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: selected ? Colors.white : const Color(0xFF1E1B4B))),
                        Text(pt.sublabel, style: TextStyle(fontSize: 12, color: selected ? Colors.white70 : const Color(0xFF94A3B8))),
                      ],
                    ),
                  ),
                  if (kilitli)
                    const Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFFCBD5E1))
                  else
                    _SecimDairesi(secili: selected, renk: pt.gradient.first),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecimDairesi extends StatelessWidget {
  const _SecimDairesi({required this.secili, required this.renk});
  final bool secili;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22, height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: secili ? Colors.white : Colors.transparent,
        border: Border.all(color: secili ? Colors.transparent : const Color(0xFFCBD5E1), width: 2),
      ),
      child: secili ? Icon(Icons.check_rounded, size: 14, color: renk) : null,
    );
  }
}

// ─ Kayıp Eşya: Buldum / Kaybettim ─────────────────────────────────────────────
class _KayipTuruSection extends StatelessWidget {
  const _KayipTuruSection({super.key, required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    return _SectionCard(
      title: 'Ne oldu?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _KayipTuruKarti(
                  baslik: 'Buldum',
                  alt: 'Sahibini arıyorum',
                  ikon: Icons.inventory_2_rounded,
                  secili: s._kayipTuru == KayipTuru.buldum,
                  kilitli: s._kayipTuruKilitli,
                  hata: s._kayipTuruHata,
                  onTap: () => s._kayipTuruSec(KayipTuru.buldum),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KayipTuruKarti(
                  baslik: 'Kaybettim',
                  alt: 'Eşyamı arıyorum',
                  ikon: Icons.manage_search_rounded,
                  secili: s._kayipTuru == KayipTuru.kaybettim,
                  kilitli: s._kayipTuruKilitli,
                  hata: s._kayipTuruHata,
                  onTap: () => s._kayipTuruSec(KayipTuru.kaybettim),
                ),
              ),
            ],
          ),
          _AlanHatasi(s._kayipTuruHata
              ? 'Birini seçer misin? Böylece ilanını doğru kişilere ulaştırırız.'
              : null),
        ],
      ),
    );
  }
}

class _KayipTuruKarti extends StatelessWidget {
  const _KayipTuruKarti({
    required this.baslik,
    required this.alt,
    required this.ikon,
    required this.secili,
    required this.kilitli,
    required this.hata,
    required this.onTap,
  });

  final String baslik;
  final String alt;
  final IconData ikon;
  final bool secili;
  final bool kilitli;
  final bool hata;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: kilitli && !secili ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: Semantics(
        button: true,
        selected: secili,
        label: '$baslik: $alt',
        child: _Basilabilir(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            decoration: BoxDecoration(
              gradient: secili
                  ? const LinearGradient(colors: _kayipGradient, begin: Alignment.topLeft, end: Alignment.bottomRight)
                  : null,
              color: secili ? null : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: secili
                    ? Colors.transparent
                    : hata
                        ? const Color(0xFFEF4444)
                        : const Color(0xFFE2E8F0),
                width: 1.5,
              ),
              boxShadow: secili
                  ? [BoxShadow(color: _kayipGradient.first.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 5))]
                  : const [],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: secili
                            ? Colors.white.withValues(alpha: 0.2)
                            : _kayipGradient.first.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(ikon, size: 19, color: secili ? Colors.white : const Color(0xFFD97706)),
                    ),
                    const Spacer(),
                    if (kilitli && !secili)
                      const Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFFCBD5E1))
                    else
                      _SecimDairesi(secili: secili, renk: _kayipGradient.first),
                  ],
                ),
                const SizedBox(height: 10),
                Text(baslik, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: secili ? Colors.white : const Color(0xFF1E1B4B))),
                const SizedBox(height: 2),
                Text(alt, style: TextStyle(fontSize: 11.5, color: secili ? Colors.white70 : const Color(0xFF94A3B8))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─ Eşya Durumu ────────────────────────────────────────────────────────────────
class _ConditionSection extends StatelessWidget {
  const _ConditionSection({required this.state});
  final _NewPostScreenState state;

  static const _items = [
    (raw: 'Sıfır',   display: '🌟 Sıfır'),
    (raw: 'İyi',     display: '✅ İyi'),
    (raw: 'Orta',    display: '🔶 Orta'),
    (raw: 'Hasarlı', display: '🔴 Hasarlı'),
  ];

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Eşya Durumu',
      child: Wrap(
        spacing: 8, runSpacing: 8,
        children: _items.map((item) {
          final sel = state._condition == item.raw;
          return Semantics(
            button: true,
            selected: sel,
            child: _Basilabilir(
              onTap: () {
                HapticFeedback.selectionClick();
                state._formuGuncelle(() => state._condition = sel ? '' : item.raw);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFF1E1B4B) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: sel ? Colors.transparent : const Color(0xFFE2E8F0), width: 1.5),
                  boxShadow: sel ? [const BoxShadow(color: Color(0x401E1B4B), blurRadius: 10, offset: Offset(0, 4))] : [],
                ),
                child: Text(item.display, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : const Color(0xFF475569))),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─ Eşya Sahibi ────────────────────────────────────────────────────────────────
// Üstte duruma göre değişen tatlı bir bilgi kartı, altta isim alanı.
class _OwnerSection extends StatelessWidget {
  const _OwnerSection({super.key, required this.state});
  final _NewPostScreenState state;

  static final _isimKarakterleri =
      FilteringTextInputFormatter.allow(RegExp(r"[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû' \-]"));

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Eşya Sahibi',
      ek: 'opsiyonel',
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: state._sahipCtrl,
        builder: (_, deger, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: _egri,
              alignment: Alignment.topCenter,
              child: _ipucu(Turkce.sadelestir(deger.text)),
            ),
            const SizedBox(height: 12),
            _PremiumField(
              ctrl: state._sahipCtrl,
              hint: 'Ad Soyad (opsiyonel)',
              icon: Icons.person_search_outlined,
              capitalize: TextCapitalization.words,
              inputFormatters: [
                _isimKarakterleri,
                LengthLimitingTextInputFormatter(IlanKurallari.sahipAdiEnFazla),
              ],
              accentColor: const Color(0xFFF59E0B),
              hata: state._sahipHata,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
      ),
    );
  }

  Widget _ipucu(String ad) {
    final s = state;
    const parlak = Brightness.light;

    if (s._ocrCalisiyor && (ad.isEmpty || ad == s._otomatikAd)) {
      return const KampusIpucu(
        key: ValueKey('ocr_taraniyor'),
        ton: KampusTon.sihir,
        yukleniyor: true,
        parlaklik: parlak,
        baslik: 'Fotoğraftaki yazılara bakıyoruz…',
        mesaj: 'Birkaç saniye sürebilir. Beklemene gerek yok, bu arada devam edebilirsin.',
      );
    }

    if (ad.isNotEmpty && ad == s._otomatikAd) {
      return KampusIpucu(
        key: const ValueKey('ocr_otomatik'),
        ton: KampusTon.basari,
        ikon: Icons.auto_awesome_rounded,
        parlaklik: parlak,
        baslik: 'İsmi fotoğraftan okuduk',
        mesaj: '"$ad" doğruysa dokunmana gerek yok, değilse aşağıdan düzeltebilirsin. '
            'İlan yayınlanınca bu isimdeki kullanıcıya haber vereceğiz.',
        aksiyonlar: [
          KampusIpucuAksiyonu(etiket: 'Geri Al', ikon: Icons.undo_rounded, onTap: s._otomatikAdiGeriAl),
        ],
      );
    }

    if (ad.isNotEmpty) {
      if (!Turkce.aramaAnahtari(ad).contains(' ')) {
        return const KampusIpucu(
          key: ValueKey('ocr_tek_kelime'),
          ton: KampusTon.ipucu,
          ikon: Icons.person_add_alt_1_rounded,
          parlaklik: parlak,
          baslik: 'Soyadını da ekler misin?',
          mesaj: 'Ad ve soyad birlikte olursa eşleşen kullanıcıya otomatik haber verebiliriz.',
        );
      }
      return KampusIpucu(
        key: const ValueKey('ocr_yazildi'),
        ton: KampusTon.bilgi,
        ikon: Icons.notifications_active_rounded,
        parlaklik: parlak,
        baslik: 'Harika, sahibine haber vereceğiz',
        mesaj: 'İlan yayınlanınca "$ad" ismiyle eşleşen kullanıcıya bildirim göndereceğiz.',
      );
    }

    // ── Alan boş ──
    final sonuc   = s._ocrSonucu;
    final adaylar = sonuc?.adaylar ?? const <IsimAdayi>[];
    if (adaylar.isNotEmpty) {
      return KampusIpucu(
        key: const ValueKey('ocr_oneriler'),
        ton: KampusTon.sihir,
        ikon: Icons.person_search_rounded,
        parlaklik: parlak,
        baslik: adaylar.length == 1
            ? 'Bu isim olabilir mi?'
            : 'Bu isimlerden biri olabilir mi?',
        mesaj: 'Fotoğrafta gördük. Doğruysa dokunman yeterli; değilse kendin '
            'yazabilir ya da boş bırakabilirsin.',
        aksiyonlar: [
          for (final a in adaylar.take(3))
            KampusIpucuAksiyonu(
              etiket: a.isim,
              ikon: Icons.person_rounded,
              vurgulu: a.kesin,
              onTap: () => s._adayiSec(a),
            ),
        ],
      );
    }

    switch (sonuc?.durum) {
      case OcrDurumu.yaziYok:
        return const KampusIpucu(
          key: ValueKey('ocr_yazi_yok'),
          ton: KampusTon.ipucu,
          ikon: Icons.text_fields_rounded,
          parlaklik: parlak,
          baslik: 'Görselde yazı bulamadık',
          mesaj: 'Eşyanın üzerinde bir isim varsa aşağıya kendin yazabilirsin. '
              'İsim yoksa bu alanı boş bırakman tamamen sorun değil.',
        );
      case OcrDurumu.isimYok:
        return const KampusIpucu(
          key: ValueKey('ocr_isim_yok'),
          ton: KampusTon.ipucu,
          ikon: Icons.manage_search_rounded,
          parlaklik: parlak,
          baslik: 'Yazı var ama isim bulamadık',
          mesaj: 'Üzerinde bir isim görüyorsan aşağıya yazabilirsin. '
              'Yoksa boş bırakabilirsin, hiç sorun değil.',
        );
      case OcrDurumu.okunamadi:
        return KampusIpucu(
          key: const ValueKey('ocr_okunamadi'),
          ton: KampusTon.uyari,
          ikon: Icons.image_search_rounded,
          parlaklik: parlak,
          baslik: 'Fotoğrafı okuyamadık',
          mesaj: 'Tekrar deneyebilir ya da ismi kendin yazabilirsin. '
              'İsim yoksa boş bırakabilirsin.',
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Tekrar Dene',
              ikon: Icons.refresh_rounded,
              vurgulu: true,
              onTap: () => s._ocrBaslat(hepsi: true),
            ),
          ],
        );
      default:
        final taranabilir = s._ocrUygun && s._yeniResimDosyalari.isNotEmpty;
        return KampusIpucu(
          key: const ValueKey('ocr_bekliyor'),
          ton: KampusTon.bilgi,
          ikon: Icons.badge_outlined,
          parlaklik: parlak,
          baslik: 'Eşyanın üzerinde isim var mı?',
          mesaj: taranabilir
              ? 'Fotoğraftaki ismi okumayı deneyebiliriz. İstersen kendin de '
                  'yazabilirsin; isim yoksa boş bırakabilirsin.'
              : s._ocrUygun
                  ? 'Fotoğraf eklediğinde üzerindeki ismi okumayı deneriz. '
                      'Bulamazsak kendin yazabilir ya da boş bırakabilirsin.'
                  : 'Ad ve soyad yazarsan eşleşen kullanıcıya haber verebiliriz. '
                      'İsim yoksa boş bırakman sorun değil.',
          aksiyonlar: [
            if (taranabilir)
              KampusIpucuAksiyonu(
                etiket: 'Fotoğrafı Tara',
                ikon: Icons.document_scanner_rounded,
                vurgulu: true,
                onTap: () => s._ocrBaslat(hepsi: true),
              ),
          ],
        );
    }
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  ADIM 1  —  Kategori
// ═════════════════════════════════════════════════════════════════════════════

class _Step1 extends StatelessWidget {
  const _Step1({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s    = state;
    final keys = s._categoryKeys;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kategori Seç', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B), letterSpacing: -0.5)),
          const SizedBox(height: 4),
          const Text('İlanın hangi kategoriye ait?', style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8))),
          const SizedBox(height: 20),
          if (s._kategoriOtomatik && s._category != null) ...[
            KampusIpucu(
              ton: KampusTon.sihir,
              parlaklik: Brightness.light,
              yogun: true,
              baslik: 'Kategoriyi senin için seçtik',
              mesaj: s._otomatikKategoriMesaji,
            ),
            const SizedBox(height: 14),
          ],
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.5,
            ),
            itemCount: keys.length,
            itemBuilder: (_, i) {
              final label = keys[i];
              return _CategoryCard(label: label, meta: _metaFor(label), state: s);
            },
          ),
          if (s._category != null && s._subCategoryList.length > 1) ...[
            const SizedBox(height: 24),
            Row(children: [
              const Text('Alt Kategori', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
              const SizedBox(width: 8),
              Text('(opsiyonel)', style: TextStyle(fontSize: 13, color: Colors.grey.shade400)),
            ]),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: s._subCategoryList.map((alt) {
                final sel = s._subCategory == alt;
                return Semantics(
                  button: true,
                  selected: sel,
                  child: _Basilabilir(
                    onTap: () => s._altKategoriSec(alt),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        color: sel ? const Color(0xFF1E1B4B) : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: sel ? Colors.transparent : const Color(0xFFE2E8F0), width: 1.5),
                      ),
                      child: Text(alt, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : const Color(0xFF475569))),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (s._kartGizleniyor) ...[
            const SizedBox(height: 18),
            _KartGizlemeBolumu(state: s),
          ] else if (s._ogrenciKartiSecili) ...[
            const SizedBox(height: 18),
            const KampusIpucu(
              key: ValueKey('ipucu_ogrenci_karti'),
              ton: KampusTon.bilgi,
              ikon: Icons.school_rounded,
              parlaklik: Brightness.light,
              yogun: true,
              baslik: 'Öğrenci kartı olduğu gibi paylaşılır',
              mesaj: 'Üzerinde T.C. kimlik no ya da kart numarası görünüyorsa yalnızca o satırı gizleriz.',
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Kimlik / banka kartı / ehliyet ilanında: gizlemenin durumu, ilanda nasıl
/// görüneceğinin küçük önizlemesi ve (varsa) video / eski fotoğraf uyarıları.
class _KartGizlemeBolumu extends StatelessWidget {
  const _KartGizlemeBolumu({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final yeniler = [
      for (final m in s._medya)
        if (m.resim && m.dosya != null) s._gizleme[m.dosya!.path],
    ];
    final isler    = yeniler.nonNulls.toList();
    final suruyor  = isler.any((i) => !i.bitti);
    final hatali   = isler.any((i) => i.bitti && i.sonuc == null);
    final isimAcik = isler.any((i) => i.gorunen?.isimAcik ?? false);
    final eskiFotografVar = s._medya.any((m) => m.resim && m.url != null);
    final ogrenciNotu = s._subCategory == null
        ? ' Öğrenci kartıysa "Öğrenci Kartı"nı seçmen yeterli; fotoğraf olduğu gibi kalır.'
        : '';

    final Widget durum;
    if (yeniler.isEmpty) {
      durum = KampusIpucu(
        key: const ValueKey('kart_gizleme_bos'),
        ton: KampusTon.bilgi,
        ikon: Icons.shield_rounded,
        parlaklik: Brightness.light,
        yogun: true,
        baslik: 'Kart bilgilerin güvende',
        mesaj: 'Eklediğin fotoğraflarda yalnızca isim okunur kalır; numara ve diğer bilgiler bulanıklaşır.$ogrenciNotu',
      );
    } else if (hatali && !suruyor) {
      durum = KampusIpucu(
        key: const ValueKey('kart_gizleme_hata'),
        ton: KampusTon.uyari,
        ikon: Icons.shield_outlined,
        parlaklik: Brightness.light,
        yogun: true,
        baslik: 'Bir fotoğrafı gizleyemedik',
        mesaj: 'Güvenliğin için o fotoğrafı bilgileri gizlenmeden yayınlamayız.',
        aksiyonlar: [
          KampusIpucuAksiyonu(
            etiket: 'Tekrar Dene',
            ikon: Icons.refresh_rounded,
            vurgulu: true,
            onTap: s._gizlemeyiYenidenDene,
          ),
        ],
      );
    } else if (suruyor || isler.length < yeniler.length) {
      durum = const KampusIpucu(
        key: ValueKey('kart_gizleme_suruyor'),
        ton: KampusTon.bilgi,
        yukleniyor: true,
        parlaklik: Brightness.light,
        yogun: true,
        baslik: 'Kart bilgilerini gizliyoruz',
        mesaj: 'Numara, doğum tarihi gibi bilgiler birkaç saniye içinde bulanıklaşacak.',
      );
    } else {
      durum = KampusIpucu(
        key: ValueKey('kart_gizleme_tamam_$isimAcik'),
        ton: KampusTon.basari,
        ikon: Icons.shield_rounded,
        parlaklik: Brightness.light,
        yogun: true,
        baslik: 'Kart bilgilerini gizledik',
        mesaj: (isimAcik
                ? 'İlanda yalnızca isim okunur; numara, doğum tarihi ve diğer her şey bulanık.'
                : 'Fotoğrafı hafifçe bulanıklaştırdık; numara ve kişisel bilgiler okunmuyor.') +
            ogrenciNotu,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        durum,
        if (yeniler.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: yeniler.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _GizliKucukResim(
                sonuc: yeniler[i]?.gorunen,
                bekliyor: !(yeniler[i]?.bitti ?? false),
              ),
            ),
          ),
        ],
        if (s._videoSayisi > 0) ...[
          const SizedBox(height: 12),
          KampusIpucu(
            key: const ValueKey('kart_gizleme_video'),
            ton: KampusTon.uyari,
            ikon: Icons.videocam_off_rounded,
            parlaklik: Brightness.light,
            yogun: true,
            baslik: 'Kart ilanlarında video paylaşılmaz',
            mesaj: 'Videodaki bilgileri gizleyemediğimiz için videoyu kaldırman gerekiyor.',
            aksiyonlar: [
              KampusIpucuAksiyonu(
                etiket: s._videoSayisi > 1 ? 'Videoları Kaldır' : 'Videoyu Kaldır',
                vurgulu: true,
                onTap: s._videolariKaldir,
              ),
            ],
          ),
        ],
        if (eskiFotografVar) ...[
          const SizedBox(height: 12),
          const KampusIpucu(
            key: ValueKey('kart_gizleme_eski'),
            ton: KampusTon.bilgi,
            ikon: Icons.history_rounded,
            parlaklik: Brightness.light,
            yogun: true,
            baslik: 'Önceden yüklenen fotoğraflar değişmez',
            mesaj: 'Kart bilgisi görünen eski bir fotoğraf varsa silip yeniden eklersen bilgileri gizleriz.',
          ),
        ],
      ],
    );
  }
}

/// Gizlenmiş fotoğrafın küçük önizlemesi; dokununca büyük açılır.
class _GizliKucukResim extends StatelessWidget {
  const _GizliKucukResim({required this.sonuc, required this.bekliyor});

  final GizlemeSonucu? sonuc;
  final bool bekliyor;

  static void _buyut(BuildContext context, File dosya) {
    HapticFeedback.selectionClick();
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xEB0F0D24),
      builder: (ctx) => SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(dosya, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 4, right: 4,
              child: IconButton(
                tooltip: 'Kapat',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            const Positioned(
              left: 0, right: 0, bottom: 20,
              child: IgnorePointer(
                child: Center(
                  child: _BulanikRozet(
                    ikon: Icons.shield_rounded,
                    ikonRengi: Color(0xFF6EE7B7),
                    metin: 'İlanda böyle görünecek',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dosya = sonuc?.dosya;
    final gizli = sonuc?.degisti ?? false;
    final kutu = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 76, height: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (dosya != null)
              Image.file(dosya, fit: BoxFit.cover, cacheWidth: 228, gaplessPlayback: true)
            else
              const ColoredBox(color: Color(0xFFE2E8F0)),
            if (bekliyor)
              const ColoredBox(
                color: Color(0x661E1B4B),
                child: Center(
                  child: SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                ),
              )
            else if (gizli)
              Positioned(
                right: 5, bottom: 5,
                child: Container(
                  width: 22, height: 22,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [Color(0xFF10B981), Color(0xFF0EA5E9)]),
                  ),
                  child: const Icon(Icons.shield_rounded, size: 13, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    );
    if (dosya == null || bekliyor) return kutu;
    return Semantics(
      button: true,
      label: 'Gizlenmiş fotoğrafı büyüt',
      child: _Basilabilir(onTap: () => _buyut(context, dosya), child: kutu),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.label, required this.meta, required this.state});
  final String label;
  final _CategoryItem meta;
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    final selected = state._category == label;
    return Semantics(
      button: true,
      selected: selected,
      child: _Basilabilir(
        olcek: 0.98,
        onTap: () => state._kategoriSec(label),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: selected ? meta.color : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? Colors.transparent : const Color(0xFFE8ECF4), width: 1.5),
            boxShadow: selected
                ? [BoxShadow(color: meta.color.withValues(alpha: 0.4), blurRadius: 16, offset: const Offset(0, 6))]
                : [const BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.25) : meta.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(meta.icon, size: 20, color: selected ? Colors.white : meta.color),
                ),
                const Spacer(),
                Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : const Color(0xFF1E293B))),
                if (selected)
                  const Icon(Icons.check_circle_rounded, size: 16, color: Colors.white70),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  ADIM 2  —  Detaylar
// ═════════════════════════════════════════════════════════════════════════════

class _Step2 extends StatelessWidget {
  const _Step2({required this.state});
  final _NewPostScreenState state;

  /// Türüne göre bir kez gösterilen, kapatılabilir güven ipucu.
  Widget? _guvenIpucu() {
    final s = state;
    final (anahtar, ton, ikon, baslik, mesaj) = switch (s._postType) {
      PostTypeEnum.ikinciEl => (
          'ipucu_guvenli_alisveris',
          KampusTon.bilgi,
          Icons.shield_rounded,
          'Güvenli alışveriş için',
          'Buluşmayı kampüs gibi kalabalık bir yerde yap; ürünü görmeden ödeme yapma.',
        ),
      PostTypeEnum.bagis => (
          'ipucu_bagis_teslim',
          KampusTon.basari,
          Icons.handshake_rounded,
          'Teslimat ipucu',
          'Eşyayı kampüste, kalabalık bir yerde elden teslim etmek en rahatı.',
        ),
      PostTypeEnum.kayipEsya => s._kayipTuru == KayipTuru.kaybettim
          ? (
              'ipucu_kayip_arama',
              KampusTon.ipucu,
              Icons.travel_explore_rounded,
              'Aramaya devam',
              'Kampüs güvenliğine ve kayıp eşya bürosuna da sormayı unutma.',
            )
          : (
              'ipucu_kayip_teslim',
              KampusTon.bilgi,
              Icons.handshake_rounded,
              'Teslim ederken',
              'Sahibinden eşyayı tarif etmesini iste. Kimlik ve kartları kampüs güvenliğine de bırakabilirsin.',
            ),
    };
    if (KapatilanIpuclari.durum(anahtar) == true) return null;
    return KampusIpucu(
      key: ValueKey(anahtar),
      hatirlaAnahtari: anahtar,
      ton: ton,
      ikon: ikon,
      parlaklik: Brightness.light,
      yogun: true,
      baslik: baslik,
      mesaj: mesaj,
      onKapat: () => s._guncelle(() {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    // viewInsetsOf: sadece bu widget'ı etkiler, üst state'i tetiklemez
    final keyboardH = MediaQuery.viewInsetsOf(context).bottom;
    final s         = state;
    final ipucu     = _guvenIpucu();

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(20, 24, 20, keyboardH + 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Detaylar', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B), letterSpacing: -0.5)),
          const SizedBox(height: 4),
          const Text('Son adım — az kaldı!', style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8))),
          const SizedBox(height: 20),
          if (ipucu != null) ...[ipucu, const SizedBox(height: 14)],
          _SectionCard(title: 'Üniversite', child: _UniversityPicker(state: s)),
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Hedef Kitle',
            child: Row(
              children: ['Herkes', 'Sadece Öğrenciler'].map((k) {
                final sel = s._audience == k;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: sel,
                    child: _Basilabilir(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        s._formuGuncelle(() => s._audience = k);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: k == 'Herkes' ? const EdgeInsets.only(right: 8) : EdgeInsets.zero,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFF1E1B4B) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sel ? Colors.transparent : const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          k == 'Herkes' ? '🌍 Herkes' : '🎓 Sadece Öğrenciler',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sel ? Colors.white : const Color(0xFF64748B)),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Bilgiler',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RepaintBoundary(child: _LocationSection(state: s)),
                if (s._postType == PostTypeEnum.ikinciEl) ...[
                  const SizedBox(height: 12),
                  KeyedSubtree(
                    key: s._fiyatKey,
                    child: _PremiumField(
                      ctrl: s._fiyatCtrl,
                      hint: 'Fiyat',
                      icon: Icons.attach_money_rounded,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [BinlikAyiriciFormatter()],
                      prefixText: '₺ ',
                      accentColor: const Color(0xFF10B981),
                      hata: s._fiyatHata,
                      yardim: 'Benzer ilanlara göz atıp makul bir fiyat belirlemek hızlı satışın sırrı.',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                KeyedSubtree(
                  key: s._aciklamaKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: s._aciklamaCtrl,
                        maxLines: 4,
                        maxLength: IlanKurallari.aciklamaEnFazla,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF1E1B4B)),
                        decoration: InputDecoration(
                          hintText: s._aciklamaIpucu,
                          hintMaxLines: 3,
                          hintStyle: TextStyle(
                              color: s._aciklamaHata != null
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.6)
                                  : const Color(0xFFCBD5E1),
                              fontSize: 14),
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(bottom: 60),
                            child: Icon(Icons.notes_rounded, size: 20,
                                color: s._aciklamaHata != null
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFFCBD5E1)),
                          ),
                          filled: true,
                          fillColor: s._aciklamaHata != null
                              ? const Color(0xFFFFF1F2)
                              : const Color(0xFFF8FAFC),
                          border: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(Radius.circular(14)),
                              borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: const BorderRadius.all(Radius.circular(14)),
                              borderSide: BorderSide(
                                  color: s._aciklamaHata != null
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFFE2E8F0),
                                  width: s._aciklamaHata != null ? 2 : 1)),
                          focusedBorder: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(Radius.circular(14)),
                              borderSide: BorderSide(color: Color(0xFF6366F1), width: 2)),
                          counterStyle: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                        ),
                      ),
                      _AlanHatasi(s._aciklamaHata),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _PremiumField(
                  ctrl: s._etiketCtrl,
                  hint: 'Etiketler (ör: samsung, laptop)',
                  icon: Icons.local_offer_outlined,
                  accentColor: const Color(0xFF8B5CF6),
                  textInputAction: TextInputAction.done,
                ),
                _EtiketOnizleme(ctrl: s._etiketCtrl),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _UniversityPicker extends StatelessWidget {
  const _UniversityPicker({required this.state});
  final _NewPostScreenState state;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _universities.map((u) {
        final label = u == 'Erzurum Teknik Üniversitesi' ? 'ETÜ'
            : u == 'Atatürk Üniversitesi' ? 'ATA Üni.' : 'Tümü';
        final sel    = state._university == u;
        final isLast = u == _universities.last;
        return Expanded(
          child: Semantics(
            button: true,
            selected: sel,
            label: u,
            child: _Basilabilir(
              onTap: () {
                HapticFeedback.selectionClick();
                state._formuGuncelle(() => state._university = u);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: isLast ? EdgeInsets.zero : const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFF1E1B4B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: sel ? Colors.transparent : const Color(0xFFE2E8F0)),
                  boxShadow: sel ? [const BoxShadow(color: Color(0x401E1B4B), blurRadius: 10, offset: Offset(0, 4))] : [],
                ),
                child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sel ? Colors.white : const Color(0xFF64748B))),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Yazılan etiketlerin kaydedileceği hâli: "#samsung #laptop"
class _EtiketOnizleme extends StatelessWidget {
  const _EtiketOnizleme({required this.ctrl});
  final TextEditingController ctrl;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: ctrl,
      builder: (_, deger, _) {
        final etiketler = IlanKurallari.etiketleriAyikla(deger.text);
        if (etiketler.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: 7, left: 4, right: 4),
            child: Text(
              'Virgülle ayırarak en fazla ${IlanKurallari.etiketEnFazla} etiket ekleyebilirsin.',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF94A3B8)),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in etiketler)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x298B5CF6)),
                  ),
                  child: Text(
                    '#$e',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF7C3AED)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  YARDIMCI BİLEŞENLER
// ═════════════════════════════════════════════════════════════════════════════

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child, this.ek});
  final String title;
  final String? ek;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8), letterSpacing: 0.4)),
              if (ek != null) ...[
                const SizedBox(width: 6),
                Text('($ek)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFFCBD5E1))),
              ],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PremiumField extends StatelessWidget {
  const _PremiumField({
    required this.ctrl,
    required this.hint,
    required this.icon,
    this.keyboardType = TextInputType.text,
    this.inputFormatters,
    this.capitalize = TextCapitalization.none,
    this.prefixText,
    this.accentColor = const Color(0xFF6366F1),
    this.hata,
    this.yardim,
    this.textInputAction,
  });

  final TextEditingController ctrl;
  final String hint;
  final IconData icon;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization capitalize;
  final String? prefixText;
  final Color accentColor;

  /// Alanın altında gösterilecek hata (null → hata yok).
  final String? hata;

  /// Hata yokken alanın altında gösterilecek küçük yardım metni.
  final String? yardim;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    final isError = hata != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textCapitalization: capitalize,
          textInputAction: textInputAction,
          style: const TextStyle(fontSize: 14, color: Color(0xFF1E1B4B), fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: hint,
            prefixText: prefixText,
            prefixIcon: Icon(icon, size: 20,
                color: isError ? const Color(0xFFEF4444) : const Color(0xFFCBD5E1)),
            hintStyle: TextStyle(
                color: isError
                    ? const Color(0xFFEF4444).withValues(alpha: 0.6)
                    : const Color(0xFFCBD5E1),
                fontSize: 14),
            filled: true,
            fillColor: isError ? const Color(0xFFFFF1F2) : const Color(0xFFF8FAFC),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                    color: isError ? const Color(0xFFEF4444) : const Color(0xFFE2E8F0),
                    width: isError ? 2 : 1)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accentColor, width: 2)),
            contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          ),
        ),
        _AlanHatasi(hata),
        if (!isError && yardim != null)
          Padding(
            padding: const EdgeInsets.only(top: 7, left: 4, right: 4),
            child: Text(yardim!, style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF94A3B8))),
          ),
      ],
    );
  }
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
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(Icons.error_outline_rounded, size: 14, color: Color(0xFFEF4444)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        m,
                        style: const TextStyle(fontSize: 12, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFFDC2626)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Basınca hafifçe küçülen dokunma alanı (dokunsal geri bildirim).
class _Basilabilir extends StatefulWidget {
  const _Basilabilir({required this.child, required this.onTap, this.olcek = 0.97});
  final Widget child;
  final VoidCallback? onTap;
  final double olcek;

  @override
  State<_Basilabilir> createState() => _BasilabilirState();
}

class _BasilabilirState extends State<_Basilabilir> {
  bool _basili = false;

  void _ayarla(bool deger) {
    if (widget.onTap != null && _basili != deger) setState(() => _basili = deger);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _gorunur ? 1 : 0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

class _DuzenlemeYukleniyor extends StatelessWidget {
  const _DuzenlemeYukleniyor();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28, height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF6366F1)),
          ),
          SizedBox(height: 14),
          Text(
            'İlan bilgilerin getiriliyor…',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  _LocationSection
//  Üst: zorunlu konum metin alanı + sık kullanılan yerler
//  Alt: opsiyonel harita pin bölümü (GPS veya haritadan seç)
// ═════════════════════════════════════════════════════════════════════════════

// Sık kullanılan Erzurum kampüs konumları — sadece metin alanını doldurur
const _kPopularSpots = [
  ('ETÜ Kampüs',      'ETÜ Ana Kampüs'),
  ('ETÜ Kütüphane',   'ETÜ Kütüphane'),
  ('ETÜ Yemekhane',   'ETÜ Yemekhane'),
  ('ATA Üni.',        'Atatürk Üniversitesi Kampüsü'),
  ('ATA Kütüphane',   'ATA Üni. Kütüphane'),
  ('Erzurum Merkez',  'Erzurum Şehir Merkezi'),
];

class _LocationSection extends StatelessWidget {
  const _LocationSection({required this.state});
  final _NewPostScreenState state;

  bool get _isKayip => state._kayip;

  Color get _accent => _isKayip
      ? const Color(0xFFF59E0B)
      : const Color(0xFF6366F1);

  List<Color> get _gradient => _isKayip
      ? _kayipGradient
      : const [Color(0xFF4F46E5), Color(0xFF7C3AED)];

  String get _haritaIpucu => state._kayipTuru == KayipTuru.kaybettim
      ? 'Harita konumu eklersen eşyayı bulan kişi nerede aradığını hemen anlar.'
      : state._kayipTuru == KayipTuru.buldum
          ? 'Harita konumu ayarlarsan eşyanın sahibi yerini çok daha kolay bulur.'
          : 'Harita konumu ayarlarsan eşyayı kaybeden kişi çok daha rahat yerini bulabilir.';

  @override
  Widget build(BuildContext context) {
    final s         = state;
    final hasCoords = s._konumLat != null && s._konumLng != null;
    final hata      = s._konumHata;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [

        // ── 1. Konum metin alanı (ZORUNLU, elle girilir) ───────────────────
        KeyedSubtree(
          key: s._konumKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: s._konumCtrl,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(IlanKurallari.konumEnFazla)],
                style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF1E1B4B),
                    fontWeight: FontWeight.w500),
                decoration: InputDecoration(
                  hintText: s._konumIpucu,
                  prefixIcon: Icon(Icons.location_on_outlined,
                      size: 20,
                      color: hata != null
                          ? const Color(0xFFEF4444)
                          : const Color(0xFFCBD5E1)),
                  hintStyle: TextStyle(
                      color: hata != null
                          ? const Color(0xFFEF4444).withValues(alpha: 0.6)
                          : const Color(0xFFCBD5E1),
                      fontSize: 13),
                  filled: true,
                  fillColor: hata != null
                      ? const Color(0xFFFFF1F2)
                      : const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                          color: hata != null
                              ? const Color(0xFFEF4444)
                              : const Color(0xFFE2E8F0),
                          width: hata != null ? 2 : 1)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: _accent, width: 2)),
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
                ),
              ),
              _AlanHatasi(hata),
            ],
          ),
        ),

        // ── 2. Sık kullanılan konumlar (metin alanını doldurur) ─────────────
        const SizedBox(height: 10),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: s._konumCtrl,
          builder: (_, deger, _) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: _kPopularSpots.map((spot) {
                final isSelected = deger.text == spot.$2;
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: spot.$2,
                  child: _Basilabilir(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      s._konumCtrl.value = TextEditingValue(
                        text: spot.$2,
                        selection: TextSelection.collapsed(offset: spot.$2.length),
                      );
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: isSelected ? _accent : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: isSelected
                            ? [BoxShadow(
                                color: _accent.withValues(alpha: 0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 3))]
                            : [const BoxShadow(
                                color: Color(0x0A000000),
                                blurRadius: 4,
                                offset: Offset(0, 2))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.place_rounded,
                              size: 12,
                              color: isSelected
                                  ? Colors.white
                                  : _accent),
                          const SizedBox(width: 4),
                          Text(spot.$1,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF334155))),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),

        // ── Ayırıcı ─────────────────────────────────────────────────────────
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0xFFE2E8F0))),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(Icons.map_outlined, size: 12,
                      color: Color(0xFF94A3B8)),
                  SizedBox(width: 5),
                  Text('Harita Konumu (opsiyonel)',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF94A3B8))),
                ],
              ),
            ),
            Expanded(child: Divider(color: Color(0xFFE2E8F0))),
          ],
        ),
        const SizedBox(height: 12),

        // ── 3. GPS + Harita seçici butonları ────────────────────────────────
        Row(
          children: [
            // GPS ile İşaretle
            Expanded(
              child: Semantics(
                button: true,
                label: 'Konumumu al',
                child: _Basilabilir(
                  onTap: s._gpsLoading ? null : s._getGpsPin,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding:
                        const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x08000000),
                            blurRadius: 6,
                            offset: Offset(0, 2))
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (s._gpsLoading)
                          SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _accent),
                          )
                        else
                          Icon(Icons.my_location_rounded,
                              size: 15, color: _accent),
                        const SizedBox(width: 6),
                        Text(
                            s._gpsLoading
                                ? 'Alınıyor…'
                                : 'Konumumu Al',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _accent)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Haritadan Seç
            Expanded(
              child: Semantics(
                button: true,
                label: 'Haritadan seç',
                child: _Basilabilir(
                  onTap: s._openMapPicker,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: _gradient,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                            color: _gradient.first.withValues(alpha: 0.38),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.map_rounded,
                            size: 15, color: Colors.white),
                        SizedBox(width: 6),
                        Text('Haritadan Seç',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

        // ── 4. Koordinat rozeti (harita pin ayarlandıysa gösterilir) ────────
        if (hasCoords) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: const Color(0xFF6EE7B7)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 13, color: Color(0xFF10B981)),
                    const SizedBox(width: 5),
                    const Icon(Icons.gps_fixed_rounded,
                        size: 11, color: Color(0xFF10B981)),
                    const SizedBox(width: 4),
                    Text(
                      '${s._konumLat!.toStringAsFixed(4)}°N, '
                      '${s._konumLng!.toStringAsFixed(4)}°E',
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF065F46)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: 'Harita konumunu kaldır',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: s._konumuTemizle,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.close_rounded,
                          size: 13, color: Color(0xFFEF4444)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],

        // ── Kayıp eşya ipucu ─────────────────────────────────────────────────
        if (_isKayip && !hasCoords) ...[
          const SizedBox(height: 12),
          KampusIpucu(
            key: ValueKey('harita_ipucu_${s._kayipTuru}'),
            ton: KampusTon.ipucu,
            ikon: Icons.tips_and_updates_rounded,
            parlaklik: Brightness.light,
            yogun: true,
            baslik: 'Harita konumu çok işe yarar',
            mesaj: _haritaIpucu,
          ),
        ],
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  MediaPickerSheet
// ═════════════════════════════════════════════════════════════════════════════

class _MediaPickerSheet extends StatelessWidget {
  const _MediaPickerSheet({
    required this.onSelect,
    required this.resimKalan,
    required this.videoKalan,
  });

  final void Function(String) onSelect;
  final int resimKalan;
  final int videoKalan;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.paddingOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          const Text('Medya Türü', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
          const SizedBox(height: 6),
          const Text('Ne eklemek istiyorsun?', style: TextStyle(fontSize: 14, color: Color(0xFF94A3B8))),
          const SizedBox(height: 24),
          Row(
            children: [
              _buildOption(
                icon: Icons.photo_library_outlined,
                label: 'Fotoğraf',
                sublabel: resimKalan > 0 ? 'Galeriden seç' : 'Sınır doldu',
                aktif: resimKalan > 0,
                gradient: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                onTap: () => onSelect('photo'),
              ),
              const SizedBox(width: 14),
              _buildOption(
                icon: Icons.video_library_outlined,
                label: 'Video',
                sublabel: videoKalan > 0 ? 'Galeriden seç' : 'Sınır doldu',
                aktif: videoKalan > 0,
                gradient: const [Color(0xFF10B981), Color(0xFF0EA5E9)],
                onTap: () => onSelect('video'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Opacity(
            opacity: resimKalan > 0 ? 1 : 0.45,
            child: Semantics(
              button: true,
              label: 'Kamerayla fotoğraf çek',
              child: _Basilabilir(
                onTap: () => onSelect('camera'),
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.photo_camera_rounded, size: 20, color: Color(0xFF6366F1)),
                      SizedBox(width: 8),
                      Text('Kamerayla Çek', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'En fazla ${IlanKurallari.enFazlaFotograf} fotoğraf ve ${IlanKurallari.enFazlaVideo} video '
            '(${IlanKurallari.enBuyukVideoMb} MB) ekleyebilirsin.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required String label,
    required String sublabel,
    required bool aktif,
    required List<Color> gradient,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Opacity(
        opacity: aktif ? 1 : 0.45,
        child: Semantics(
          button: true,
          label: '$label, $sublabel',
          child: _Basilabilir(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: gradient.first.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Column(
                children: [
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                    child: Icon(icon, size: 26, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Text(label, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(sublabel, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Yarım ilandan çıkış onayı
// ═════════════════════════════════════════════════════════════════════════════

class _CikisOnaySayfasi extends StatelessWidget {
  const _CikisOnaySayfasi({required this.duzenleme});
  final bool duzenleme;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, MediaQuery.paddingOf(context).bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 22),
          Container(
            width: 60, height: 60,
            decoration: const BoxDecoration(color: Color(0xFFFFF8E6), shape: BoxShape.circle),
            child: const Icon(Icons.edit_note_rounded, size: 30, color: Color(0xFFD97706)),
          ),
          const SizedBox(height: 16),
          Text(
            duzenleme ? 'Değişikliklerin kaydedilmedi' : 'İlanın yarıda kalacak',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B), letterSpacing: -0.3),
          ),
          const SizedBox(height: 8),
          Text(
            duzenleme
                ? 'Çıkarsan yaptığın değişiklikler kaybolacak. Kaydetmeden çıkmak istediğine emin misin?'
                : 'Çıkarsan eklediğin fotoğraflar ve yazdıkların kaybolacak. Az kaldı, tamamlamak ister misin?',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 22),
          _Basilabilir(
            onTap: () => Navigator.pop(context, false),
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF6366F1).withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
                ],
              ),
              child: Center(
                child: Text(
                  duzenleme ? 'Düzenlemeye Devam Et' : 'Devam Et, Tamamlayayım',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFEF4444),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                duzenleme ? 'Kaydetmeden Çık' : 'Çık',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
