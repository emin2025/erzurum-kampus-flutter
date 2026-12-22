
import 'dart:async';

import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/ImageSlider.dart';
import 'package:erzurum_kampus/screens/MapViewScreen.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/screens/PostOptionsBottomSheet.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/VideoPagerState.dart';
import 'package:erzurum_kampus/screens/VideoPlayerManager.dart';
import 'package:erzurum_kampus/services/favori_servisi.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/services/kullanici_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Akıştaki ilan kartı.
///
/// Fotoğraf/video, fiyat, açıklama ve tek dokunuşluk aksiyon (teklif ver,
/// istiyorum, bu eşya benim). Fiyata, açıklamaya ya da alttaki satıra dokununca
/// ilanın ayrıntı sayfası açılır.
class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
  });

  final Post post;
  final String? currentUserId;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard>
    with SingleTickerProviderStateMixin {
  final _cache = PostCacheService.instance;

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isFavorite = false;
  bool _isExpanded = false;
  bool _showingVideo = false;
  bool _isLoadingVideo = false;
  int _acilacakVideo = 0;
  bool _hasVideo = false;
  String? _profileImageUrl;
  String _username = '';
  String _userFirstName = '';
  List<String> _videoUrls = [];

  // ── Favori animasyonu ─────────────────────────────────────────────────────
  late final AnimationController _favAnimCtrl;
  late final Animation<double> _favScaleAnim;

  /// Her açılışta yenilenir: kapanırken solan oynatıcı ile yeni açılan aynı
  /// anahtarı paylaşmasın.
  GlobalKey<VideoPagerState> _videoPagerKey = GlobalKey();

  /// Durum değişince (Satıldı ⇄ yeniden yayında) kart her ekranda güncellensin.
  StreamSubscription<IlanOlayi>? _olayAboneligi;

  /// İlan sahibi adını ya da fotoğrafını değiştirince kart da yenilensin.
  StreamSubscription<String>? _kisiAboneligi;

  /// Kalp başka bir ekranda (detay, profil) değişince burada da değişsin.
  StreamSubscription<FavoriOlayi>? _favoriAboneligi;

  Post get _post => widget.post;
  String? get _uid => widget.currentUserId;
  bool get _isOwn => _uid != null && _uid == _post.userId;

  // ══════════════════════════════════════════════════════════════════════════
  //  LIFECYCLE
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    _favAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _favScaleAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.4), weight: 25),
      TweenSequenceItem(
        tween: Tween(begin: 0.4, end: 1.3)
            .chain(CurveTween(curve: Curves.elasticOut)),
        weight: 50,
      ),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 25),
    ]).animate(_favAnimCtrl);

    _loadFavoriteStatus();
    _loadProfileImage();
    _loadUsername();
    _checkVideoAvailability();
    _olayAboneligi = IlanOlaylari.akis.listen(_ilanOlayi);
    _kisiAboneligi = KullaniciOlaylari.akis.listen((uid) {
      if (!mounted || uid != _post.userId) return;
      _loadProfileImage();
      _loadUsername();
    });
    _favoriAboneligi = FavoriServisi.akis.listen((olay) {
      if (!mounted || olay.postId != _post.documentId) return;
      setState(() => _isFavorite = olay.favori);
    });
  }

  @override
  void didUpdateWidget(PostCard eski) {
    super.didUpdateWidget(eski);
    if (eski.currentUserId != widget.currentUserId) _loadFavoriteStatus();
    if (identical(eski.post, widget.post)) return;
    // İlan düzenlendi: medyası değişmiş olabilir.
    if (_showingVideo && !listEquals(_post.videolar, _videoUrls)) {
      _videoyuKapat();
    }
    _checkVideoAvailability();
  }

  void _ilanOlayi(IlanOlayi olay) {
    if (!mounted || olay.postId != _post.documentId) return;
    // Aynı ilan nesnesini akış ve detay da kullanır; durumu onlar değiştirmiş
    // olsa bile kart yeniden çizilmeli.
    if (olay case IlanDegisti(:final durum?)) setState(() => _post.durum = durum);
  }

  @override
  void dispose() {
    _olayAboneligi?.cancel();
    _kisiAboneligi?.cancel();
    _favoriAboneligi?.cancel();
    _favAnimCtrl.dispose();
    if (_showingVideo && _post.documentId != null) {
      VideoPlayerManager.instance.clearActive(_post.documentId!);
    }
    super.dispose();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VERİ YÜKLEME
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _loadFavoriteStatus() async {
    if (_uid == null || _post.documentId == null) return;
    final v = await FavoriServisi.durum(
      uid: _uid!,
      postId: _post.documentId!,
    );
    if (mounted) setState(() => _isFavorite = v);
  }

  Future<void> _loadProfileImage() async {
    if (_post.userId == null) return;
    final url = await _cache.getProfilUrl(_post.userId!);
    if (mounted) setState(() => _profileImageUrl = url);
  }

  Future<void> _loadUsername() async {
    if (_post.userId == null) return;
    final info = await _cache.getKullaniciAdi(_post.userId!);
    if (mounted && info != null) {
      setState(() {
        _username = info.tamAd;
        _userFirstName = info.adKucuk;
      });
    }
  }

  Future<void> _checkVideoAvailability() async {
    if (_post.documentId == null) return;
    final v = await _cache.videoVarMi(
      postId: _post.documentId!,
      videoResimFromPost: _post.videoResim,
      videolarFromPost: _post.videolar,
    );
    if (mounted) setState(() => _hasVideo = v);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  FAVORİ TOGGLE
  // ══════════════════════════════════════════════════════════════════════════

  void _toggleFavorite() {
    if (_uid == null) { _guestUyari(); return; }
    HapticFeedback.lightImpact();
    if (!MediaQuery.disableAnimationsOf(context)) _favAnimCtrl.forward(from: 0);
    unawaited(FavoriServisi.degistir(
      uid: _uid!,
      postId: _post.documentId ?? '',
      favori: !_isFavorite,
    ));
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VİDEO TOGGLE
  // ══════════════════════════════════════════════════════════════════════════

  void _videoyuKapat() {
    if (_post.documentId != null) {
      VideoPlayerManager.instance.clearActive(_post.documentId!);
    }
    if (mounted) setState(() => _showingVideo = false);
  }

  Future<void> _toggleVideo() async {
    if (_showingVideo) {
      _videoyuKapat();
      return;
    }
    await _videoyuAc(0);
  }

  Future<void> _videoyuAc(int sira) async {
    if (_isLoadingVideo) return;
    // İlan belgesi zaten elde; yalnızca adresi kartta olmayan eski ilanlarda
    // belge yeniden okunur.
    var urls = _post.videolar ?? const <String>[];
    if (urls.isEmpty) {
      setState(() => _isLoadingVideo = true);
      urls = await _cache.getVideoUrls(_post.documentId ?? '');
      if (!mounted) return;
      setState(() => _isLoadingVideo = false);
    }
    if (urls.isEmpty) {
      KampusToast.bilgi('Video şu an açılamıyor',
          mesaj: 'Bağlantını kontrol edip tekrar dener misin?',
          ikon: Icons.videocam_off_outlined);
      return;
    }
    setState(() {
      _videoPagerKey = GlobalKey();
      _videoUrls = urls;
      _acilacakVideo = sira;
      _showingVideo = true;
    });
    if (_post.documentId != null) {
      // Aynı anda tek ilanın videosu açık kalır.
      VideoPlayerManager.instance.setActive(
        postId: _post.documentId!,
        pauseCallback: () {
          if (mounted && _showingVideo) {
            _videoPagerKey.currentState?.pause();
            setState(() => _showingVideo = false);
          }
        },
      );
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  NAVİGASYON
  // ══════════════════════════════════════════════════════════════════════════
  /// Sohbeti ilan kartıyla birlikte açar; karşı taraf hangi ilandan
  /// yazıldığını görür. [teklifMesaj] yalnızca yazma alanına konur.
  void _goChat({String? teklifMesaj}) {
    if (_uid == null) { _guestUyari(); return; }
    if (_isOwn) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(
      hedefUserId: _post.userId ?? '',
      kategori: _post.kategori,
      teklifMesaj: teklifMesaj,
      teklifPostId: _post.documentId,
      teklifPostBaslik: _post.aciklama,
      teklifPostResim: IlanMetinleri.kapakResmi(_post),
      // Bağışta "Ücretsiz", kayıp eşyada fiyat yok, ikinci elde "1.500 ₺"
      teklifPostFiyat: IlanMetinleri.sohbetFiyati(_post),
      teklifPostTuru: _post.paylasimTuru,
    )));
  }

  void _goProfile() {
    if (_uid == null) { _guestUyari(); return; }
    final sahip = _post.userId;
    if (sahip == null || sahip.isEmpty) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: sahip),
    ));
  }

  void _openMaps(Post post) {
    if (post.konumLat == null || post.konumLng == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => MapViewScreen(
        lat: post.konumLat!,
        lng: post.konumLng!,
        label: post.konum ?? 'Konum',
        isKayipEsya: post.isKayipEsya,
      ),
    ));
  }

  void _goImageDetail(int index) {
    if (_post.gosterilecekResimler?.isEmpty ?? true) return;
    ImageDetailScreen.ac(
      context,
      imageUrls: _post.gosterilecekResimler!,
      onizlemeUrls: _post.kartResimleri,
      initialIndex: index,
    );
  }

  /// İlanın bütün bilgileri: ayrıntılar, etiketler, konum, benzer işlemler.
  void _detayaGit() {
    final id = _post.documentId;
    if (id == null || id.isEmpty) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PostDetailScreen(post: _post, currentUserId: _uid),
    ));
  }

  void _openOffer() {
    if (_uid == null) { _guestUyari(); return; }
    if (_isOwn) return;
    OfferBottomSheet.show(
      context: context,
      fiyatStr: _post.fiyat,
      onOfferSelected: (msg) => _goChat(teklifMesaj: msg),
    );
  }

  void _openOptions() {
    // Silme, düzenleme ve durum değişikliği IlanOlaylari ile duyurulur;
    // kartı gösteren liste kendini günceller.
    PostOptionsBottomSheet.show(
      context: context,
      postId: _post.documentId ?? '',
      isOwner: _isOwn,
      ownerId: _post.userId ?? '',
      kategori: _post.kategori,
      postTitle: _post.aciklama,
      paylasimTuru: _post.paylasimTuru,
      kayipTuru: _post.kayipTuru,
      durum: _post.durum,
    );
  }

  void _guestUyari() => KampusToast.bilgi(
        'Önce giriş yapman gerekiyor',
        mesaj: 'Giriş yaptıktan sonra mesaj atabilir ve ilanları favorilerine ekleyebilirsin.',
      );

  // ══════════════════════════════════════════════════════════════════════════
  //  YARDIMCI
  // ══════════════════════════════════════════════════════════════════════════

  /// Başkasının ilanında fiyat satırının sağındaki tek dokunuşluk aksiyon:
  /// ikinci elde teklif, bağışta "istiyorum", kayıp eşyada yönüne göre mesaj.
  ({String etiket, VoidCallback onTap})? get _aksiyon {
    if (_isOwn || _post.tamamlandi) return null;
    final post = _post;
    if (post.isKayipEsya) {
      final etiket = post.bulunanEsya
          ? 'Bu Eşya Benim'
          : post.kaybolanEsya
              ? 'Gördüm, Yaz'
              : 'İletişime Geç';
      return (etiket: etiket, onTap: () => _goChat(teklifMesaj: IlanMetinleri.ilkMesaj(post)));
    }
    if (post.isBagis) {
      return (etiket: 'İstiyorum', onTap: () => _goChat(teklifMesaj: IlanMetinleri.ilkMesaj(post)));
    }
    return (etiket: 'Teklif Ver', onTap: _openOffer);
  }

  // _needsExpand artık LayoutBuilder içinde TextPainter ile hesaplanıyor

  bool get _showVideoBtn =>
      _hasVideo || (_post.videoResim?.isNotEmpty ?? false);

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4, right: 4, top: 1, bottom: 3),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: context.kcShadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          _buildMediaSection(),
          _buildFavoriteRow(),
          _buildContentSection(),
        ],
      ),
    );
  }

  // ── Üst satır: kim, ne zaman ─────────────────────────────────────────────
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _goProfile,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                decoration: BoxDecoration(
                  color: context.kcSurf2,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    KisiAvatari(url: _profileImageUrl, ad: _username, boyut: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _username.isNotEmpty ? _username : 'Kullanıcı',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize  : 14,
                                    fontWeight: FontWeight.w700,
                                    color     : context.kcText,
                                  ),
                                ),
                              ),
                              if (Yonetici.mi(_post.userId))
                                const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(Icons.verified_rounded,
                                      color: Color(0xFF1D9BF0), size: 15),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(Icons.schedule_rounded,
                                  size: 12, color: context.kcMuted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _post.timestamp != null
                                      ? Zaman.once(_post.timestamp)
                                      : (_post.tarihStr ?? 'az önce'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.kcMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!_isOwn)
                      _YuvarlakDugme(
                        ikon: Icons.chat_rounded,
                        ipucu: 'Mesaj gönder',
                        zemin: const Color(0xFF15C0A4),
                        renk: Colors.white,
                        ikonBoyutu: 18,
                        onTap: _goChat,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _YuvarlakDugme(
            ikon: Icons.more_vert_rounded,
            ipucu: 'Seçenekler',
            zemin: context.kcSurf2,
            renk: context.kcSub,
            ikonBoyutu: 20,
            onTap: _openOptions,
          ),
        ],
      ),
    );
  }

  // ── Medya Alanı ──────────────────────────────────────────────────────────
  Widget _buildMediaSection() {
    final tamamlandi = _post.tamamlandi;
    final videoKapaklari = _post.videoResim ?? const <String>[];
    return LayoutBuilder(
      builder: (context, sinir) {
        // Telefonda kareye yakın; geniş ekranda (tablet) fotoğraf çok
        // kırpılmasın diye biraz daha yüksek.
        final yukseklik = (sinir.maxWidth * 0.93).clamp(280.0, 520.0);
        final medya = AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _showingVideo
              ? VideoPager(
                  key: _videoPagerKey,
                  videoUrls: _videoUrls,
                  kapakUrls: videoKapaklari,
                  baslangic: _acilacakVideo,
                  height: yukseklik,
                )
              : ImageSlider(
                  key: ValueKey(_post.documentId ?? ''),
                  // Akışta hafif sürümler (~60 KB); asılları 1–10 MB.
                  imageUrls: _post.sadeceVideo ? const [] : _post.kartResimleri,
                  yedekUrls: _post.sadeceVideo
                      ? const []
                      : (_post.gosterilecekResimler ?? const []),
                  videoResimUrls: videoKapaklari,
                  height: yukseklik,
                  onImageTap: _goImageDetail,
                  onVideoThumbnailTap: _videoyuAc,
                ),
        );
        return Stack(
          children: [
            // Tamamlanan ilanın fotoğrafı hafifçe solar: tek bakışta "artık yok".
            if (tamamlandi && !_showingVideo)
              ColorFiltered(colorFilter: ilanTamamlandiFiltresi, child: medya)
            else
              medya,
            if (tamamlandi && !_showingVideo)
              Positioned(
                top: 12,
                left: 12,
                child: IlanTamamlandiRozeti(
                  etiket: IlanMetinleri.tamamlandiEtiketi(
                      _post.paylasimTuru, _post.kayipTuru),
                ),
              ),
            // Fotoğraflarda sol altta "Videoyu İzle"; video açıkken oynatıcının
            // kontrolleriyle çakışmasın diye sol üstte "Fotoğraflar".
            if (_showVideoBtn && !(_showingVideo && _post.sadeceVideo))
              Positioned(
                left: 8,
                top: _showingVideo ? 8 : null,
                bottom: _showingVideo ? null : 8,
                child: _VideoDugmesi(
                  videoAcik: _showingVideo,
                  yukleniyor: _isLoadingVideo,
                  onTap: _toggleVideo,
                ),
              ),
          ],
        );
      },
    );
  }

  // ── Favori Satırı ────────────────────────────────────────────────────────
  Widget _buildFavoriteRow() {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          button: true,
          toggled: _isFavorite,
          label: _isFavorite ? 'Favorilerden kaldır' : 'Favorilere ekle',
          excludeSemantics: true,
          child: InkWell(
            onTap: _toggleFavorite,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: _favScaleAnim,
                    child: Icon(
                      _isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: _isFavorite ? AppColors.error : context.kcMuted,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isFavorite ? 'Favorilerinde' : 'Favorilere Ekle',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _isFavorite ? context.kcHata : context.kcSub,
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

  // ── Fiyat / durum ────────────────────────────────────────────────────────
  // İkinci elde fiyat, bağışta "Ücretsiz", kayıp eşyada yönünü söyleyen rozet.
  Widget _buildFiyatVeyaDurum() {
    final post = _post;
    if (post.isKayipEsya && post.tamamlandi) {
      return Align(
        alignment: Alignment.centerLeft,
        child: _DurumRozeti(
          ikon: Icons.check_circle_rounded,
          metin: IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru),
        ),
      );
    }
    if (post.isKayipEsya) {
      final (IconData ikon, String metin) = post.bulunanEsya
          ? (Icons.inventory_2_rounded, 'Bulundu · Sahibini arıyor')
          : post.kaybolanEsya
              ? (Icons.search_rounded, 'Kayıp · Aranıyor')
              : (Icons.search_rounded, 'Kayıp Eşya');
      return Align(
        alignment: Alignment.centerLeft,
        child: _DurumRozeti(ikon: ikon, metin: metin),
      );
    }
    final fiyat = post.isBagis ? 'Ücretsiz' : IlanMetinleri.fiyat(post.fiyat);
    if (fiyat == null) {
      return Text(
        'Fiyat belirtilmedi',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: context.kcSub,
        ),
      );
    }
    // Satılan / teslim edilen ilanda fiyat soluk ve üstü çizili kalır.
    final bitti = post.tamamlandi;
    return Text(
      fiyat,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w900,
        color: bitti ? context.kcSub : AppColors.success,
        decoration: bitti ? TextDecoration.lineThrough : null,
        decorationColor: context.kcSub,
        letterSpacing: -0.5,
      ),
    );
  }

  /// "Elektronik · Telefon · İyi durumda"
  String get _ozet => [
        _post.kategori,
        _post.altKategori,
        if (!_post.isKayipEsya) _post.esyaDurumu,
      ]
          .nonNulls
          .where((p) => p != 'Diğer' && p != 'Belirtilmedi')
          .join(' · ');

  // ── İçerik ───────────────────────────────────────────────────────────────
  Widget _buildContentSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fiyat / durum + tek dokunuşluk aksiyon (kendi ilanında aksiyon yok)
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _detayaGit,
                  child: _buildFiyatVeyaDurum(),
                ),
              ),
              if (_aksiyon case final aksiyon?) ...[
                const SizedBox(width: 8),
                _AksiyonDugmesi(etiket: aksiyon.etiket, onTap: aksiyon.onTap),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _buildAciklama(),
          _buildKonum(),
          // Ayrıntı sayfasının kapısı: kategori, durum ve "Detaylar"
          InkWell(
            onTap: _detayaGit,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _ozet,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Detaylar',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.kcVurgu,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: context.kcVurgu),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Açıklama: üç satırdan uzunsa "Devamını Gör" ile açılır; metnin kendisine
  /// dokununca ilanın ayrıntıları gelir.
  Widget _buildAciklama() {
    final aciklama = _post.aciklama ?? '';
    if (aciklama.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (ctx, sinir) {
        final metin = TextSpan(children: [
          if (_userFirstName.isNotEmpty)
            TextSpan(
              text: '$_userFirstName ',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.kcText,
                height: 1.4,
              ),
            ),
          TextSpan(
            text: aciklama,
            style: TextStyle(fontSize: 14, color: context.kcSub, height: 1.4),
          ),
        ]);

        final olcum = TextPainter(
          text: metin,
          maxLines: 3,
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(ctx),
        )..layout(maxWidth: sinir.maxWidth);
        final uzun = olcum.didExceedMaxLines;
        olcum.dispose();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: _detayaGit,
              child: Text.rich(
                metin,
                maxLines: _isExpanded ? null : 3,
                overflow: _isExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
              ),
            ),
            if (uzun)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _isExpanded = !_isExpanded),
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6, right: 24),
                  child: Text(
                    _isExpanded ? 'Daha az göster' : 'Devamını gör',
                    style: TextStyle(
                      color: context.kcVurgu,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildKonum() {
    final konum = _post.konum;
    if (konum == null || konum.isEmpty) return const SizedBox.shrink();
    final harita = _post.konumLat != null && _post.konumLng != null;
    final (Color renk, Color zemin) = _post.isKayipEsya
        ? (
            context.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
            AppColors.warning.withValues(alpha: context.isDark ? 0.16 : 0.12),
          )
        : (context.kcVurgu, context.kcVurguZemin);
    return Padding(
      padding: EdgeInsets.only(top: harita ? 2 : 8),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined, size: 15, color: context.kcSub),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              konum,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: context.kcSub),
            ),
          ),
          if (harita)
            // Dokunma alanı görünen düğmeden geniş.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openMaps(_post),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 0, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: zemin,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_rounded, size: 13, color: renk),
                      const SizedBox(width: 4),
                      Text(
                        'Haritada Gör',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: renk,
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

// ── Küçük parçalar ───────────────────────────────────────────────────────────

/// 36 px görünen, 44 px dokunulan yuvarlak düğme.
class _YuvarlakDugme extends StatelessWidget {
  const _YuvarlakDugme({
    required this.ikon,
    required this.ipucu,
    required this.zemin,
    required this.renk,
    required this.ikonBoyutu,
    required this.onTap,
  });

  final IconData ikon;
  final String ipucu;
  final Color zemin;
  final Color renk;
  final double ikonBoyutu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: ipucu,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: zemin, shape: BoxShape.circle),
              child: Icon(ikon, color: renk, size: ikonBoyutu),
            ),
          ),
        ),
      ),
    );
  }
}

