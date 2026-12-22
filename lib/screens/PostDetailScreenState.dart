import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/ImageSlider.dart';
import 'package:erzurum_kampus/screens/MapViewScreen.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostOptionsBottomSheet.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/VideoPagerState.dart';
import 'package:erzurum_kampus/screens/VideoPlayerManager.dart';
import 'package:erzurum_kampus/services/favori_servisi.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/services/kullanici_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// İlanın ayrıntı sayfası.
///
/// Akıştan açılınca elindeki ilanı ([post]) hemen gösterir ve arkadan
/// tazeler; bildirimden, sohbetten ya da paylaşılan bağlantıdan açılınca
/// ([postId]) ilanı okur.
class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    this.postId,
    this.post,
    this.currentUserId,
    @visibleForTesting this.db,
  }) : assert(postId != null || post != null, 'postId veya post gerekli');

  final String? postId;
  final Post? post;
  final String? currentUserId;
  final FirebaseFirestore? db;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen>
    with SingleTickerProviderStateMixin {
  final _cache = PostCacheService.instance;

  // ── İlan ──────────────────────────────────────────────────────────────────
  Post? _post;
  bool _bulunamadi = false;
  Object? _hata;

  // ── İlan sahibi ───────────────────────────────────────────────────────────
  String? _profileImageUrl;
  String _username = '';

  // ── Favori ────────────────────────────────────────────────────────────────
  bool _isFavorite = false;
  late final AnimationController _favAnim;
  late final Animation<double> _favScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.6), weight: 25),
    TweenSequenceItem(
      tween: Tween(begin: 0.6, end: 1.2).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 45,
    ),
    TweenSequenceItem(tween: Tween(begin: 1.2, end: 1.0), weight: 30),
  ]).animate(_favAnim);

  // ── Video ─────────────────────────────────────────────────────────────────
  bool _videoAcik = false;
  bool _videoYukleniyor = false;
  int _acilacakVideo = 0;
  List<String> _videoUrls = [];
  GlobalKey<VideoPagerState> _videoPagerKey = GlobalKey();

  // ── Kaydırma: fotoğraf yukarıda kalınca üst çubukta fiyat görünür ─────────
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<bool> _baslikGorunsun = ValueNotifier(false);
  double _medyaYuksekligi = 340;

  StreamSubscription<IlanOlayi>? _olayAboneligi;
  StreamSubscription<FavoriOlayi>? _favoriAboneligi;
  StreamSubscription<String>? _kisiAboneligi;
  bool _durumIsleniyor = false;

  String? get _uid => widget.currentUserId ?? FirebaseAuth.instance.currentUser?.uid;
  bool get _isOwn => _uid != null && _uid == _post?.userId;

  // ══════════════════════════════════════════════════════════════════════════
  //  LIFECYCLE
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    // Burada kurulur: kendi ilanında kalp hiç çizilmez; dispose() onu ilk kez
    // oluşturmaya kalkıp hata vermesin.
    _favAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _scroll.addListener(_kaydirildi);
    _post = widget.post;
    if (_post != null) _yanBilgileriYukle();
    unawaited(_yukle());

    _olayAboneligi = IlanOlaylari.akis.listen(_ilanOlayi);
    _favoriAboneligi = FavoriServisi.akis.listen((olay) {
      if (!mounted || olay.postId != _post?.documentId) return;
      setState(() => _isFavorite = olay.favori);
    });
    _kisiAboneligi = KullaniciOlaylari.akis.listen((uid) {
      if (mounted && uid == _post?.userId) _sahibiniYukle();
    });
  }

  @override
  void dispose() {
    _olayAboneligi?.cancel();
    _favoriAboneligi?.cancel();
    _kisiAboneligi?.cancel();
    _favAnim.dispose();
    _scroll.dispose();
    _baslikGorunsun.dispose();
    if (_videoAcik) _videoKaydiniBirak();
    super.dispose();
  }

  void _kaydirildi() {
    _baslikGorunsun.value =
        _scroll.offset > _medyaYuksekligi - kToolbarHeight - 24;
    // Oynatıcı üst çubuğun arkasında kaldı.
    if (_videoAcik && _scroll.offset > _medyaYuksekligi * 0.6) {
      _videoPagerKey.currentState?.pause();
    }
  }

  void _ilanOlayi(IlanOlayi olay) {
    if (!mounted || olay.postId != _post?.documentId) return;
    switch (olay) {
      case IlanDegisti(:final durum?):
        // Aynı ilan nesnesini akış da kullanır; durumu orada değişmiş olsa
        // bile sayfa yeniden çizilmeli.
        setState(() => _post!.durum = durum);
      case IlanDegisti():
        unawaited(_yukle());
      case IlanSilindi():
        break; // menüyü açan yer sayfayı kapatır
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VERİ
  // ══════════════════════════════════════════════════════════════════════════

  /// İlanı okur. Ekranda ilan varken arkadan tazeler; okunamazsa eldeki kalır.
  Future<void> _yukle() async {
    final id = (widget.postId ?? _post?.documentId ?? '').trim();
    if (id.isEmpty) {
      setState(() => _bulunamadi = _post == null);
      return;
    }
    if (_hata != null) setState(() => _hata = null);
    try {
      final snap = await (widget.db ?? FirebaseFirestore.instance)
          .collection('Posts')
          .doc(id)
          .get()
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      final veri = snap.data();
      final yeni = veri == null ? null : Post.fromMap(veri, snap.id);
      if (yeni == null) {
        // Çevrim dışıyken önbellekte olmaması "silinmiş" demek değildir.
        if (snap.metadata.isFromCache) {
          if (_post == null) setState(() => _hata = TimeoutException('çevrim dışı'));
        } else {
          setState(() => _bulunamadi = true);
        }
        return;
      }
      final eski = _post;
      final ilkKez = eski == null;
      setState(() => _post = yeni);
      if (_videoAcik && !_ayniListe(yeni.videolar, _videoUrls)) _videoyuKapat();
      if (ilkKez) {
        _yanBilgileriYukle();
      } else if (eski.durum != yeni.durum) {
        // Akıştaki kart eski durumu gösteriyor olabilir.
        IlanOlaylari.yayinla(IlanDegisti(id, durum: yeni.durum));
      }
    } catch (e) {
      debugPrint('İlan okunamadı: $e');
      if (mounted && _post == null) setState(() => _hata = e);
    }
  }

  static bool _ayniListe(List<String>? a, List<String> b) =>
      a != null && a.length == b.length && a.every(b.contains);

  void _yanBilgileriYukle() {
    _sahibiniYukle();
    unawaited(_favoriyiYukle());
  }

  /// Ad önce, fotoğraf bulununca: ad, fotoğraf aranırken bekletilmez.
  Future<void> _sahibiniYukle() async {
    final uid = _post?.userId;
    if (uid == null) return;
    final bilgi = await _cache.getKullaniciAdi(uid);
    if (!mounted) return;
    if (bilgi != null) setState(() => _username = bilgi.tamAd);
    final url = await _cache.getProfilUrl(uid);
    if (mounted) setState(() => _profileImageUrl = url);
  }

  Future<void> _favoriyiYukle() async {
    final uid = _uid, id = _post?.documentId;
    if (uid == null || id == null) return;
    final v = await FavoriServisi.durum(uid: uid, postId: id);
    if (mounted) setState(() => _isFavorite = v);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  EYLEMLER
  // ══════════════════════════════════════════════════════════════════════════

  void _guestUyari() => KampusToast.bilgi(
        'Önce giriş yapman gerekiyor',
        mesaj: 'Giriş yaptıktan sonra mesaj atabilir ve ilanları favorilerine ekleyebilirsin.',
      );

  void _git(Widget sayfa) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa));

  void _toggleFavorite() {
    if (_uid == null) return _guestUyari();
    HapticFeedback.lightImpact();
    if (!MediaQuery.disableAnimationsOf(context)) _favAnim.forward(from: 0);
    unawaited(FavoriServisi.degistir(
      uid: _uid!,
      postId: _post?.documentId ?? '',
      favori: !_isFavorite,
    ));
  }

  void _videoKaydiniBirak() {
    final id = _post?.documentId;
    if (id != null) VideoPlayerManager.instance.clearActive(id);
  }

  void _videoyuKapat() {
    _videoKaydiniBirak();
    if (mounted) setState(() => _videoAcik = false);
  }

  Future<void> _videoyuAc(int sira) async {
    final post = _post;
    if (post == null || _videoYukleniyor) return;
    var urls = post.videolar ?? const <String>[];
    if (urls.isEmpty) {
      setState(() => _videoYukleniyor = true);
      urls = await _cache.getVideoUrls(post.documentId ?? '');
      if (!mounted) return;
      setState(() => _videoYukleniyor = false);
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
      _videoAcik = true;
    });
    if (post.documentId case final id?) {
      VideoPlayerManager.instance.setActive(
        postId: id,
        pauseCallback: () {
          if (!mounted || !_videoAcik) return;
          _videoPagerKey.currentState?.pause();
          setState(() => _videoAcik = false);
        },
      );
    }
  }

  /// Sohbete ilan kartı da eklenir; karşı taraf hangi ilandan yazıldığını
  /// görür. [teklifMesaj] yalnızca yazma alanına konur.
  void _openChat({String? teklifMesaj}) {
    final post = _post;
    if (_uid == null) return _guestUyari();
    if (_isOwn || post == null) return;
    _git(ChatScreen(
      hedefUserId: post.userId ?? '',
      kategori: post.kategori,
      teklifMesaj: teklifMesaj,
      teklifPostId: post.documentId,
      teklifPostBaslik: post.aciklama,
      teklifPostResim: IlanMetinleri.kapakResmi(post),
      teklifPostFiyat: IlanMetinleri.sohbetFiyati(post),
      teklifPostTuru: post.paylasimTuru,
    ));
  }

  void _openProfile() {
    if (_uid == null) return _guestUyari();
    final sahip = _post?.userId;
    if (sahip == null || sahip.isEmpty) return;
    _git(ProfileScreen(userId: sahip));
  }

  void _openImageDetail(int index) {
    final asillar = _post?.gosterilecekResimler ?? const <String>[];
    if (asillar.isEmpty) return;
    ImageDetailScreen.ac(
      context,
      imageUrls: asillar,
      onizlemeUrls: _post!.kartResimleri,
      initialIndex: index,
    );
  }

  void _openOffer() {
    if (_uid == null) return _guestUyari();
    if (_isOwn) return;
    OfferBottomSheet.show(
      context: context,
      fiyatStr: _post?.fiyat,
      onOfferSelected: (msg) => _openChat(teklifMesaj: msg),
    );
  }

  void _openMaps(Post post) => _git(MapViewScreen(
        lat: post.konumLat!,
        lng: post.konumLng!,
        label: post.konum ?? 'Konum',
        isKayipEsya: post.isKayipEsya,
      ));

  Future<void> _openOptions() async {
    final post = _post;
    if (post == null) return;
    final sonuc = await PostOptionsBottomSheet.show(
      context: context,
      postId: post.documentId ?? '',
      isOwner: _isOwn,
      ownerId: post.userId ?? '',
      kategori: post.kategori,
      postTitle: post.aciklama,
      paylasimTuru: post.paylasimTuru,
      kayipTuru: post.kayipTuru,
      durum: post.durum,
    );
    if (!mounted) return;
    switch (sonuc) {
      // İlan artık yok ya da sahibi engellendi: bu sayfada kalmanın anlamı yok.
      case PostSecenekSonucu.silindi:
      case PostSecenekSonucu.engellendi:
        Navigator.of(context).pop();
      // Düzenleme ve durum değişikliğini olay dinleyicisi işler.
      case PostSecenekSonucu.duzenlendi:
      case PostSecenekSonucu.durumDegisti:
      case null:
        break;
    }
  }

  /// İlan sahibinin alt çubuktaki "Satıldı olarak işaretle" / "Yeniden
  /// Yayına Al" düğmesi.
  Future<void> _durumuDegistir(Post post) async {
    final id = post.documentId;
    if (_durumIsleniyor || id == null) return;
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

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final post = _post;
    if (_bulunamadi || post == null) return _buildBeklemeVeyaHata();

    final boyut = MediaQuery.sizeOf(context);
    _medyaYuksekligi =
        math.min(boyut.width * 0.95, boyut.height * 0.5).clamp(260.0, 520.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: context.kcBg,
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              expandedHeight: _medyaYuksekligi,
              pinned: true,
              backgroundColor: AppColors.primary,
              surfaceTintColor: Colors.transparent,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              elevation: 0,
              scrolledUnderElevation: 0,
              automaticallyImplyLeading: false,
              titleSpacing: 4,
              title: ValueListenableBuilder<bool>(
                valueListenable: _baslikGorunsun,
                builder: (_, gorunsun, child) => AnimatedOpacity(
                  opacity: gorunsun ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: child,
                ),
                child: Text(
                  _fiyatYazisi(post),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              flexibleSpace: FlexibleSpaceBar(
                background: _buildHeroMedia(post),
                collapseMode: CollapseMode.parallax,
              ),
              leading: _CamDugme(
                ikon: Icons.arrow_back_ios_new_rounded,
                ipucu: 'Geri',
                boyut: 18,
                onTap: () => Navigator.maybePop(context),
              ),
              actions: [
                _CamDugme(
                  ikon: Icons.more_vert_rounded,
                  ipucu: 'Seçenekler',
                  boyut: 20,
                  onTap: _openOptions,
                ),
                const SizedBox(width: 4),
              ],
            ),
            SliverToBoxAdapter(
              child: Column(
                children: [
                  _buildPriceStrip(post),
                  if (post.tamamlandi) _buildTamamlandiKarti(post),
                  _buildOwnerCard(post),
                  if (post.isKayipEsya && !post.tamamlandi) _buildKayipBanner(post),
                  if (post.aciklama?.isNotEmpty ?? false) _buildDescriptionCard(post),
                  if (post.konum?.isNotEmpty ?? false) _buildLocationCard(post),
                  _buildMetaCard(post),
                  if (post.etiketler?.isNotEmpty ?? false) _buildTagsCard(post),
                  if (!_isOwn && !post.tamamlandi && !post.isKayipEsya)
                    _buildGuvenliAlisveris(post),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildAltCubuk(post),
      ),
    );
  }

  Widget _buildBeklemeVeyaHata() {
    final hata = _hata;
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        backgroundColor: context.kcBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Geri',
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: context.kcText),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: _bulunamadi
          ? KampusDurum(
              ikon: Icons.search_off_rounded,
              baslik: 'Bu ilan yayından kaldırılmış',
              mesaj: 'Sahibi ilanı silmiş olabilir. Akışta benzer ilanlara göz atabilirsin.',
              aksiyonEtiketi: 'Geri Dön',
              aksiyonIkonu: Icons.arrow_back_rounded,
              aksiyon: () => Navigator.maybePop(context),
            )
          : hata != null
              ? KampusDurum.hata(hata: hata, baslik: 'İlan açılamadı', tekrar: _yukle)
              : const _DetayIskeleti(),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  FOTOĞRAF / VİDEO
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildHeroMedia(Post post) {
    final kapaklar = post.videoResim ?? const <String>[];
    final videoVar = kapaklar.isNotEmpty || (post.videolar?.isNotEmpty ?? false);
    final ustBosluk = MediaQuery.paddingOf(context).top;
    final medyaVar = post.kartResimleri.isNotEmpty || kapaklar.isNotEmpty;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_videoAcik)
          VideoPager(
            key: _videoPagerKey,
            videoUrls: _videoUrls,
            kapakUrls: kapaklar,
            baslangic: _acilacakVideo,
            height: _medyaYuksekligi,
          )
        else if (medyaVar)
          _soluk(
            post.tamamlandi,
            ImageSlider(
              key: ValueKey(post.documentId ?? ''),
              // Akıştakiyle aynı hafif sürümler: önbellekten anında açılır.
              imageUrls: post.sadeceVideo ? const [] : post.kartResimleri,
              yedekUrls:
                  post.sadeceVideo ? const [] : (post.gosterilecekResimler ?? const []),
              videoResimUrls: kapaklar,
              height: _medyaYuksekligi,
              // Sayaç bu sayfada seçenekler düğmesinin altında kalırdı.
              sayac: false,
              onImageTap: _openImageDetail,
              onVideoThumbnailTap: _videoyuAc,
            ),
          )
        else
          ColoredBox(
            color: AppColors.primaryLight,
            child: Icon(Icons.image_not_supported_outlined,
                size: 44, color: Colors.white.withValues(alpha: 0.5)),
          ),

        // Üstteki düğmeler ve saat açık renkli fotoğrafta da okunsun.
        const Align(
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            child: SizedBox(
              height: 110,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
        ),

        if (post.tamamlandi && !_videoAcik)
          Positioned(
            bottom: 14,
            left: 14,
            child: IlanTamamlandiRozeti(
              etiket: IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru),
              buyuk: true,
            ),
          ),

        // Fotoğraflarda sağ altta "Videoyu İzle"; video açıkken oynatıcının
        // kontrolleriyle çakışmasın diye üstte "Fotoğraflar".
        if (videoVar && !(_videoAcik && post.sadeceVideo))
          Positioned(
            right: _videoAcik ? null : 10,
            left: _videoAcik ? 58 : null,
            top: _videoAcik ? ustBosluk + 6 : null,
            bottom: _videoAcik ? null : 10,
            child: _MedyaDugmesi(
              videoAcik: _videoAcik,
              yukleniyor: _videoYukleniyor,
              onTap: () => _videoAcik ? _videoyuKapat() : _videoyuAc(0),
            ),
          ),
      ],
    );
  }

  static Widget _soluk(bool soluk, Widget child) => soluk
      ? ColorFiltered(colorFilter: ilanTamamlandiFiltresi, child: child)
      : child;

  // ══════════════════════════════════════════════════════════════════════════
  //  İÇERİK
  // ══════════════════════════════════════════════════════════════════════════

  String _fiyatYazisi(Post post) {
    if (post.tamamlandi && (post.isBagis || post.isKayipEsya)) {
      return IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru);
    }
    if (post.isBagis) return 'Ücretsiz';
    if (post.bulunanEsya) return 'Sahibini Arıyor';
    if (post.kaybolanEsya) return 'Aranıyor';
    if (post.isKayipEsya) return 'Kayıp İlanı';
    // "1500" → "1.500 ₺" (okunamayan eski kayıtlar olduğu gibi gösterilir)
    return IlanMetinleri.fiyat(post.fiyat) ?? 'Fiyat belirtilmedi';
  }

  // ── Fiyat bandı ───────────────────────────────────────────────────────────
  Widget _buildPriceStrip(Post post) {
    final ikinciEl = !post.isBagis && !post.isKayipEsya;
    final fiyatVar = IlanMetinleri.fiyat(post.fiyat) != null;
    final altYol = [post.kategori, post.altKategori]
        .nonNulls
        .where((p) => p != 'Belirtilmedi')
        .join('  ›  ');

    return Container(
      width: double.infinity,
      color: context.kcSurf,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _TurRozeti(paylasimTuru: post.paylasimTuru ?? ''),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  altYol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.kcSub,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _fiyatYazisi(post),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: ikinciEl && fiyatVar ? 30 : 23,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                      color: ikinciEl && post.tamamlandi || ikinciEl && !fiyatVar
                          ? context.kcSub
                          : post.isKayipEsya && !post.tamamlandi
                              ? _turuncu(context)
                              : AppColors.success,
                      decoration: ikinciEl && post.tamamlandi
                          ? TextDecoration.lineThrough
                          : null,
                      decorationColor: context.kcSub,
                    ),
                  ),
                ),
              ),
              if (ikinciEl && !_isOwn && !post.tamamlandi) ...[
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: _openOffer,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    backgroundColor: const Color(0xFF4F46E5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text(
                    'Teklif Ver',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── İlan sahibi ───────────────────────────────────────────────────────────
  Widget _buildOwnerCard(Post post) {
    return _Kart(
      dolgu: EdgeInsets.zero,
      child: InkWell(
        onTap: _openProfile,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              KisiAvatari(url: _profileImageUrl, ad: _username, boyut: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _username.isNotEmpty ? _username : 'Kullanıcı',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: context.kcText,
                            ),
                          ),
                        ),
                        if (Yonetici.mi(post.userId))
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Icons.verified_rounded,
                                color: Color(0xFF1D9BF0), size: 16),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _isOwn
                          ? 'Senin ilanın · ${_neZaman(post)}'
                          : 'İlan sahibi · ${_neZaman(post)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
                    ),
                  ],
                ),
              ),
              if (!_isOwn)
                Semantics(
                  button: true,
                  label: 'Mesaj gönder',
                  child: Material(
                    color: const Color(0xFF15C0A4),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => _openChat(),
                      borderRadius: BorderRadius.circular(14),
                      child: const SizedBox.square(
                        dimension: 44,
                        child: Icon(Icons.chat_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                )
              else
                Icon(Icons.chevron_right_rounded, color: context.kcMuted),
            ],
          ),
        ),
      ),
    );
  }

  static String _neZaman(Post post) => post.timestamp != null
      ? Zaman.once(post.timestamp)
      : (post.tarihStr ?? 'az önce');

  // ── Tamamlandı kartı ──────────────────────────────────────────────────────
  // Sahibine nerede durduğunu ve geri alma yolunu, ziyaretçiye ilanın artık
  // aktif olmadığını söyler.
  Widget _buildTamamlandiKarti(Post post) {
    final etiket = IlanMetinleri.tamamlandiEtiketi(post.paylasimTuru, post.kayipTuru);
    final tarih = post.tamamlanmaTarihi;
    final ne = tarih == null ? '' : ' (${Zaman.once(tarih)})';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: _isOwn
          ? KampusIpucu(
              ton: KampusTon.basari,
              ikon: Icons.check_circle_rounded,
              baslik: 'İlanın "$etiket" olarak işaretli$ne',
              mesaj: 'Akışta görünmüyor; profilinde rozetiyle duruyor. '
                  'Yanlışlıkla işaretlediysen yeniden yayına alabilirsin.',
            )
          : KampusIpucu(
              ton: KampusTon.basari,
              ikon: Icons.check_circle_rounded,
              baslik:
                  IlanMetinleri.tamamlandiBasligi(post.paylasimTuru, post.kayipTuru) + ne,
              mesaj: post.isKayipEsya
                  ? 'Bu ilan artık aktif değil. Yardım etmek isteyen herkese teşekkürler.'
                  : 'Bu ilan artık aktif değil. Benzer ilanlar için akışa göz atabilirsin.',
            ),
    );
  }

  // ── Kayıp eşya ────────────────────────────────────────────────────────────
  // Bulunan eşyada sahibine, kaybolan eşyada görene seslenir.
  Widget _buildKayipBanner(Post post) {
    final maskeli = IlanMetinleri.maskeliIsim(post.kayipEsyaSahibi);
    final (IconData ikon, String baslik, String metin) = switch (post.kayipTuru) {
      KayipTuru.buldum when _isOwn => (
          Icons.inventory_2_rounded,
          'Bulduğun eşyanın ilanı',
          'Eşyayı sahibine ulaştırınca aşağıdan işaretlemen yeterli. İyiliğin için teşekkürler.',
        ),
      KayipTuru.buldum => (
          Icons.inventory_2_rounded,
          'Bu eşya bulundu, sahibini arıyor',
          maskeli.isNotEmpty
              ? 'Üzerinde "$maskeli" yazıyor. Senin ise ilan sahibine yaz; eşyayı tarif etmen teslimi kolaylaştırır.'
              : 'Eşya senin mi? İlan sahibine yaz; eşyayı tarif etmen teslimi kolaylaştırır.',
        ),
      KayipTuru.kaybettim when _isOwn => (
          Icons.search_rounded,
          'Kayıp eşya ilanın yayında',
          'Bildirimlerini açık tut; eşyanı gören ya da bulan biri sana hemen yazabilir.',
        ),
      KayipTuru.kaybettim => (
          Icons.search_rounded,
          'Bu eşya kayıp, sahibi arıyor',
          'Gördüysen ya da bulduysan ilan sahibine yazman onu çok sevindirir.',
        ),
      _ when _isOwn => (
          Icons.search_rounded,
          'Kayıp eşya ilanın yayında',
          'Bildirimlerini açık tut; yardım etmek isteyenler sana yazabilir.',
        ),
      _ => (
          Icons.search_rounded,
          'Kayıp eşya ilanı',
          'Bu eşyayla ilgili bir bilgin varsa ilan sahibine yazabilirsin.',
        ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: KampusIpucu(
        ton: KampusTon.uyari,
        ikon: ikon,
        baslik: baslik,
        mesaj: metin,
      ),
    );
  }

  // ── Açıklama ──────────────────────────────────────────────────────────────
  Widget _buildDescriptionCard(Post post) => _Kart(
        baslik: 'Açıklama',
        ikon: Icons.description_outlined,
        child: SizedBox(
          width: double.infinity,
          child: SelectableText(
            post.aciklama!,
            style: TextStyle(fontSize: 14.5, height: 1.6, color: context.kcText),
          ),
        ),
      );

  // ── Konum ─────────────────────────────────────────────────────────────────
  Widget _buildLocationCard(Post post) {
    final harita = post.konumLat != null && post.konumLng != null;
    return _Kart(
      baslik: post.isKayipEsya
          ? (post.kaybolanEsya ? 'Kaybolduğu Yer' : 'Bulunduğu Yer')
          : 'Buluşma Yeri',
      ikon: Icons.location_on_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            post.konum!,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: context.kcText,
            ),
          ),
          if (harita) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _openMaps(post),
              icon: const Icon(Icons.map_outlined, size: 19),
              label: const Text('Haritada Gör'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                foregroundColor: context.kcVurgu,
                side: BorderSide(color: context.kcVurgu.withValues(alpha: 0.45)),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── İlan bilgileri ────────────────────────────────────────────────────────
  Widget _buildMetaCard(Post post) {
    final durum = EsyaDurumu.bul(post.esyaDurumu);
    final satirlar = <(IconData, String, String)>[
      if (post.kategori case final k?) (Icons.category_outlined, 'Kategori', k),
      if (post.altKategori case final a? when a != 'Belirtilmedi')
        (Icons.subdirectory_arrow_right_rounded, 'Alt kategori', a),
      if (post.esyaDurumu case final d? when !post.isKayipEsya)
        (durum?.ikon ?? Icons.verified_outlined, 'Eşya durumu', d),
      if (post.universite case final u?) (Icons.school_outlined, 'Üniversite', u),
      if (post.hedefKitle case final h?) (Icons.people_alt_outlined, 'Kimler için', h),
      if (post.timestamp case final t?)
        (Icons.schedule_rounded, 'Yayın tarihi', Zaman.tam(t)),
    ];
    if (satirlar.isEmpty) return const SizedBox.shrink();
    return _Kart(
      baslik: 'İlan Bilgileri',
      ikon: Icons.info_outline_rounded,
      child: Column(
        children: [
          for (final (i, (ikon, etiket, deger)) in satirlar.indexed) ...[
            if (i > 0) Divider(height: 21, thickness: 1, color: context.kcBord),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(ikon, size: 17, color: context.kcSub),
                const SizedBox(width: 10),
                Text(etiket, style: TextStyle(fontSize: 13.5, color: context.kcSub)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    deger,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: context.kcText,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Etiketler ─────────────────────────────────────────────────────────────
  Widget _buildTagsCard(Post post) => _Kart(
        baslik: 'Etiketler',
        ikon: Icons.sell_outlined,
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final etiket in post.etiketler!)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.kcVurguZemin,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '#$etiket',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.kcVurgu,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _buildGuvenliAlisveris(Post post) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: KampusIpucu(
          ton: KampusTon.bilgi,
          ikon: Icons.verified_user_outlined,
          baslik: 'Güvende kal',
          mesaj: post.isBagis
              ? 'Teslim almak için kampüste, kalabalık bir yerde buluşmanı öneririz.'
              : 'Kampüste, kalabalık bir yerde buluş. Ürünü görmeden para ya da kapora gönderme.',
          hatirlaAnahtari: 'ilan.guvenli_alisveris',
          yogun: true,
        ),
      );

  // ══════════════════════════════════════════════════════════════════════════
  //  ALT ÇUBUK
  //  • Kendi ilanı → düzenle + "Satıldı olarak işaretle" / "Yeniden Yayına Al"
  //  • Başkasının  → favori + ilan sahibine yaz
  // ══════════════════════════════════════════════════════════════════════════

  Widget _buildAltCubuk(Post post) {
    return Container(
      decoration: BoxDecoration(
        color: context.kcSurf,
        border: Border(top: BorderSide(color: context.kcBord)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              if (_isOwn)
                _KareDugme(
                  ikon: Icons.edit_outlined,
                  ipucu: 'İlanı düzenle',
                  renk: context.kcText,
                  zemin: context.kcAlan,
                  onTap: () =>
                      PostOptionsBottomSheet.duzenle(context, post.documentId ?? ''),
                )
              else
                ScaleTransition(
                  scale: _favScale,
                  child: _KareDugme(
                    ikon: _isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    ipucu: _isFavorite ? 'Favorilerden kaldır' : 'Favorilere ekle',
                    renk: _isFavorite ? AppColors.error : context.kcSub,
                    zemin: _isFavorite ? context.kcHataZemin : context.kcAlan,
                    onTap: _toggleFavorite,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: _isOwn ? _buildSahipEylemi(post) : _buildIletisim(post),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// İlanın sonraki adımı tek dokunuşta.
  Widget _buildSahipEylemi(Post post) {
    final bitti = post.tamamlandi;
    return _GenisDugme(
      etiket: bitti
          ? 'Yeniden Yayına Al'
          : IlanMetinleri.tamamlaEylemi(post.paylasimTuru, post.kayipTuru),
      ikon: bitti ? Icons.replay_rounded : Icons.check_circle_rounded,
      renk: bitti ? const Color(0xFF4F46E5) : const Color(0xFF047857),
      yukleniyor: _durumIsleniyor,
      onTap: () => _durumuDegistir(post),
    );
  }

  Widget _buildIletisim(Post post) {
    final (ikon, etiket) = switch (post) {
      _ when post.tamamlandi =>
        (Icons.chat_bubble_outline_rounded, 'İlan Sahibine Yaz'),
      _ when post.bulunanEsya => (Icons.waving_hand_rounded, 'Bu Eşya Benim, Yaz'),
      _ when post.kaybolanEsya =>
        (Icons.volunteer_activism_rounded, 'Gördüm / Buldum, Yaz'),
      _ when post.isKayipEsya =>
        (Icons.volunteer_activism_rounded, 'Sahibiyle İletişime Geç'),
      _ when post.isBagis => (Icons.chat_bubble_outline_rounded, 'İstiyorum, Yaz'),
      _ => (Icons.chat_bubble_outline_rounded, 'Satıcıya Yaz'),
    };
    return _GenisDugme(
      etiket: etiket,
      ikon: ikon,
      renk: post.tamamlandi
          ? const Color(0xFF475569)
          : post.isKayipEsya
              ? const Color(0xFFB45309)
              : const Color(0xFF4F46E5),
      onTap: () => _openChat(
        teklifMesaj: post.tamamlandi ? null : IlanMetinleri.ilkMesaj(post),
      ),
    );
  }
}

Color _turuncu(BuildContext context) =>
    context.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);

// ═════════════════════════════════════════════════════════════════════════════
//  Parçalar
// ═════════════════════════════════════════════════════════════════════════════

/// Bölüm kartı: ikonlu başlık + içerik.
class _Kart extends StatelessWidget {
  const _Kart({
    required this.child,
    this.baslik,
    this.ikon,
    this.dolgu = const EdgeInsets.all(18),
  });

  final Widget child;
  final String? baslik;
  final IconData? ikon;
  final EdgeInsetsGeometry dolgu;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: context.kcShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: dolgu,
          child: baslik == null
              ? child
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: context.kcVurguZemin,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(ikon, size: 17, color: context.kcVurgu),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            baslik!,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: context.kcText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    child,
                  ],
                ),
        ),
      ),
    );
  }
}

/// Fotoğrafın üstündeki geri / seçenekler düğmesi.
class _CamDugme extends StatelessWidget {
  const _CamDugme({
    required this.ikon,
    required this.ipucu,
    required this.boyut,
    required this.onTap,
  });

  final IconData ikon;
  final String ipucu;
  final double boyut;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: ipucu,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 52,
          height: kToolbarHeight,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0x66000000),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(ikon, color: Colors.white, size: boyut),
            ),
          ),
        ),
      ),
    );
  }
}

