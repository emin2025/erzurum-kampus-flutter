
import 'dart:async';

import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/FullscreenVideoScreen.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/ImageSlider.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostOptionsBottomSheet.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/VideoPagerState.dart';
import 'package:erzurum_kampus/screens/VideoPlayerManager.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/screens/MapViewScreen.dart';

const _kAdminUid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

/// Java'daki PostAdapter.onBindViewHolder() + PostHolder'ın tam Flutter karşılığı.
///
/// Her kart kendi lifecycle'ını yönetir (StatefulWidget):
///  - Favori durumu + animasyon      (Java: btnFavorite, animateIconChange)
///  - Profil fotoğrafı cache         (Java: yukleProfilFoto)
///  - Kullanıcı adı cache            (Java: yukleKullaniciAdi)
///  - Video var mı? cache            (Java: video_varmi_cached)
///  - Video aç/kapat toggle          (Java: videolariGor onClick)
///  - "Devamını Gör" expand/collapse (Java: txtDevaminiGor onClick)
///  - Teklif Ver bottom sheet        (Java: recyclerVievTeklifVer onClick)
///  - 3-nokta menü                   (Java: btnUcnokta onClick)
///  - Profil, chat, resim navigasyon (Java: startActivity)
class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId, required Null Function() onTap, required Null Function() onMessage, required Null Function() onBookmark,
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
  bool _hasVideo = false;
  String? _profileImageUrl;
  String _username = '';
  String _userFirstName = '';
  List<String> _videoUrls = [];

  // ── Favori animasyonu ─────────────────────────────────────────────────────
  late final AnimationController _favAnimCtrl;
  late final Animation<double> _favScaleAnim;

  final GlobalKey<VideoPagerState> _videoPagerKey = GlobalKey();

  /// Durum değişince (Satıldı ⇄ yeniden yayında) kart her ekranda güncellensin.
  StreamSubscription<IlanOlayi>? _olayAboneligi;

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
  }

  void _ilanOlayi(IlanOlayi olay) {
    if (!mounted || olay.postId != _post.documentId) return;
    if (olay case IlanDegisti(:final durum?) when durum != _post.durum) {
      setState(() => _post.durum = durum);
    }
  }

  @override
  void dispose() {
    _olayAboneligi?.cancel();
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
    final v = await _cache.isFavori(
      currentUserId: _uid!,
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

  Future<void> _toggleFavorite() async {
    if (_uid == null) { _guestUyari(); return; }
    if (_post.documentId == null) return;
    _favAnimCtrl.forward(from: 0);
    try {
      final yeni = await _cache.toggleFavori(
        currentUserId: _uid!,
        postId: _post.documentId!,
      );
      if (mounted) {
        setState(() => _isFavorite = yeni);
        if (yeni) {
          KampusToast.basari('Favorilere eklendi');
        } else {
          KampusToast.bilgi('Favorilerden kaldırıldı', ikon: Icons.heart_broken_rounded);
        }
      }
    } catch (_) {
      if (mounted) {
        KampusToast.hata('İşlem tamamlanamadı', mesaj: 'Bağlantını kontrol edip tekrar dener misin?');
      }
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VİDEO TOGGLE
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _toggleVideo() async {
    if (_showingVideo) {
      if (_post.documentId != null) {
        VideoPlayerManager.instance.clearActive(_post.documentId!);
      }
      if (mounted) setState(() => _showingVideo = false);
      return;
    }
    setState(() => _isLoadingVideo = true);
    final urls = await _cache.getVideoUrls(_post.documentId ?? '');
    if (!mounted) return;
    if (urls.isEmpty) {
      setState(() => _isLoadingVideo = false);
      KampusToast.bilgi('Bu ilanda video yok', mesaj: 'İlan sahibi yalnızca fotoğraf eklemiş.');
      return;
    }
    setState(() {
      _videoUrls = urls;
      _isLoadingVideo = false;
      _showingVideo = true;
    });
    if (_post.documentId != null) {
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
    Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(
      userId: _post.userId ?? '',
      nereden: 'postProfili',
      kategori: _post.kategori,
    )));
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
    Navigator.push(context, MaterialPageRoute(builder: (_) => ImageDetailScreen(
      imageUrls: _post.gosterilecekResimler!,
      onizlemeUrls: _post.kartResimleri,
      initialIndex: index,
    )));
  }

  void _goFullscreenVideo(String url, Duration pos) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => FullscreenVideoScreen(
      videoUrl: url,
      playbackPosition: pos,
    )));
  }

  void _openOffer() {
    if (_uid == null) { _guestUyari(); return; }
    if (_isOwn) return;
    OfferBottomSheet.show(
      context: context,
      fiyatStr: _post.fiyat,
      kategori: _post.kategori ?? '',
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

  // ── Header ───────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _goProfile,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: context.kcSurf2,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _PostProfileAvatar(imageUrl: _profileImageUrl),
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
                              if (_post.userId == _kAdminUid)
                                const Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(Icons.verified_rounded,
                                      color: Color(0xFF1D9BF0), size: 15),
                                ),
                            ],
                          ),
                          Row(
                            children: [
                              Container(
                                width: 6, height: 6,
                                margin: const EdgeInsets.only(right: 4),
                                decoration: const BoxDecoration(
                                  color: AppColors.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  _post.tarihStr ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!_isOwn)
                      GestureDetector(
                        onTap: () => _goChat(),
                        child: Container(
                          width: 36, height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xFF15C0A4),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chat_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _openOptions,
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: context.kcSurf2,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: context.kcSub,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Medya Alanı ──────────────────────────────────────────────────────────
  Widget _buildMediaSection() {
    final tamamlandi = _post.tamamlandi;
    final medya = AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _showingVideo
              ? VideoPager(
                  key: _videoPagerKey,
                  videoUrls: _videoUrls,
                  onFullscreen: _goFullscreenVideo,
                  onClose: () => setState(() => _showingVideo = false),
                )
              : ImageSlider(
                  key: ValueKey(_post.documentId ?? ''),
                  // Akışta hafif sürümler (~60 KB); asılları 1–10 MB.
                  imageUrls: _post.kartResimleri,
                  yedekUrls: _post.gosterilecekResimler ?? const [],
                  videoResimUrls: _post.videoResim ?? [],
                  height: 360,
                  onImageTap: _goImageDetail,
                  onVideoThumbnailTap: _toggleVideo,
                ),
        );
    return Stack(
      children: [
        // Tamamlanan ilanın fotoğrafı hafifçe solar: tek bakışta "artık yok".
        if (tamamlandi && !_showingVideo)
          ColorFiltered(colorFilter: ilanTamamlandiFiltresi, child: medya)
        else
          medya,
        if (tamamlandi)
          Positioned(
            top: 12,
            left: 12,
            child: IlanTamamlandiRozeti(
              etiket: IlanMetinleri.tamamlandiEtiketi(
                  _post.paylasimTuru, _post.kayipTuru),
            ),
          ),
        if (_showVideoBtn)
          Positioned(
            bottom: 10,
            left: 10,
            child: GestureDetector(
              onTap: _isLoadingVideo ? null : _toggleVideo,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoadingVideo)
                      const SizedBox(
                        width: 12, height: 12,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    else
                      Icon(
                        _showingVideo
                            ? Icons.image_outlined
                            : Icons.play_circle_outline_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    const SizedBox(width: 4),
                    Text(
                      _isLoadingVideo
                          ? 'Yükleniyor...'
                          : _showingVideo
                              ? 'Fotoğrafları Gör'
                              : '▶ Video',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ── Favori Satırı ────────────────────────────────────────────────────────
  Widget _buildFavoriteRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Row(
        children: [
          GestureDetector(
            onTap: _toggleFavorite,
            child: Row(
              children: [
                ScaleTransition(
                  scale: _favScaleAnim,
                  child: Icon(
                    _isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: _isFavorite ? AppColors.error : AppColors.textMuted,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _isFavorite ? 'Favorilere Eklendi' : 'Favorilere Ekle',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _isFavorite ? AppColors.error : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (_showingVideo)
            GestureDetector(
              onTap: () {
                if (_videoUrls.isNotEmpty) {
                  _goFullscreenVideo(_videoUrls[0], Duration.zero);
                }
              },
              child: const Icon(
                Icons.fullscreen_rounded,
                size: 26,
                color: AppColors.textSecondary,
              ),
            ),
        ],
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

  // ── İçerik ───────────────────────────────────────────────────────────────
  Widget _buildContentSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fiyat / durum + tek dokunuşluk aksiyon (kendi ilanında aksiyon yok)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: _buildFiyatVeyaDurum()),
              if (_aksiyon case final aksiyon?) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: aksiyon.onTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1976D2),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x301976D2),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      aksiyon.etiket,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          // Açıklama — gerçek satır sayısına göre aç/kapat
          LayoutBuilder(
            builder: (ctx, constraints) {
              final span = TextSpan(children: [
                if (_userFirstName.isNotEmpty)
                  TextSpan(
                    text: '$_userFirstName ',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.kcText,
                    ),
                  ),
                TextSpan(
                  text: _post.aciklama ?? '',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.kcSub,
                    height: 1.4,
                  ),
                ),
              ]);

              final tp = TextPainter(
                text: span,
                maxLines: 3,
                textDirection: TextDirection.ltr,
              )..layout(maxWidth: constraints.maxWidth);

              final needsExpand = tp.didExceedMaxLines;

              return GestureDetector(
                onTap: needsExpand
                    ? () => setState(() => _isExpanded = !_isExpanded)
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      maxLines: _isExpanded ? null : 3,
                      overflow: (needsExpand && !_isExpanded)
                          ? TextOverflow.ellipsis
                          : TextOverflow.visible,
                      text: span,
                    ),
                    if (needsExpand)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _isExpanded
                              ? 'Devamını Gizle...'
                              : 'Devamını Gör...',
                          style: const TextStyle(
                            color: Color(0xFF1976D2),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          // Konum
          if (_post.konum != null && _post.konum!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: context.kcMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _post.konum!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.kcMuted,
                      ),
                    ),
                  ),
                  if (_post.konumLat != null && _post.konumLng != null) ...[
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => _openMaps(_post),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _post.isKayipEsya
                              ? const Color(0xFFFFF7ED)
                              : const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _post.isKayipEsya
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFFC7D2FE),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.map_rounded,
                              size: 11,
                              color: _post.isKayipEsya
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFF4F46E5),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Haritada Gör',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _post.isKayipEsya
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFF4F46E5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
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

// ── Profil Avatarı ────────────────────────────────────────────────────────────
class _PostProfileAvatar extends StatelessWidget {
  const _PostProfileAvatar({this.imageUrl});
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl != null && imageUrl!.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl      : imageUrl!,
        memCacheWidth : 84,
        memCacheHeight: 84,
        imageBuilder  : (context, imageProvider) => CircleAvatar(
          radius          : 21,
          backgroundImage : imageProvider,
          backgroundColor : AppColors.accentSoft,
        ),
        placeholder: (context, url) => const CircleAvatar(
          radius         : 21,
          backgroundColor: AppColors.accentSoft,
          child          : CircularProgressIndicator(strokeWidth: 2),
        ),
        errorWidget: (context, url, error) => const CircleAvatar(
          radius         : 21,
          backgroundColor: AppColors.accentSoft,
          child          : Icon(Icons.person_rounded, size: 22, color: AppColors.accent),
        ),
      );
    }
    return const CircleAvatar(
      radius: 21,
      backgroundColor: AppColors.accentSoft,
      child: Icon(Icons.person_rounded, size: 22, color: AppColors.accent),
    );
  }
}