class _VideoDugmesi extends StatelessWidget {
  const _VideoDugmesi({
    required this.videoAcik,
    required this.yukleniyor,
    required this.onTap,
  });

  final bool videoAcik;
  final bool yukleniyor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: yukleniyor ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xA6000000),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (yukleniyor)
                  const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                else
                  Icon(
                    videoAcik ? Icons.photo_library_outlined : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                const SizedBox(width: 6),
                Text(
                  videoAcik ? 'Fotoğraflar' : 'Videoyu İzle',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AksiyonDugmesi extends StatefulWidget {
  const _AksiyonDugmesi({required this.etiket, required this.onTap});
  final String etiket;
  final VoidCallback onTap;

  @override
  State<_AksiyonDugmesi> createState() => _AksiyonDugmesiState();
}

class _AksiyonDugmesiState extends State<_AksiyonDugmesi> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _basili = true),
        onTapUp: (_) => setState(() => _basili = false),
        onTapCancel: () => setState(() => _basili = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _basili ? 0.97 : 1,
          duration: const Duration(milliseconds: 100),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF4F46E5),
              borderRadius: BorderRadius.circular(12),
              boxShadow: context.isDark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x334F46E5),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ],
            ),
            child: Text(
              widget.etiket,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Kayıp eşya durum rozeti ──────────────────────────────────────────────────
// "Bulundu · Sahibini arıyor" / "Kayıp · Aranıyor": akışta tek bakışta yön.
class _DurumRozeti extends StatelessWidget {
  const _DurumRozeti({required this.ikon, required this.metin});
  final IconData ikon;
  final String metin;

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    final renk = koyu ? AppColors.warning : AppColors.tagAmberText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: koyu
            ? AppColors.warning.withValues(alpha: 0.16)
            : AppColors.tagAmberBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 14, color: renk),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              metin,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: renk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
