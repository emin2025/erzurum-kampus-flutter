import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/ilan_kurallari.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/FullscreenVideoScreen.dart';
import 'package:erzurum_kampus/screens/MapPickerScreen.dart';
import 'package:erzurum_kampus/screens/OcrService.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:erzurum_kampus/services/hassas_gorsel_gizleyici.dart';
import 'package:erzurum_kampus/services/kayip_esya_service.dart';
import 'package:erzurum_kampus/services/konum_alici.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/reklam_sdk.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/harita_parcalari.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

part 'ilan_ver/adim_detay.dart';
part 'ilan_ver/adim_kategori.dart';
part 'ilan_ver/adim_medya.dart';
part 'ilan_ver/parcalar.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NewPostScreen — ilan ver / ilanı düzenle
//
//  Adım 0: medya + ilan türü (kayıp eşyada "Buldum / Kaybettim" ve isim)
//  Adım 1: kategori      Adım 2: detaylar
//  Bu dosyada akış ve durum, ilan_ver/ klasöründe görünüm durur.
//
//  • Kayıp eşyada isim okuma ekranı hiç kilitlemez: tarama arka planda sürer,
//    sonucu (bulundu / öneri / yazı yok / okunamadı) tatlı bir kartla söyler.
//  • Hatalar alanın hemen altında, nazik bir dille gösterilir; ekran ilk
//    hatalı alana kayar.
//  • Yarım ilandan çıkarken onay istenir; süren yükleme durdurulabilir.
//  • Kayıp eşya fotoğraflarındaki kişisel veriler yüklemeden önce cihazda
//    gizlenir: kimlik / banka kartı / ehliyette yalnızca isim okunur kalır,
//    diğer eşyalarda T.C. no, kart no, IBAN, telefon ve MRZ satırları gizlenir.
// ─────────────────────────────────────────────────────────────────────────────

/// Giriş animasyonlarının ortak eğrisi (ease-out-quart).
const _egri = Cubic(0.25, 1, 0.5, 1);

// ─────────────────────────────────────────────────────────────────────────────
// Sabit Veriler
// ─────────────────────────────────────────────────────────────────────────────

(IconData, Color) _kategoriGorunumu(String ad) => switch (ad) {
      'Elektronik'        => (Icons.devices_rounded, const Color(0xFF6366F1)),
      'Kitap / Kırtasiye' => (Icons.menu_book_rounded, const Color(0xFFF59E0B)),
      'Giyim / Aksesuar'  => (Icons.checkroom_rounded, const Color(0xFFEC4899)),
      'Kimlik / Kart'     => (Icons.badge_rounded, const Color(0xFF14B8A6)),
      'Spor / Outdoor'    => (Icons.sports_basketball_rounded, const Color(0xFF22C55E)),
      'Ev / Yaşam'        => (Icons.chair_rounded, const Color(0xFF8B5CF6)),
      'Araç / Gereç'      => (Icons.build_rounded, const Color(0xFF64748B)),
      'Anahtar / Kilit'   => (Icons.key_rounded, const Color(0xFFEF4444)),
      _                   => (Icons.category_rounded, const Color(0xFF64748B)),
    };

/// Kaydedilen değer ve düğmedeki kısa adı.
const List<(String, String)> _universiteler = [
  ('Erzurum Teknik Üniversitesi', 'ETÜ'),
  ('Atatürk Üniversitesi', 'Atatürk'),
  ('Tümü', 'İkisi de'),
];

class _IlanTuru {
  const _IlanTuru(this.tur, this.ad, this.alt, this.ikon, this.gecis);
  final PostTypeEnum tur;
  final String ad;
  final String alt;
  final IconData ikon;
  final List<Color> gecis;
}