class _MedyaDugmesi extends StatelessWidget {
  const _MedyaDugmesi({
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
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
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

class _KareDugme extends StatelessWidget {
  const _KareDugme({
    required this.ikon,
    required this.ipucu,
    required this.renk,
    required this.zemin,
    required this.onTap,
  });

  final IconData ikon;
  final String ipucu;
  final Color renk;
  final Color zemin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: ipucu,
      child: Material(
        color: zemin,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox.square(
            dimension: 52,
            child: Icon(ikon, color: renk, size: 23),
          ),
        ),
      ),
    );
  }
}

class _GenisDugme extends StatelessWidget {
  const _GenisDugme({
    required this.etiket,
    required this.ikon,
    required this.renk,
    required this.onTap,
    this.yukleniyor = false,
  });

  final String etiket;
  final IconData ikon;
  final Color renk;
  final VoidCallback onTap;
  final bool yukleniyor;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: yukleniyor ? null : onTap,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: renk,
        disabledBackgroundColor: renk.withValues(alpha: 0.75),
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (yukleniyor)
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          else
            Icon(ikon, size: 20),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              etiket,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// "İkinci El", "Kayıp Eşya", "Bağış"
class _TurRozeti extends StatelessWidget {
  const _TurRozeti({required this.paylasimTuru});
  final String paylasimTuru;

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    final (Color renk, String etiket, IconData ikon) = switch (paylasimTuru) {
      PostType.ikinciEl => (
          koyu ? const Color(0xFF93C5FD) : AppColors.tagBlueText,
          'İkinci El',
          Icons.sell_rounded,
        ),
      PostType.kayipEsya => (_turuncu(context), 'Kayıp Eşya', Icons.search_rounded),
      PostType.bagis => (
          koyu ? const Color(0xFF34D399) : AppColors.tagGreenText,
          'Bağış',
          Icons.volunteer_activism_rounded,
        ),
      _ => (context.kcSub, paylasimTuru, Icons.info_outline),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: renk.withValues(alpha: koyu ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 13, color: renk),
          const SizedBox(width: 5),
          Text(
            etiket,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: renk),
          ),
        ],
      ),
    );
  }
}

class _DetayIskeleti extends StatelessWidget {
  const _DetayIskeleti();

  @override
  Widget build(BuildContext context) => const IskeletNabzi(
        child: SingleChildScrollView(
          physics: NeverScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IskeletKutu(boy: 300, en: double.infinity, yaricap: 20),
              SizedBox(height: 20),
              IskeletKutu(en: 90, boy: 22, yaricap: 11),
              SizedBox(height: 14),
              IskeletKutu(en: 160, boy: 30),
              SizedBox(height: 24),
              SatirIskeleti(avatar: 48, dolgu: EdgeInsets.zero),
              SizedBox(height: 24),
              IskeletKutu(en: double.infinity, boy: 13),
              SizedBox(height: 10),
              IskeletKutu(en: double.infinity, boy: 13),
              SizedBox(height: 10),
              IskeletKutu(en: 200, boy: 13),
            ],
          ),
        ),
      );
}
