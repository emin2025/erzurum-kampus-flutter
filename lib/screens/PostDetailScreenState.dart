import 'dart:async';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/FullscreenVideoScreen.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/ImageSlider.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/MapViewScreen.dart';
import 'package:erzurum_kampus/screens/PostOptionsBottomSheet.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/VideoPagerState.dart';
import 'package:erzurum_kampus/screens/VideoPlayerManager.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _kNavy  = Color(0xFF1E1B4B);
const _kSlate = Color(0xFF64748B);
const _kIce   = Color(0xFFF4F6FA);
const _kCard  = Colors.white;

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    this.postId,
    this.post,
    this.currentUserId,
  }) : assert(postId != null || post != null, 'postId veya post gerekli');

  final String? postId;
  final Post?   post;
  final String? currentUserId;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen>
    with TickerProviderStateMixin {

  final _cache = PostCacheService.instance;

  // ── Post verisi ───────────────────────────────────────────────────────────
  Post?   _post;
  bool    _isLoading = true;
  String? _loadError;

  // ── Kullanıcı bilgisi ─────────────────────────────────────────────────────
  String? _profileImageUrl;
  String  _username      = '';
  String  _userFirstName = '';

  // ── Favori ────────────────────────────────────────────────────────────────
  bool _isFavorite = false;
  late final AnimationController _favAnim;
  late final Animation<double>   _favScale;

  // ── Medya ─────────────────────────────────────────────────────────────────
  bool         _showingVideo = false;
  bool         _videoLoading = false;
  List<String> _videoUrls   = [];
  final GlobalKey<VideoPagerState> _videoPagerKey = GlobalKey();

  // ── Açıklama toggle ───────────────────────────────────────────────────────
  bool _expanded = false;

  // ── Giriş animasyonu ─────────────────────────────────────────────────────
  late final AnimationController _entryAnim;
  late final Animation<double>   _entryFade;
  late final Animation<Offset>   _entrySlide;

  // ── Scroll ────────────────────────────────────────────────────────────────
  final ScrollController _scroll = ScrollController();

  // ── Durum (Satıldı ⇄ yeniden yayında) ─────────────────────────────────────
  StreamSubscription<IlanOlayi>? _olayAboneligi;
  bool _durumIsleniyor = false;

  // ── Getters ───────────────────────────────────────────────────────────────
  String? get _uid => widget.currentUserId ?? FirebaseAuth.instance.currentUser?.uid;

  /// PostCard ile aynı mantık:
  /// _uid null ise ziyaretçi → kendi ilanı sayılmaz.
  /// _uid doluysa ve post.userId ile eşleşiyorsa kendi ilanı.
  bool get _isOwn => _uid != null && _uid == _post?.userId;

  // ══════════════════════════════════════════════════════════════════════════
  //  LIFECYCLE
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();

    _favAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _favScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.4), weight: 20),
      TweenSequenceItem(
          tween: Tween(begin: 0.4, end: 1.35)
              .chain(CurveTween(curve: Curves.elasticOut)),
          weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0), weight: 20),
    ]).animate(_favAnim);

    _entryAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _entryFade  = CurvedAnimation(parent: _entryAnim, curve: Curves.easeOut);
    _entrySlide = Tween<Offset>(
            begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _entryAnim, curve: Curves.easeOutCubic));

    _scroll.addListener(() => setState(() {}));

    if (widget.post != null) {
      _post      = widget.post;
      _isLoading = false;
      _afterLoad();
    } else {
      _loadFromFirestore();
    }
    _olayAboneligi = IlanOlaylari.akis.listen(_ilanOlayi);
  }

  void _ilanOlayi(IlanOlayi olay) {
    final post = _post;
    if (!mounted || post == null || olay.postId != post.documentId) return;
    if (olay case IlanDegisti(:final durum?) when durum != post.durum) {
      setState(() => post.durum = durum);
    }
  }

  @override
  void dispose() {
    _olayAboneligi?.cancel();
    _favAnim.dispose();
    _entryAnim.dispose();
    _scroll.dispose();
    if (_post?.documentId != null) {
      VideoPlayerManager.instance.clearActive(_post!.documentId!);
    }
    super.dispose();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VERİ YÜKLEME
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _loadFromFirestore() async {
    try {
      if (widget.postId == null || widget.postId!.trim().isEmpty) {
        if (mounted) setState(() { _isLoading = false; _loadError = 'Geçersiz İlan ID.'; });
        return;
      }
      final snap = await FirebaseFirestore.instance
          .collection('Posts')
          .doc(widget.postId!.trim())
          .get()
          .timeout(const Duration(seconds: 10),
              onTimeout: () => throw Exception('Firebase yanıt vermedi.'));

      if (!snap.exists) {
        if (mounted) setState(() { _isLoading = false; _loadError = 'İlan bulunamadı.'; });
        return;
      }

      final post = Post.fromMap(Map<String, dynamic>.from(snap.data()!), snap.id);
      if (post == null) {
        if (mounted) setState(() { _isLoading = false; _loadError = 'İlan verisi okunamadı.'; });
        return;
      }

      if (mounted) {
        setState(() { _post = post; _isLoading = false; });
        _afterLoad();
      }
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _loadError = 'Bağlantı hatası oluştu.'; });
    }
  }

  void _afterLoad() {
    _loadProfileImage();
    _loadUsername();
    _loadFavoriteStatus();
    _entryAnim.forward();
  }

  Future<void> _loadProfileImage() async {
    if (_post?.userId == null) return;
    final url = await _cache.getProfilUrl(_post!.userId!);
    if (mounted) setState(() => _profileImageUrl = url);
  }

  Future<void> _loadUsername() async {
    if (_post?.userId == null) return;
    final info = await _cache.getKullaniciAdi(_post!.userId!);
    if (mounted && info != null) {
      setState(() { _username = info.tamAd; _userFirstName = info.adKucuk; });
    }
  }

  Future<void> _loadFavoriteStatus() async {
    if (_uid == null || _post?.documentId == null) return;
    final v = await _cache.isFavori(
        currentUserId: _uid!, postId: _post!.documentId!);
    if (mounted) setState(() => _isFavorite = v);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  AKSIYONLAR — PostCard ile birebir aynı mantık
  // ══════════════════════════════════════════════════════════════════════════

  /// Ziyaretçi (uid==null) uyarısı — PostCard._guestUyari() karşılığı
  void _guestUyari() => KampusToast.bilgi(
        'Önce giriş yapman gerekiyor',
        mesaj: 'Giriş yaptıktan sonra mesaj atabilir ve ilanları favorilerine ekleyebilirsin.',
      );

  Future<void> _toggleFavorite() async {
    // PostCard._toggleFavorite() ile birebir aynı
    if (_uid == null) { _guestUyari(); return; }
    if (_post?.documentId == null) return;
    _favAnim.forward(from: 0);
    try {
      final yeni = await _cache.toggleFavori(
          currentUserId: _uid!, postId: _post!.documentId!);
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

  Future<void> _toggleVideo() async {
    if (_showingVideo) {
      if (_post?.documentId != null) {
        VideoPlayerManager.instance.clearActive(_post!.documentId!);
      }
      if (mounted) setState(() => _showingVideo = false);
      return;
    }
    setState(() => _videoLoading = true);
    final urls = await _cache.getVideoUrls(_post?.documentId ?? '');
    if (!mounted) return;
    if (urls.isEmpty) {
      setState(() => _videoLoading = false);
      KampusToast.bilgi('Bu ilanda video yok', mesaj: 'İlan sahibi yalnızca fotoğraf eklemiş.');
      return;
    }
    setState(() { _videoUrls = urls; _videoLoading = false; _showingVideo = true; });
    if (_post?.documentId != null) {
      VideoPlayerManager.instance.setActive(
        postId: _post!.documentId!,
        pauseCallback: () {
          if (mounted && _showingVideo) {
            _videoPagerKey.currentState?.pause();
            setState(() => _showingVideo = false);
          }
        },
      );
    }
  }

  /// PostCard._goChat() karşılığı:
  /// Ziyaretçi → uyarı, kendi ilanı → hiçbir şey yapma, başkasının → chat aç.
  /// Sohbete ilan kartı da eklenir; karşı taraf hangi ilandan yazıldığını görür.
  void _openChat({String? teklifMesaj}) {
    if (_uid == null)  { _guestUyari(); return; }
    if (_isOwn)        return; // kendi ilanına mesaj atmaz
    final post = _post;
    if (post == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ChatScreen(
        hedefUserId: post.userId ?? '',
        kategori: post.kategori,
        teklifMesaj: teklifMesaj,
        teklifPostId: post.documentId,
        teklifPostBaslik: post.aciklama,
        teklifPostResim: IlanMetinleri.kapakResmi(post),
        teklifPostFiyat: IlanMetinleri.sohbetFiyati(post),
        teklifPostTuru: post.paylasimTuru,
      ),
    ));
  }

  /// PostCard._goProfile() karşılığı
  void _openProfile() {
    if (_uid == null) { _guestUyari(); return; }
    if (_post?.userId == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ProfileScreen(
        userId: _post!.userId!,
        nereden: 'postProfili',
        kategori: _post?.kategori,
      ),
    ));
  }

  void _openImageDetail(int index) {
    if (_post?.gosterilecekResimler?.isEmpty ?? true) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ImageDetailScreen(
        imageUrls: _post!.gosterilecekResimler!,
        onizlemeUrls: _post!.kartResimleri,
        initialIndex: index,
      ),
    ));
  }

  /// PostCard._openOffer() karşılığı:
  /// Ziyaretçi → uyarı, kendi ilanı → hiçbir şey, başkasının → teklif sheet
  void _openOffer() {
    if (_uid == null) { _guestUyari(); return; }
    if (_isOwn)       return;
    OfferBottomSheet.show(
      context: context,
      fiyatStr: _post?.fiyat,
      kategori: _post?.kategori ?? '',
      onOfferSelected: (msg) => _openChat(teklifMesaj: msg),
    );
  }

  Future<void> _openOptions() async {
    final post = _post;
    if (post == null) return;
    final sonuc = await PostOptionsBottomSheet.show(
      context: context,
      postId:       post.documentId ?? '',
      isOwner:      _isOwn,
      ownerId:      post.userId ?? '',
      kategori:     post.kategori,
      postTitle:    post.aciklama,
      paylasimTuru: post.paylasimTuru,
      kayipTuru:    post.kayipTuru,
      durum:        post.durum,
    );
    if (!mounted) return;
    switch (sonuc) {
      // İlan artık yok ya da sahibi engellendi: bu sayfada kalmanın anlamı yok.
      case PostSecenekSonucu.silindi:
      case PostSecenekSonucu.engellendi:
        Navigator.of(context).pop();
      case PostSecenekSonucu.duzenlendi:
        await _yenidenYukle();
      case PostSecenekSonucu.durumDegisti: // olay dinleyicisi günceller
      case null:
        break;
    }
  }

  /// İlan sahibinin alt çubuktaki "Satıldı olarak işaretle" / "Yeniden
  /// Yayına Al" düğmesi.
  Future<void> _durumuDegistir(Post post) async {
    if (_durumIsleniyor || post.documentId == null) return;
    final id = post.documentId!;
    if (post.tamamlandi) {
      setState(() => _durumIsleniyor = true);
      await IlanDurumAkisi.yenidenAc(id);
    } else {
      await IlanDurumAkisi.tamamla(
        context,
        postId: id,
        paylasimTuru: post.paylasimTuru,
        kayipTuru: post.kayipTuru,
        onaylandi: () {
          if (mounted) setState(() => _durumIsleniyor = true);
        },
      );
    }
    if (mounted) setState(() => _durumIsleniyor = false);
  }

  /// Düzenlemeden sonra ilanı sessizce tazeler; olmazsa eski hâli kalır.
  Future<void> _yenidenYukle() async {
    final id = _post?.documentId ?? widget.postId;
    if (id == null || id.isEmpty) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('Posts')
          .doc(id)
          .get()
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final data = snap.data();
      if (data == null) {
        Navigator.of(context).pop();
        return;
      }
      final post = Post.fromMap(Map<String, dynamic>.from(data), snap.id);
      if (post == null) return;
      // Videolar değişmiş olabilir: açık oynatıcıyı kapat, yenisi istenince yüklensin.
      if (_showingVideo) VideoPlayerManager.instance.clearActive(id);
      setState(() {
        _post = post;
        _showingVideo = false;
        _videoUrls = [];
      });
    } catch (e) {
      debugPrint('İlan yenilenemedi: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _kIce,
        body: _isLoading
            ? _buildLoadingState()
            : _loadError != null
                ? _buildErrorState()
                : _buildContent(),
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Scaffold(
      backgroundColor: _kIce,
      body: Center(
        child: CircularProgressIndicator(color: AppColors.accent, strokeWidth: 2.5),
      ),
    );
  }

  Widget _buildErrorState() {
    return Scaffold(
      backgroundColor: _kIce,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 64, color: AppColors.textMuted),
            const SizedBox(height: 16),
            Text(_loadError!,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 15)),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Geri Dön'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final post      = _post!;
    final showFiyat = post.paylasimTuru != 'Bağış' &&
                      post.paylasimTuru != 'Kayıp Eşya';

    return Stack(
      children: [
        CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              expandedHeight: 340,
              pinned: true,
              backgroundColor: _kNavy,
              elevation: 0,
              automaticallyImplyLeading: false,
              flexibleSpace: FlexibleSpaceBar(
                background: _buildHeroMedia(post),
                collapseMode: CollapseMode.parallax,
              ),
              leading: _buildBackButton(),
              actions: [_buildOptionsButton()],
            ),
            SliverToBoxAdapter(
              child: FadeTransition(
                opacity: _entryFade,
                child: SlideTransition(
                  position: _entrySlide,
                  child: Column(
                    children: [
                      _buildPriceStrip(post, showFiyat),
                      if (post.tamamlandi) _buildTamamlandiKarti(post),
                      _buildOwnerCard(post),
                      if (post.paylasimTuru == 'Kayıp Eşya' && !post.tamamlandi)
                        _buildKayipBanner(post),
                      _buildDescriptionCard(post),
                      if (post.konum != null && post.konum!.isNotEmpty)
                        _buildLocationCard(post),
                      if (post.etiketler != null && post.etiketler!.isNotEmpty)
                        _buildTagsCard(post),
                      _buildMetaCard(post),
                      const SizedBox(height: 110),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (post.konumLat != null && post.konumLng != null)
          Positioned(
            right: 20,
            bottom: MediaQuery.of(context).padding.bottom + 88,
            child: _buildMapFAB(post),
          ),
        Positioned(
          bottom: 0, left: 0, right: 0,
          child: _buildStickyBar(post, showFiyat),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  HERO MEDYA
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildHeroMedia(Post post) {
    final hasVideo = post.videoResim?.isNotEmpty ?? false;
    return Stack(
      fit: StackFit.expand,
      children: [
        _showingVideo
            ? VideoPager(
                key: _videoPagerKey,
                videoUrls: _videoUrls,
                onFullscreen: (url, pos) => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => FullscreenVideoScreen(
                            videoUrl: url, playbackPosition: pos))),
                onClose: () => setState(() => _showingVideo = false),
              )
            : _soluk(
                post.tamamlandi,
                ImageSlider(
                  key: ValueKey(post.documentId ?? ''),
                  // Akıştakiyle aynı hafif sürümler: önbellekten anında açılır.
                  imageUrls: post.kartResimleri,
                  yedekUrls: post.gosterilecekResimler ?? const [],
                  videoResimUrls: post.videoResim ?? [],
                  height: 340,
                  onImageTap: _openImageDetail,
                  onVideoThumbnailTap: _toggleVideo,
                ),
              ),

        // Üst gradient (geri & options butonları için)
        Positioned(
          top: 0, left: 0, right: 0,
          child: Container(
            height: 100,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xDD1E1B4B), Colors.transparent],
              ),
            ),
          ),
        ),

        // İlan türü etiketi (sol alt) + tamamlandıysa rozeti
        Positioned(
          bottom: 16, left: 16,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TypePill(paylasimTuru: post.paylasimTuru ?? ''),
              if (post.tamamlandi) ...[
                const SizedBox(width: 8),
                IlanTamamlandiRozeti(
                  etiket: IlanMetinleri.tamamlandiEtiketi(
                      post.paylasimTuru, post.kayipTuru),
                  buyuk: true,
                ),
              ],
            ],
          ),
        ),

        // Video geçiş butonu (sağ alt) — sadece video varsa göster
        if (hasVideo || _showingVideo)
          Positioned(
            bottom: 16, right: 16,
            child: GestureDetector(
              onTap: _videoLoading ? null : _toggleVideo,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    color: Colors.black38,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_videoLoading)
                          const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        else
                          Icon(
                            _showingVideo
                                ? Icons.image_outlined
                                : Icons.play_circle_outline_rounded,
                            color: Colors.white, size: 16,
                          ),
                        const SizedBox(width: 6),
                        Text(
                          _videoLoading
                              ? 'Yükleniyor...'
                              : _showingVideo
                                  ? 'Fotoğraflar'
                                  : '▶ Video',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBackButton() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              width: 38, height: 38,
              color: Colors.black26,
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  color: Colors.white, size: 18),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptionsButton() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: GestureDetector(
        onTap: _openOptions,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              width: 38, height: 38,
              color: Colors.black26,
              child: const Icon(Icons.more_vert_rounded,
                  color: Colors.white, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  İÇERİK KARTLARI
  // ══════════════════════════════════════════════════════════════════════════

  // ── Fiyat bandı ──────────────────────────────────────────────────────────
  Widget _buildPriceStrip(Post post, bool showFiyat) {
    final price = _priceLabel(post);
    return Container(
      color: _kCard,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.kategori != null)
            Row(
              children: [
                Text(post.kategori!,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent)),
                if (post.altKategori != null) ...[
                  const Icon(Icons.chevron_right,
                      size: 14, color: AppColors.textMuted),
                  Text(post.altKategori!,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textMuted)),
                ],
              ],
            ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showFiyat) ...[
                Text(price,
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: post.tamamlandi ? _kSlate : AppColors.success,
                        decoration: post.tamamlandi ? TextDecoration.lineThrough : null,
                        decorationColor: _kSlate,
                        letterSpacing: -1)),
                const Spacer(),
                // Teklif Ver: başkasının ve hâlâ satıştaki ilanında
                if (!_isOwn && !post.tamamlandi)
                  GestureDetector(
                    onTap: _openOffer,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [Color(0xFF1976D2), Color(0xFF1D4ED8)]),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x401D4ED8),
                              blurRadius: 12,
                              offset: Offset(0, 4))
                        ],
                      ),
                      child: const Text('Teklif Ver',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13)),
                    ),
                  ),
              ] else ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: post.paylasimTuru == 'Bağış' || post.tamamlandi
                        ? AppColors.successSoft
                        : AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(price,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: post.paylasimTuru == 'Bağış' || post.tamamlandi
                              ? AppColors.success
                              : AppColors.warning)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── Kullanıcı kartı ───────────────────────────────────────────────────────
  Widget _buildOwnerCard(Post post) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: _cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // Avatar → profile git (PostCard._goProfile mantığı)
            GestureDetector(
              onTap: _openProfile,
              child: _buildAvatar(),
            ),
            const SizedBox(width: 14),
            // İsim + tarih → profile git
            Expanded(
              child: GestureDetector(
                onTap: _openProfile,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _username.isNotEmpty ? _username : 'Kullanıcı',
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _kNavy),
                    ),
                    const SizedBox(height: 2),
                    Row(children: [
                      Container(
                        width: 6, height: 6,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: const BoxDecoration(
                            color: AppColors.success, shape: BoxShape.circle),
                      ),
                      Expanded(
                        child: Text(post.tarihStr ?? '',
                            style: const TextStyle(
                                fontSize: 12, color: _kSlate)),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            // Chat butonu: PostCard ile aynı — sadece başkasının ilanıysa göster
            if (!_isOwn)
              GestureDetector(
                onTap: () => _openChat(),
                child: Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [Color(0xFF15C0A4), Color(0xFF0EA5E9)]),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x4015C0A4),
                          blurRadius: 10,
                          offset: Offset(0, 4))
                    ],
                  ),
                  child: const Icon(Icons.chat_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    if (_profileImageUrl != null &&
        _profileImageUrl!.startsWith('http')) {
      return CircleAvatar(
        radius: 24,
        backgroundImage: NetworkImage(_profileImageUrl!),
        backgroundColor: AppColors.accentSoft,
      );
    }
    return CircleAvatar(
      radius: 24,
      backgroundColor: AppColors.accentSoft,
      child: Text(
        _username.isNotEmpty ? _username[0].toUpperCase() : '?',
        style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.accent,
            fontSize: 18),
      ),
    );
  }

  // ── Tamamlandı kartı ──────────────────────────────────────────────────────
  // Sahibine nerede durduğunu ve geri alma yolunu, ziyaretçiye ilanın artık
  // aktif olmadığını söyler.
  Widget _buildTamamlandiKarti(Post post) {
    final etiket = IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru);
    final tarih = post.tamamlanmaTarihi;
    final ne = tarih == null ? '' : ' (${_gunOnce(tarih)})';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: _isOwn
          ? KampusIpucu(
              ton: KampusTon.basari,
              ikon: Icons.check_circle_rounded,
              baslik: 'İlanın "$etiket" olarak işaretli$ne',
              mesaj: 'Akışta görünmüyor; profilinde rozetiyle duruyor. '
                  'Yanlışlıkla işaretlediysen yeniden yayına alabilirsin.',
              aksiyonlar: [
                KampusIpucuAksiyonu(
                  etiket: 'Yeniden Yayına Al',
                  ikon: Icons.replay_rounded,
                  onTap: () => _durumuDegistir(post),
                ),
              ],
            )
          : KampusIpucu(
              ton: KampusTon.basari,
              ikon: Icons.check_circle_rounded,
              baslik: IlanMetinleri.tamamlandiBasligi(post.paylasimTuru, post.kayipTuru) + ne,
              mesaj: post.isKayipEsya
                  ? 'Bu ilan artık aktif değil. Yardım etmek isteyen herkese teşekkürler.'
                  : 'Bu ilan artık aktif değil. Benzer ilanlar için akışa göz atabilirsin.',
            ),
    );
  }

  static String _gunOnce(DateTime t) {
    final gun = DateTime.now().difference(t).inDays;
    return switch (gun) {
      <= 0 => 'bugün',
      1 => 'dün',
      < 30 => '$gun gün önce',
      _ => '${gun ~/ 30} ay önce',
    };
  }

  // ── Kayıp Eşya özel banner ────────────────────────────────────────────────
  // Bulunan eşyada sahibine, kaybolan eşyada görene seslenir.
  Widget _buildKayipBanner(Post post) {
    final maskeli = IlanMetinleri.maskeliIsim(post.kayipEsyaSahibi);
    final (IconData ikon, String baslik, String metin) = switch (post.kayipTuru) {
      'buldum' when _isOwn => (
          Icons.inventory_2_rounded,
          'Bulduğun eşyanın ilanı',
          'Eşyayı sahibine ulaştırınca ilanını kaldırabilirsin. İyiliğin için teşekkürler.',
        ),
      'buldum' => (
          Icons.inventory_2_rounded,
          'Bu eşya bulundu, sahibini arıyor',
          maskeli.isNotEmpty
              ? 'Üzerinde "$maskeli" yazıyor. Senin ise ilan sahibine yaz; eşyayı tarif etmen teslimi kolaylaştırır.'
              : 'Eşya senin mi? İlan sahibine yaz; eşyayı tarif etmen teslimi kolaylaştırır.',
        ),
      'kaybettim' when _isOwn => (
          Icons.search_rounded,
          'Kayıp eşya ilanın yayında',
          'Bildirimlerini açık tut; eşyanı gören ya da bulan biri sana hemen yazabilir.',
        ),
      'kaybettim' => (
          Icons.search_rounded,
          'Bu eşya kayıp, sahibi arıyor',
          'Gördüysen ya da bulduysan ilan sahibine yazman onu çok sevindirir.',
        ),
      _ => (
          Icons.search_rounded,
          'Kayıp Eşya İlanı',
          'Bu eşyayı gördüyseniz lütfen ilan sahibiyle iletişime geçin.',
        ),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF8E1), Color(0xFFFFF0C0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.warning.withValues(alpha: 0.12),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(ikon, color: AppColors.warning, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(baslik,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF7A4F00))),
                const SizedBox(height: 4),
                Text(
                  metin,
                  style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9A6F00),
                      height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Açıklama kartı ────────────────────────────────────────────────────────
  Widget _buildDescriptionCard(Post post) {
    final aciklama    = post.aciklama ?? '';
    final needsExpand = aciklama.length > 200;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: _cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bölüm başlığı
            Row(
              children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.description_outlined,
                      size: 16, color: AppColors.accent),
                ),
                const SizedBox(width: 10),
                const Text('Açıklama',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kNavy,
                        letterSpacing: 0.3)),
              ],
            ),
            const SizedBox(height: 14),
            // Sabit minimum yükseklikli açıklama alanı
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 120),
              child: aciklama.isEmpty
                  ? const Center(
                      child: Text('Açıklama girilmemiş.',
                          style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                              fontStyle: FontStyle.italic)),
                    )
                  : RichText(
                      maxLines: _expanded ? null : 5,
                      overflow:
                          _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                      text: TextSpan(children: [
                        if (_userFirstName.isNotEmpty)
                          TextSpan(
                            text: '$_userFirstName  ',
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _kNavy),
                          ),
                        TextSpan(
                          text: aciklama,
                          style: const TextStyle(
                              fontSize: 14, color: _kSlate, height: 1.65),
                        ),
                      ]),
                    ),
            ),
            if (needsExpand) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _expanded ? 'Daha az göster' : 'Devamını gör',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: AppColors.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Konum kartı ───────────────────────────────────────────────────────────
  Widget _buildLocationCard(Post post) {
    final hasCoords = post.konumLat != null && post.konumLng != null;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: _cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.errorSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.location_on_rounded,
                      color: AppColors.error, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Konum',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSlate,
                              letterSpacing: 0.5)),
                      const SizedBox(height: 4),
                      Text(post.konum!,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _kNavy)),
                      if (hasCoords) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.gps_fixed_rounded,
                                  size: 11, color: AppColors.accent),
                              const SizedBox(width: 4),
                              Text(
                                '${post.konumLat!.toStringAsFixed(5)}°N, '
                                '${post.konumLng!.toStringAsFixed(5)}°E',
                                style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.accent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            // Haritada Aç butonu — sadece koordinat varsa
            if (hasCoords) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _openMaps(post),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.30),
                          blurRadius: 12,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.map_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Text('Haritada Aç',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Floating harita FAB ───────────────────────────────────────────────────
  Widget _buildMapFAB(Post post) {
    final isKayip = post.paylasimTuru == 'Kayıp Eşya';
    final gradientColors = isKayip
        ? [const Color(0xFFF59E0B), const Color(0xFFEF4444)]
        : [const Color(0xFF4F46E5), const Color(0xFF7C3AED)];
    final shadowColor = isKayip
        ? const Color(0xFFF59E0B)
        : const Color(0xFF6366F1);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: GestureDetector(
        onTap: () => _openMaps(post),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                  color: shadowColor.withValues(alpha: 0.55),
                  blurRadius: 22,
                  spreadRadius: 2,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.map_rounded,
                    color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              const Text('Haritada Gör',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Harita aç ────────────────────────────────────────────────────────────
  void _openMaps(Post post) {
    if (post.konumLat == null || post.konumLng == null) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => MapViewScreen(
        lat: post.konumLat!,
        lng: post.konumLng!,
        label: post.konum ?? 'Konum',
        isKayipEsya: post.paylasimTuru == 'Kayıp Eşya',
      ),
    ));
  }

  // ── Etiketler kartı — yeniden tasarlandı ─────────────────────────────────
  Widget _buildTagsCard(Post post) {
    final tags = post.etiketler!;
    return _sectionCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Başlık satırı: ikon + yazı
          Row(
            children: const [
              Icon(Icons.local_offer_rounded,
                  size: 14, color: AppColors.accent),
              SizedBox(width: 6),
              Text('Etiketler',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                      letterSpacing: 0.3)),
            ],
          ),
          const SizedBox(height: 12),
          // Etiket pilleri — yatayda kaydırılabilir tek satır
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: tags.asMap().entries.map((entry) {
                return Padding(
                  padding: EdgeInsets.only(
                      right: entry.key < tags.length - 1 ? 8 : 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.15),
                          width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('#',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.accent.withValues(alpha: 0.6))),
                        Text(entry.value,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accent)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  // ── Meta kart ─────────────────────────────────────────────────────────────
  Widget _buildMetaCard(Post post) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: _cardDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bölüm başlığı
            Row(
              children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.info_outline_rounded,
                      size: 16, color: _kNavy),
                ),
                const SizedBox(width: 10),
                const Text('İlan Detayları',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kNavy,
                        letterSpacing: 0.3)),
              ],
            ),
            const SizedBox(height: 16),
            _metaRow(Icons.category_outlined, 'Kategori', post.kategori ?? '-'),
            if (post.altKategori != null) ...[
              _metaDivider(),
              _metaRow(Icons.subdirectory_arrow_right_rounded,
                  'Alt Kategori', post.altKategori!),
            ],
            if (post.universite != null) ...[
              _metaDivider(),
              _metaRow(Icons.school_outlined, 'Üniversite', post.universite!),
            ],
            if (post.esyaDurumu != null && post.esyaDurumu!.isNotEmpty) ...[
              _metaDivider(),
              _metaRow(Icons.star_outline_rounded, 'Eşya Durumu',
                  post.esyaDurumu!),
            ],
            if (post.hedefKitle != null) ...[
              _metaDivider(),
              _metaRow(Icons.people_alt_outlined, 'Hedef Kitle',
                  post.hedefKitle!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metaDivider() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Divider(height: 1, color: Color(0xFFEEF0F4)),
      );

  Widget _metaRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Container(
          width: 32, height: 32,
          decoration: BoxDecoration(
            color: const Color(0xFFF4F6FA),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 15, color: _kSlate),
        ),
        const SizedBox(width: 12),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: _kSlate, fontWeight: FontWeight.w500)),
        const Spacer(),
        Text(value,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kNavy)),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  STICKY ALT BAR
  //  PostCard mantığı:
  //  • Kendi ilanı → "Bu sizin ilanınız" etiketi (mesaj butonu yok)
  //  • Başkasının  → "Satıcıyla İletişime Geç" butonu
  //  • Ziyaretçi  → butona tıklayınca guestUyari
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildStickyBar(Post post, bool showFiyat) {
    final isKayip = post.paylasimTuru == 'Kayıp Eşya';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              offset: const Offset(0, -4))
        ],
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.of(context).padding.bottom + 16),
      child: Row(
        children: [
          // Favori butonu
          GestureDetector(
            onTap: _toggleFavorite,
            child: ScaleTransition(
              scale: _favScale,
              child: Container(
                width: 52, height: 52,
                decoration: BoxDecoration(
                  color: _isFavorite
                      ? AppColors.errorSoft
                      : AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isFavorite
                        ? AppColors.error.withValues(alpha: 0.3)
                        : AppColors.border,
                  ),
                ),
                child: Icon(
                  _isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: _isFavorite ? AppColors.error : _kSlate,
                  size: 22,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          Expanded(
            child: _isOwn
                ? _buildSahipEylemi(post)
                : _buildContactBtn(post, isKayip: isKayip),
          ),
        ],
      ),
    );
  }

  /// Sahibinin alt çubuğu: ilanın sonraki adımı tek dokunuşta.
  /// Aktifken "Satıldı olarak işaretle", tamamlandıysa "Yeniden Yayına Al".
  Widget _buildSahipEylemi(Post post) {
    final tamamlandi = post.tamamlandi;
    final etiket = tamamlandi
        ? 'Yeniden Yayına Al'
        : IlanMetinleri.tamamlaEylemi(post.paylasimTuru, post.kayipTuru);
    final renk = tamamlandi ? AppColors.accent : Colors.white;
    return Semantics(
      button: true,
      label: etiket,
      child: GestureDetector(
        onTap: _durumIsleniyor ? null : () => _durumuDegistir(post),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: const Cubic(0.25, 1, 0.5, 1),
          height: 52,
          decoration: BoxDecoration(
            color: tamamlandi ? AppColors.accentSoft : null,
            gradient: tamamlandi
                ? null
                : const LinearGradient(
                    colors: [Color(0xFF047857), Color(0xFF0369A1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            borderRadius: BorderRadius.circular(16),
            border: tamamlandi
                ? Border.all(color: AppColors.accent.withValues(alpha: 0.2))
                : null,
            boxShadow: tamamlandi
                ? null
                : [
                    BoxShadow(
                      color: const Color(0xFF047857).withValues(alpha: 0.32),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_durumIsleniyor)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: renk),
                )
              else
                Icon(
                  tamamlandi ? Icons.replay_rounded : Icons.check_circle_rounded,
                  color: renk,
                  size: 20,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  etiket,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: renk,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactBtn(Post post, {bool isKayip = false}) {
    final bitti = post.tamamlandi;
    final List<Color> gradientColors = bitti
        ? [const Color(0xFF475569), const Color(0xFF334155)]
        : isKayip
            ? [const Color(0xFFF59E0B), const Color(0xFFD97706)]
            : [_kNavy, const Color(0xFF312E81)];
    final Color shadowColor = bitti
        ? const Color(0x33334155)
        : isKayip
            ? const Color(0x60F59E0B)
            : _kNavy.withValues(alpha: 0.35);
    final (IconData btnIcon, String btnLabel) = switch (post) {
      _ when bitti             => (Icons.chat_bubble_outline_rounded, 'İlan Sahibine Yaz'),
      _ when post.bulunanEsya  => (Icons.waving_hand_rounded, 'Bu Eşya Benim, Yaz'),
      _ when post.kaybolanEsya => (Icons.volunteer_activism_rounded, 'Gördüm / Buldum, Yaz'),
      _ when isKayip           => (Icons.volunteer_activism_rounded, 'Sahibiyle İletişime Geç'),
      _ when post.isBagis      => (Icons.chat_bubble_outline_rounded, 'İlan Sahibine Yaz'),
      _                        => (Icons.chat_bubble_outline_rounded, 'Satıcıyla İletişime Geç'),
    };

    return GestureDetector(
      onTap: () => _openChat(teklifMesaj: bitti ? null : IlanMetinleri.ilkMesaj(post)),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: shadowColor,
                blurRadius: 14,
                offset: const Offset(0, 5))
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(btnIcon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Text(btnLabel,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  YARDIMCI
  // ══════════════════════════════════════════════════════════════════════════

  static Widget _soluk(bool soluk, Widget child) =>
      soluk ? ColorFiltered(colorFilter: ilanTamamlandiFiltresi, child: child) : child;

  String _priceLabel(Post post) {
    if (post.tamamlandi && (post.isBagis || post.isKayipEsya)) {
      return IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru);
    }
    if (post.paylasimTuru == 'Bağış') return 'Ücretsiz';
    if (post.paylasimTuru == 'Kayıp Eşya') {
      if (post.bulunanEsya) return 'Sahibini Arıyor';
      if (post.kaybolanEsya) return 'Aranıyor';
      return 'Kayıp İlanı';
    }
    // "1500" → "1.500 ₺" (okunamayan eski kayıtlar olduğu gibi gösterilir)
    return IlanMetinleri.fiyat(post.fiyat) ?? 'Fiyat belirtilmedi';
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      );

  Widget _sectionCard(
      {required Widget child, EdgeInsets margin = EdgeInsets.zero}) {
    return Container(
      margin: margin,
      decoration: _cardDecoration(),
      child: Padding(padding: const EdgeInsets.all(18), child: child),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Tip Pill
// ═════════════════════════════════════════════════════════════════════════════

class _TypePill extends StatelessWidget {
  const _TypePill({required this.paylasimTuru});
  final String paylasimTuru;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color text, String label, IconData icon) =
        switch (paylasimTuru) {
      'İkinci El Eşya' => (
          AppColors.tagBlueBg,
          AppColors.tagBlueText,
          'İkinci El',
          Icons.sell_rounded
        ),
      'Kayıp Eşya' => (
          AppColors.warningSoft,
          AppColors.warning,
          'Kayıp Eşya',
          Icons.search_rounded
        ),
      'Bağış' => (
          AppColors.successSoft,
          AppColors.success,
          'Bağış',
          Icons.volunteer_activism_rounded
        ),
      _ => (
          AppColors.surfaceSecondary,
          AppColors.textMuted,
          paylasimTuru,
          Icons.info_outline
        ),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: bg.withValues(alpha: 0.9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: text),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: text)),
            ],
          ),
        ),
      ),
    );
  }
}