const List<_IlanTuru> _ilanTurleri = [
  _IlanTuru(PostTypeEnum.ikinciEl, 'İkinci El', 'Kullanmadığın eşyayı sat',
      Icons.sell_rounded, [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
  _IlanTuru(PostTypeEnum.kayipEsya, 'Kayıp Eşya', 'Buldum ya da kaybettim',
      Icons.search_rounded, _kayipGecisi),
  _IlanTuru(PostTypeEnum.bagis, 'Bağış', 'İhtiyacı olana ücretsiz ver',
      Icons.volunteer_activism_rounded, [Color(0xFF059669), Color(0xFF0284C7)]),
];

const List<Color> _kayipGecisi = [Color(0xFFEA8A04), Color(0xFFDC2626)];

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
  const NewPostScreen({super.key, this.editPostId, @visibleForTesting this.servis});

  /// Doluysa yeni ilan yerine bu ilan düzenlenir.
  final String? editPostId;
  final PostUploadService? servis;

  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen>
    with SingleTickerProviderStateMixin {

  // ── Servisler ─────────────────────────────────────────────────────────────
  late final PostUploadService _uploader =
      widget.servis ?? PostUploadService.instance;
  final _ocr    = OcrService.instance;
  final _picker = ImagePicker();

  // ── Adım ──────────────────────────────────────────────────────────────────
  int  _step = 0;
  bool _adimDegisiyor = false;
  late final AnimationController _stepAnim;
  late final CurvedAnimation _stepFade;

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
  final _altKategoriKey = GlobalKey();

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
  String       _university       = _universiteler.first.$1;
  String       _condition        = '';
  String       _audience         = 'Herkes';

  // ── Gönderim ──────────────────────────────────────────────────────────────
  bool _isSubmitting = false;
  final _yukleme = ValueNotifier<_Yukleme>((oran: 0, asama: YuklemeAsamasi.medya));
  YuklemeIptali? _iptal;

  /// "Durdurulsun mu?" sorusu ekranda mı? İlan o sırada yayınlanırsa önce
  /// soru kapatılır, sonra ekran.
  bool _durdurmaSoruluyor = false;

  /// Kayıt aşamasına geçilmediyse yükleme durdurulabilir.
  bool get _durdurulabilir =>
      _isSubmitting &&
      _yukleme.value.asama == YuklemeAsamasi.medya &&
      !(_iptal?.istendi ?? true);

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

  Map<String, List<String>> get _kategoriler => AppCategories.forEnum(_postType);
  List<String> get _altKategoriler           => _kategoriler[_category] ?? const [];

  bool get _degisiklikVar => _isEdit
      ? _dokunuldu
      : _medya.isNotEmpty ||
          _category != null ||
          _metinAlanlari.any((c) => c.text.trim().isNotEmpty);

  String get _konumBasligi => !_kayip
      ? 'Nerede teslim edilecek?'
      : switch (_kayipTuru) {
          KayipTuru.kaybettim => 'Nerede kaybettin?',
          KayipTuru.buldum    => 'Nerede buldun?',
          _                   => 'Neresi?',
        };

  String get _konumIpucu =>
      _kayip ? 'Ör. ETÜ Kütüphane, 3. kat' : 'Ör. ETÜ Mühendislik Fakültesi';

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
    // Burada kurulur: ilan açılamayıp ekran hemen kapanırsa dispose() bunları
    // ilk kez oluşturmaya kalkıp hata vermesin.
    _stepAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
    _stepFade = CurvedAnimation(parent: _stepAnim, curve: Curves.easeOut);
    for (final c in _metinAlanlari) {
      c.addListener(_metinDegisti);
    }
    if (_isEdit) {
      _duzenlemeYukleniyor = true;
      unawaited(_loadEdit());
    } else {
      unawaited(_sonUniversiteyiAl());
    }
    unawaited(_loadInterstitialAd());
  }

  // ── Son seçilen üniversite ────────────────────────────────────────────────
  // Öğrenci hep aynı kampüsten ilan verir; her seferinde yeniden seçmesin.

  static const _universiteTercihi = 'ilan_son_universite';

  Future<void> _sonUniversiteyiAl() async {
    try {
      final tercihler = await SharedPreferences.getInstance();
      final son = tercihler.getString(_universiteTercihi);
      if (_dokunuldu || !_universiteler.any((u) => u.$1 == son)) return;
      _guncelle(() => _university = son!);
    } catch (e) {
      debugPrint('Son üniversite okunamadı: $e');
    }
  }

  static Future<void> _sonUniversiteyiYaz(String universite) async {
    try {
      final tercihler = await SharedPreferences.getInstance();
      await tercihler.setString(_universiteTercihi, universite);
    } catch (e) {
      debugPrint('Son üniversite saklanamadı: $e');
    }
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
    try {
      await ReklamSdk.hazir();
      if (!mounted) return;
      await InterstitialAd.load(
        adUnitId: ReklamBirimi.gecis,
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
    } catch (e) {
      debugPrint('Geçiş reklamı yüklenemedi: $e');
    }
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
      if (_durdurulabilir) return _durdurmayiSor();
      KampusToast.bilgi(
        'İlanın kaydediliyor',
        mesaj: 'Bir iki saniye bekler misin? Bitince seni otomatik yönlendireceğiz.',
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

  Future<bool> _cikisOnayi() => kampusOnay(
        context,
        ikon: Icons.edit_note_rounded,
        baslik: _isEdit ? 'Değişikliklerin kaydedilmedi' : 'İlanın yarıda kalacak',
        mesaj: _isEdit
            ? 'Çıkarsan yaptığın değişiklikler kaybolur.'
            : 'Çıkarsan eklediğin fotoğraflar ve yazdıkların kaybolur. Az kaldı, tamamlamak ister misin?',
        vazgec: 'Devam Et',
        onay: _isEdit ? 'Kaydetmeden Çık' : 'Çık',
        tehlikeli: true,
      );

  /// Süren yüklemeyi durdurmak isteyip istemediğini sorar.
  Future<void> _durdurmayiSor() async {
    if (!_durdurulabilir || _durdurmaSoruluyor) return;
    _durdurmaSoruluyor = true;
    final dur = await kampusOnay(
      context,
      ikon: Icons.cloud_upload_rounded,
      baslik: 'Yükleme durdurulsun mu?',
      mesaj: _isEdit
          ? 'Değişikliklerin henüz kaydedilmedi. Durdurursan yazdıkların burada kalır.'
          : 'İlanın henüz yayında değil. Durdurursan fotoğrafların ve yazdıkların burada kalır.',
      vazgec: 'Yüklemeye Devam',
      onay: 'Durdur',
      tehlikeli: true,
    );
    _durdurmaSoruluyor = false;
    if (dur && mounted && _durdurulabilir) _guncelle(_iptal!.iptalEt);
  }

  void _animateStep(int next) {
    _adimDegisiyor = true;
    _stepAnim.reverse().then((_) {
      if (!mounted) return;
      setState(() => _step = next);
      _stepAnim.forward().whenCompleteOrCancel(() => _adimDegisiyor = false);
    });
  }

  void _gorunureKaydir(GlobalKey anahtar, {double konum = 0.15}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = anahtar.currentContext;
      if (ctx == null) return;
      final azHareket = MediaQuery.maybeDisableAnimationsOf(ctx) ?? false;
      Scrollable.ensureVisible(
        ctx,
        duration: Duration(milliseconds: azHareket ? 0 : 320),
        curve: _egri,
        alignment: konum,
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

  void _kategoriSec(String ad) {
    HapticFeedback.selectionClick();
    _formuGuncelle(() {
      _category         = _category == ad ? null : ad;
      _subCategory      = null;
      _kategoriOtomatik = false;
    });
    _gizlemeyiGuncelle();
    // Alt kategoriler listenin altında açılır; ekranın dışında kalmasın.
    if (_altKategoriler.length > 1) {
      _gorunureKaydir(_altKategoriKey, konum: 0.45);
    }
  }

  void _altKategoriSec(String alt) {
    _formuGuncelle(() {
      _subCategory      = _subCategory == alt ? null : alt;
      _kategoriOtomatik = false;
    });
    _gizlemeyiGuncelle();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  MEDYA
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _showMediaPicker() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    final kaynak = await showModalBottomSheet<_MedyaKaynagi>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MedyaSecimSayfasi(
        resimKalan: IlanKurallari.enFazlaFotograf - _resimSayisi,
        videoKalan: IlanKurallari.enFazlaVideo - _videoSayisi,
        kartIlani: _kartGizleniyor,
      ),
    );
    if (kaynak == null || !mounted) return;
    try {
      switch (kaynak) {
        case _MedyaKaynagi.galeri:
          await _fotografSec();
        case _MedyaKaynagi.kamera:
          await _fotografCek();
        case _MedyaKaynagi.video:
          await _videoSec();
      }
    } on PlatformException catch (e) {
      _medyaHatasi(e, kamera: kaynak == _MedyaKaynagi.kamera);
    } catch (e) {
      debugPrint('Medya eklenemedi: $e');
      KampusToast.hata('Medya eklenemedi', mesaj: DostcaHata.genel);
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
        kamera ? 'Kamera izni kapalı' : 'Fotoğraf izni kapalı',
        mesaj: 'Ayarlardan izin verip tekrar deneyebilirsin.',
        ikon: kamera ? Icons.no_photography_outlined : Icons.photo_library_outlined,
        aksiyonEtiketi: 'Ayarları Aç',
        aksiyon: () => unawaited(openAppSettings()),
      );
    } else {
      KampusToast.hata('Medya eklenemedi', mesaj: DostcaHata.genel);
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

  /// Fotoğrafı ilanın vitrini yapar: kapak her zaman ilk fotoğraftır.
  void _kapakYap(int index) {
    if (_isSubmitting || index >= _medya.length || !_medya[index].resim) return;
    HapticFeedback.selectionClick();
    _formuGuncelle(() => _medya.insert(0, _medya.removeAt(index)));
    _sayfayaGit(0);
  }

  /// Fotoğrafı kırpılmadan gösterir, videoyu oynatır.
  void _medyayiBuyut(_MedyaOgesi oge, String? gizliYol) {
    if (oge.video) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              FullscreenVideoScreen(videoUrl: oge.url ?? oge.dosya!.path),
        ),
      );
      return;
    }
    unawaited(_fotografiBuyut(
      context,
      dosya: gizliYol != null ? File(gizliYol) : oge.dosya,
      url: oge.url,
      gizlendi: gizliYol != null,
    ));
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
    final altlar = _kategoriler[HassasVeri.kartKategorisi];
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
      _gorunureKaydir(_fiyatHata != null
          ? _fiyatKey
          : _aciklamaHata != null
              ? _aciklamaKey
              : _konumKey);
      return;
    }

    _ocr.iptalEt();
    final veri       = _ilanVerisi();
    final duzenleme  = _isEdit;
    final tur        = _postType;
    final ilanSahibi = _uploader.uid ?? '';
    final iptal      = _iptal = YuklemeIptali();

    HapticFeedback.lightImpact();
    _yukleme.value = (oran: 0, asama: YuklemeAsamasi.medya);
    setState(() {
      _isSubmitting = true;
      _ocrCalisiyor = false;
    });

    // Kişisel bilgiler gizlenmeden hiçbir fotoğraf yüklenmez.
    final hazir = await _gizlemeyiTamamla();
    if (!mounted) return;
    if (!hazir || iptal.istendi) {
      setState(() => _isSubmitting = false);
      if (hazir) _yuklemeDurdu();
      return;
    }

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
          iptal: iptal,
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
          iptal: iptal,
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

      unawaited(_sonUniversiteyiYaz(veri.universite));
      if (!sonuc.kuyrukta) await _reklamGoster();
      final kayipSonucu = await kayipBekle;
      if (kayipIsi != null && kayipSonucu == null) {
        unawaited(kayipIsi.then(_gecGelenKayipSonucu));
      }

      if (!mounted) return;
      final gezgin = Navigator.of(context);
      if (_durdurmaSoruluyor) gezgin.pop(false); // önce açık kalan soru
      gezgin.pop(true);
      if (sonuc.kuyrukta) {
        KampusToast.bilgi(
          duzenleme ? 'Değişikliklerin sırada' : 'İlanın sırada',
          mesaj: 'Bağlantın yavaş; internet gelince kendiliğinden yayınlanacak.',
          ikon: Icons.cloud_queue_rounded,
        );
        return;
      }
      _basariBildirimi(duzenleme: duzenleme, tur: tur, veri: veri, kayip: kayipSonucu);
    } catch (e) {
      final hata = PostYuklemeHatasi.from(e);
      debugPrint('İlan kaydedilemedi: $hata');
      if (!mounted) return;
      if (_durdurmaSoruluyor) Navigator.of(context).pop(false);
      setState(() => _isSubmitting = false);
      if (iptal.istendi) return _yuklemeDurdu();
      HapticFeedback.heavyImpact();
      KampusToast.hata(hata.baslik, mesaj: hata.mesaj, aksiyonEtiketi: 'Tekrar Dene', aksiyon: _submit);
    }
  }

  static void _yuklemeDurdu() => KampusToast.bilgi(
        PostYuklemeHatasi.iptal.baslik,
        mesaj: PostYuklemeHatasi.iptal.mesaj,
        ikon: Icons.pause_circle_outline_rounded,
      );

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
    if (data['userId'] != _uploader.uid) {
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
      _university  = universite.isEmpty ? _universiteler.first.$1 : universite;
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

  // İkisi de yalnızca haritadaki noktayı değiştirir, konum yazısına dokunmaz.

  Future<void> _konumumuAl() async {
    if (_gpsLoading) return;
    HapticFeedback.lightImpact();
    _guncelle(() => _gpsLoading = true);
    final yer = await KonumAlici.al();
    if (!mounted) return;
    _guncelle(() => _gpsLoading = false);
    if (yer != null) _noktayiKoy(yer);
  }

  Future<void> _haritayiAc() async {
    FocusScope.of(context).unfocus();
    final yer = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initialPosition: _konumLat != null && _konumLng != null
              ? LatLng(_konumLat!, _konumLng!)
              : null,
          isKayipEsya: _kayip,
        ),
      ),
    );
    if (yer != null && mounted) _noktayiKoy(yer);
  }

  void _noktayiKoy(LatLng yer) {
    HapticFeedback.mediumImpact();
    _formuGuncelle(() {
      _konumLat = yer.latitude;
      _konumLng = yer.longitude;
    });
  }

  void _konumuTemizle() {
    HapticFeedback.selectionClick();
    _formuGuncelle(() {
      _konumLat = null;
      _konumLng = null;
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  GÖRÜNÜM
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (kapandi, _) {
        if (!kapandi) unawaited(_geriTusu());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Başlık her temada koyu lacivert: durum çubuğu simgeleri açık renk.
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: context.rSayfa,
          body: Column(
            children: [
              RepaintBoundary(
                child: _UstBaslik(
                  adim: _step,
                  duzenleme: _isEdit,
                  onGeri: _geriTusu,
                ),
              ),
              if (_isSubmitting) _YuklemeCizgisi(yukleme: _yukleme),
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
                            child: switch (_step) {
                              0 => _AdimMedya(state: this),
                              1 => _AdimKategori(state: this),
                              _ => _AdimDetay(state: this),
                            },
                          ),
                        ),
                      ),
              ),
              _AltCubuk(state: this),
            ],
          ),
        ),
      ),
    );
  }
}
