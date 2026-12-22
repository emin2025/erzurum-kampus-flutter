import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/screens/FilterBottomSheet.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/InboxScreen.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCard.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/options_side_menu.dart';
import 'package:erzurum_kampus/services/ilan_akisi.dart';
import 'package:erzurum_kampus/services/kullanici_olaylari.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ad_banner_widget.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    @visibleForTesting this.db,
    @visibleForTesting this.auth,
  });

  final FirebaseFirestore? db;
  final FirebaseAuth? auth;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  // ── Firebase referansları ────────────────────────────────────────────────
  late final _auth = widget.auth ?? FirebaseAuth.instance;
  late final _db   = widget.db ?? FirebaseFirestore.instance;
  String get _userId => _auth.currentUser?.uid ?? '';

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot>? _mesajSubscription;
  StreamSubscription<QuerySnapshot>? _blockedSubscription;
  StreamSubscription<String>? _profilSubscription;

  Set<String> _engellenenler = {};

  // ── Akışlar ──────────────────────────────────────────────────────────────
  // Her sekmenin kendi sayfalı akışı var: ilk sayfa canlı, eskiler kaydırdıkça
  // gelir. Sekmeye geri dönünce baştan yüklenmez; kaydırma konumu da korunur
  // (PageStorageKey).
  final Map<String, IlanAkisi> _akislar = {};

  /// Filtre ya da engel yüzünden ekranda az ilan kalınca kendiliğinden okunan
  /// sayfa sayısı. Sınır, boş bir filtre için sınırsız okuma yapılmasın diye.
  int _otomatikSayfa = 0;
  static const _otomatikSayfaSiniri = 5;
  static const _azIlan = 6;

  String _paylasimTuru = PostType.ikinciEl;
  int _tabIndex = 0;

  FilterOptions _aktifFiltre = FilterOptions();
  String? _profileImageUrl;
  int _unreadCount = 0;

  final ScrollController _scrollController = ScrollController();

  static const List<_TabDef> _tabs = [
    _TabDef(label: 'İkinci El',  paylasimTuru: PostType.ikinciEl),
    _TabDef(label: 'Kayıp Eşya', paylasimTuru: PostType.kayipEsya),
    _TabDef(label: 'Bağış',      paylasimTuru: PostType.bagis),
    // Notların kendi sayfası var; sekme oraya götürür.
    _TabDef(label: 'Notlar',     paylasimTuru: null),
  ];

  IlanAkisi get _akis => _akislar.putIfAbsent(
        _paylasimTuru,
        () => IlanAkisi(
          paylasimTuru: _paylasimTuru,
          kullaniciUid: _userId.isEmpty ? null : _userId,
          db: _db,
        )
          ..addListener(_akisDegisti)
          ..baslat(),
      );

  /// Ekranda gösterilecek ilanlar: akış + engel + filtre.
  List<Post> get _postListesi =>
      [for (final p in _akis.ilanlar) if (_filtreyiGecti(p)) p];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_kaydirildi);
    _initAuthStateListener();
    _akis; // ilk sekmenin akışını başlat
    _kontrolMesajlar();
    _kendiProfilimiGetir();
    _bildirimIzniKontrol();
    _engellenenDinle();
    // Profil düzenlendi: üstteki fotoğraf hemen değişsin.
    _profilSubscription = KullaniciOlaylari.akis.listen((uid) {
      if (uid == _userId) _kendiProfilimiGetir();
    });
  }

  Future<void> _bildirimIzniKontrol() async {
    await Future.delayed(const Duration(milliseconds: 2500));
    // Reklam tercihi penceresi açıksa ya da birazdan açılacaksa onun
    // kapanmasını bekle: iki pencere üst üste binmesin.
    for (var i = 0; i < 40 && mounted && !AdConsentService.instance.hasAsked; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted) return;

    if (OneSignal.Notifications.permission) return;
    // İlk kez: sistem penceresi (eskiden uygulama açılmadan önce soruluyordu).
    if (await OneSignal.Notifications.canRequest()) {
      await NotificationService.instance.izinIste();
      return;
    }
    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final sonGosterim = prefs.getInt('bildirim_banner_son') ?? 0;
    final simdikiZaman = DateTime.now().millisecondsSinceEpoch;

    if (simdikiZaman - sonGosterim < const Duration(days: 3).inMilliseconds) return;
    await prefs.setInt('bildirim_banner_son', simdikiZaman);

    if (!mounted) return;
    KampusToast.ipucu(
      'Bildirimlerin kapalı',
      mesaj: 'Mesajları ve kayıp eşya eşleşmelerini anında öğrenmek için açabilirsin.',
      ikon: Icons.notifications_off_outlined,
      aksiyonEtiketi: 'Aç',
      // Daha önce reddedildiyse telefonun ayarlar sayfası açılır.
      aksiyon: () => OneSignal.Notifications.requestPermission(true),
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _profilSubscription?.cancel();
    _durdurDinleyiciler();
    _akislariKapat();
    _scrollController.dispose();
    super.dispose();
  }

  void _akislariKapat() {
    for (final akis in _akislar.values) {
      akis
        ..removeListener(_akisDegisti)
        ..dispose();
    }
    _akislar.clear();
  }

  void _initAuthStateListener() {
    String? oncekiUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((User? user) {
      if (!mounted) return;
      if (user == null) {
        _durdurDinleyiciler();
        _engellenenler = {};
        _oturumKapandi();
      } else {
        _engellenenDinle();
        _kontrolMesajlar();
      }
      // Hesap değişti: akışlar yeni kullanıcıyla (kendi ilanını hemen görme
      // kuralı için) yeniden kurulsun; önceki hesabın fotoğrafı ve okunmamış
      // sayısı ekranda kalmasın.
      if (user?.uid != oncekiUid) {
        oncekiUid = user?.uid;
        setState(() {
          _akislariKapat();
          _profileImageUrl = null;
          _unreadCount = 0;
        });
        _kendiProfilimiGetir();
      }
    });
  }

  /// Menüdeki çıkış ve hesap silme kendi sayfasını açar. Oturum başka bir
  /// nedenle kapandıysa (şifre başka telefonda değişti, hesap kapatıldı)
  /// kullanıcı boş bir akışta kalmasın.
  Future<void> _oturumKapandi() async {
    await Future.delayed(const Duration(seconds: 3));
    if (!mounted || _auth.currentUser != null) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const GirisEkrani()),
      (_) => false,
    );
    KampusToast.bilgi(
      'Oturumun kapandı',
      mesaj: 'Devam etmek için yeniden giriş yapman yeterli.',
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  AKIŞ
  // ══════════════════════════════════════════════════════════════════════════

  void _akisDegisti() {
    if (!mounted) return;
    setState(() {});
    _gerekirseDahaYukle();
  }

  void _kaydirildi() {
    if (!_scrollController.hasClients) return;
    final konum = _scrollController.position;
    _akis.ustte = konum.pixels < 240;
    if (konum.extentAfter < 1500) _akis.dahaFazlaYukle();
  }

  /// Filtre ya da engel yüzünden ekranda az ilan kaldıysa birkaç sayfa daha
  /// okur; liste kaydırılamayacak kadar kısa kalmasın.
  void _gerekirseDahaYukle() {
    final akis = _akis;
    if (akis.ilkYukleme ||
        akis.sayfaYukleniyor ||
        !akis.dahaVar ||
        akis.sayfaHatasi != null ||
        _otomatikSayfa >= _otomatikSayfaSiniri ||
        _postListesi.length >= _azIlan) {
      return;
    }
    _otomatikSayfa++;
    scheduleMicrotask(akis.dahaFazlaYukle);
  }

  /// Birkaç sayfa okundu ama ekranda hâlâ az ilan var; gerisi kullanıcı
  /// isterse okunur.
  bool get _devamiSorulsun =>
      _akis.dahaVar &&
      !_akis.ilkYukleme &&
      !_akis.sayfaYukleniyor &&
      _akis.sayfaHatasi == null &&
      _otomatikSayfa >= _otomatikSayfaSiniri &&
      _postListesi.length < _azIlan;

  void _dahaEskilereBak() {
    setState(() => _otomatikSayfa = 0);
    _gerekirseDahaYukle();
  }

  void _yenileriGoster() {
    _akis.yenileriGoster();
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 350),
          curve: const Cubic(0.25, 1, 0.5, 1));
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  FİLTRELEME
  // ══════════════════════════════════════════════════════════════════════════

  /// Filtre ya da engel listesi değişti: listeyi baştan göster.
  void _filtreDegisti() {
    if (!mounted) return;
    _otomatikSayfa = 0;
    setState(() {});
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _gerekirseDahaYukle();
  }

  bool _filtreyiGecti(Post post) {
    if (post.userId != null && _engellenenler.contains(post.userId)) return false;
    final f = _aktifFiltre;
    if (f.universite != null) {
      final uni = post.universite;
      if (uni == null) return false;
      if (uni.toLowerCase() != 'tümü' && uni != f.universite) return false;
    }
    if (f.kategori != null) {
      if (post.kategori == null || post.kategori != f.kategori) return false;
    }
    if (f.altKategori != null) {
      if (post.altKategori == null || post.altKategori != f.altKategori) {
        return false;
      }
    }
    if (f.esyaDurumu != null) {
      if (post.esyaDurumu == null || post.esyaDurumu != f.esyaDurumu) {
        return false;
      }
    }
    if (f.hedefKitle != null) {
      if (post.hedefKitle == null || post.hedefKitle != f.hedefKitle) {
        return false;
      }
    }
    final kelime = f.etiket;
    if (kelime != null &&
        kelime.isNotEmpty &&
        !ilandaKelimeGeciyor(
          kelime,
          etiketler: post.etiketler ?? const [],
          aciklama: post.aciklama,
          kategori: post.kategori,
          altKategori: post.altKategori,
        )) {
      return false;
    }
    return true;
  }

  void _filtreAc() {
    FilterBottomSheet.show(
      context: context,
      paylasimTuru: _paylasimTuru,
      currentFilter: _aktifFiltre,
      onApply: (FilterOptions options) {
        _aktifFiltre = options;
        _filtreDegisti();
      },
    );
  }

  void _filtreleriTemizle() {
    _aktifFiltre = FilterOptions();
    _filtreDegisti();
  }

  void _kontrolMesajlar() {
    if (_userId.isEmpty) return;
    _mesajSubscription?.cancel();
    _mesajSubscription = _db
        .collection('users')
        .doc(_userId)
        .collection('inbox')
        .where('seen', isEqualTo: false)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() => _unreadCount = snapshot.docs.length);
    }, onError: (Object e) => debugPrint('Okunmamış mesajlar dinlenemedi: $e'));
  }

  Future<void> _kendiProfilimiGetir() async {
    final uid = _userId;
    if (uid.isEmpty) return;
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (!doc.exists) return;
      final url = await ProfilFotografi.coz(uid, doc.data());
      if (mounted && uid == _userId) setState(() => _profileImageUrl = url);
    } catch (e) {
      debugPrint('Profil fotoğrafı okunamadı: $e');
    }
  }

  void _onTabChanged(int index) {
    final tur = _tabs[index].paylasimTuru;
    if (tur == null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotlarEkrani()),
      );
      return;
    }

    if (_tabIndex == index) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
      return;
    }

    HapticFeedback.selectionClick();
    // Sekmenin akışı daha önce açıldıysa olduğu gibi, kaldığı yerden gelir.
    setState(() {
      _tabIndex = index;
      _paylasimTuru = tur;
      _otomatikSayfa = 0;
      _sekmeyeUymayanFiltreleriKaldir();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _kaydirildi();
    });
    _gerekirseDahaYukle();
  }

  /// Üniversite, hedef kitle ve kelime her sekmede geçerli. Kategori yalnızca
  /// yeni sekmede de varsa kalır: "Araç / Gereç" seçiliyken Bağış'a geçince
  /// görünmeyen bir filtre yüzünden liste boş çıkıyordu.
  void _sekmeyeUymayanFiltreleriKaldir() {
    final f = _aktifFiltre;
    if (_paylasimTuru != PostType.ikinciEl) f.esyaDurumu = null;
    final altlar = AppCategories.forPostType(_paylasimTuru)[f.kategori];
    if (altlar == null) f.kategori = null;
    if (altlar == null || !altlar.contains(f.altKategori)) f.altKategori = null;
  }

  Future<void> _yenile() async {
    _otomatikSayfa = 0;
    _kontrolMesajlar();
    await _akis.yenile();
  }

  void _durdurDinleyiciler() {
    _mesajSubscription?.cancel();
    _blockedSubscription?.cancel();
  }

  void _engellenenDinle() {
    final uid = _userId;
    if (uid.isEmpty) return;
    _blockedSubscription?.cancel();
    _blockedSubscription = _db
        .collection('users')
        .doc(uid)
        .collection('blockedUsers')
        .snapshots()
        .listen((snap) {
      final yeni = snap.docs.map((d) => d.id).toSet();
      if (yeni.length != _engellenenler.length || !yeni.containsAll(_engellenenler)) {
        _engellenenler = yeni;
        _filtreDegisti();
      }
    }, onError: (Object e) => debugPrint('Engellenenler dinlenemedi: $e'));
  }

  void _git(Widget sayfa) {
    if (_userId.isEmpty) {
      KampusToast.bilgi('Önce giriş yapman gerekiyor');
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GirisEkrani()),
      );
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa));
  }

  void _ilanVer() => _git(const NewPostScreen());

  // ══════════════════════════════════════════════════════════════════════════
  //  UI
  // ══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, _) {
        if (didPop) return;
        if (_scrollController.hasClients && _scrollController.offset > 0) {
          _scrollController.animateTo(0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _FeedToolbar(
                profileImageUrl: _profileImageUrl,
                unreadCount: _unreadCount,
                onMessagesPressed: () => _git(const InboxScreen()),
                onProfilePressed: () => _git(
                  ProfileScreen(userId: _userId),
                ),
                onOptionsPressed: () =>
                    showOptionsSideMenu(context, okunmamis: _unreadCount),
              ),
              _FeedTabBar(
                tabs: _tabs,
                selectedIndex: _tabIndex,
                onTabSelected: _onTabChanged,
              ),
              _ActiveFilterChips(
                filter: _aktifFiltre,
                onTemizle: _filtreleriTemizle,
                onRemove: (field) {
                  switch (field) {
                    case _FiltreAlani.universite:
                      _aktifFiltre.universite = null;
                    case _FiltreAlani.kategori:
                      // Alt kategori kategorisiz anlamsız kalır.
                      _aktifFiltre
                        ..kategori = null
                        ..altKategori = null;
                    case _FiltreAlani.altKategori:
                      _aktifFiltre.altKategori = null;
                    case _FiltreAlani.esyaDurumu:
                      _aktifFiltre.esyaDurumu = null;
                    case _FiltreAlani.hedefKitle:
                      _aktifFiltre.hedefKitle = null;
                    case _FiltreAlani.kelime:
                      _aktifFiltre.etiket = null;
                  }
                  _filtreDegisti();
                },
              ),
              Expanded(
                child: Stack(
                  children: [
                    RefreshIndicator(
                      color: AppColors.accent,
                      onRefresh: _yenile,
                      child: _buildListe(),
                    ),
                    // Aşağıdayken gelen yeni ilanlar: liste zıplamaz, buradan eklenir.
                    Positioned(
                      top: 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _YeniIlanDugmesi(
                          sayi: _akis.yeniIlanSayisi,
                          onTap: _yenileriGoster,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: _buildFabs(),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        bottomNavigationBar: const SafeArea(child: AdBannerWidget()),
      ),
    );
  }

  Widget _buildListe() {
    final akis = _akis;
    final ilanlar = _postListesi;

    if (ilanlar.isEmpty) {
      if (akis.hata case final hata?) {
        return KampusDurumSayfasi(
          child: KampusDurum.hata(
            hata: hata,
            baslik: 'İlanlar yüklenemedi',
            tekrar: _yenile,
          ),
        );
      }
      final araniyor = akis.ilkYukleme ||
          akis.sayfaYukleniyor ||
          (akis.dahaVar &&
              akis.sayfaHatasi == null &&
              _otomatikSayfa < _otomatikSayfaSiniri);
      if (araniyor) {
        return const IskeletListesi(
          satir: IlanIskeleti(),
          adet: 3,
          dolgu: EdgeInsets.only(top: 4),
        );
      }
      if (akis.sayfaHatasi case final hata?) {
        return KampusDurumSayfasi(
          child: KampusDurum.hata(
            hata: akis.cevrimDisi ? TimeoutException('Akış: çevrim dışı') : hata,
            baslik: 'İlanlar yüklenemedi',
            tekrar: akis.dahaFazlaYukle,
          ),
        );
      }
      // Boşken de kaydırılabilir: aşağı çekip yenilemek her durumda çalışsın.
      return KampusDurumSayfasi(
        child: _BosAkis(
          paylasimTuru: _paylasimTuru,
          filtreli: !_aktifFiltre.isEmpty,
          onTemizle: _filtreleriTemizle,
          onIlanVer: _ilanVer,
          onDahaEski: _devamiSorulsun ? _dahaEskilereBak : null,
        ),
      );
    }

    final ogeSayisi = ilanlar.length + (ilanlar.length ~/ 3);
    return ListView.builder(
      key: PageStorageKey('akis_$_paylasimTuru'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 120),
      cacheExtent: 1200,
      addRepaintBoundaries: false,
      itemCount: ogeSayisi + 1,
      itemBuilder: (_, i) {
        if (i == ogeSayisi) {
          return _AkisSonu(
            yukleniyor: akis.sayfaYukleniyor,
            hata: akis.sayfaHatasi != null,
            cevrimDisi: akis.cevrimDisi,
            bitti: !akis.dahaVar,
            filtreli: !_aktifFiltre.isEmpty,
            onTekrar: akis.dahaFazlaYukle,
            onDahaEski: _devamiSorulsun ? _dahaEskilereBak : null,
          );
        }
        if ((i + 1) % 4 == 0) {
          return Padding(
            key: ValueKey('ad_feed_$i'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: const AdBannerWidget(),
          );
        }
        final post = ilanlar[i - (i ~/ 4)];
        return RepaintBoundary(
          key: ValueKey(post.documentId),
          child: PostCard(post: post, currentUserId: _userId),
        );
      },
    );
  }

  Widget _buildFabs() {
    final sayi = _aktifFiltre.activeCount;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        FloatingActionButton.extended(
          heroTag: 'fab_filter',
          onPressed: _filtreAc,
          label: Text(
            sayi > 0 ? 'Filtrele ($sayi)' : 'Filtrele',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontSize: 14,
            ),
          ),
          icon: const Icon(Icons.filter_list_rounded, color: Colors.white, size: 20),
          backgroundColor: sayi > 0
              ? AppColors.accent
              : context.isDark
                  ? AppColors.primaryLight
                  : AppColors.primary,
          elevation: 3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        const SizedBox(width: 11),
        FloatingActionButton(
          heroTag: 'fab_post',
          tooltip: 'İlan ver',
          onPressed: _ilanVer,
          backgroundColor: AppColors.accent,
          elevation: 4,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  ALT BİLEŞENLER
// ══════════════════════════════════════════════════════════════════════════════

class _TabDef {
  const _TabDef({required this.label, required this.paylasimTuru});
  final String label;

  /// null: sekme akışı değiştirmez, kendi sayfasını açar.
  final String? paylasimTuru;
}

class _FeedToolbar extends StatelessWidget {
  const _FeedToolbar({
    this.profileImageUrl,
    required this.unreadCount,
    required this.onMessagesPressed,
    required this.onProfilePressed,
    required this.onOptionsPressed,
  });

  final String? profileImageUrl;
  final int unreadCount;
  final VoidCallback onMessagesPressed;
  final VoidCallback onProfilePressed;
  final VoidCallback onOptionsPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      // En az 64: yazı büyütüldüğünde iki satır sığacak kadar uzar.
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Sığmazsa "Erzurum…" diye kesilmez, küçülür.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Erzurum Kampüs',
                    style: Theme.of(context)
                        .textTheme
                        .displaySmall
                        ?.copyWith(fontSize: 22),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Kampüste neler oluyor?',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: context.kcSub),
                  ),
                ),
              ],
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              _ToolbarButton(
                icon: Icons.chat_bubble_outline_rounded,
                ipucu: unreadCount > 0
                    ? 'Mesajlar, $unreadCount okunmamış'
                    : 'Mesajlar',
                onPressed: onMessagesPressed,
              ),
              if (unreadCount > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: IgnorePointer(
                    child: ExcludeSemantics(child: _MessageBadge(count: unreadCount)),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Profilim',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onProfilePressed,
              child: KisiAvatari(url: profileImageUrl, boyut: 40),
            ),
          ),
          const SizedBox(width: 8),
          _ToolbarButton(
            icon: Icons.more_vert_rounded,
            ipucu: 'Menü',
            onPressed: onOptionsPressed,
          ),
        ],
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.ipucu,
    required this.onPressed,
  });
  final IconData icon;
  final String ipucu;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: context.kcShadow,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        tooltip: ipucu,
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 20, color: context.kcText),
        onPressed: onPressed,
      ),
    );
  }
}

class _MessageBadge extends StatelessWidget {
  const _MessageBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.kcBg, width: 1.5),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _FeedTabBar extends StatelessWidget {
  const _FeedTabBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
  });

  final List<_TabDef> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: context.kcSurf2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.kcBord),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = i == selectedIndex;
          return Expanded(
            child: Semantics(
              button: true,
              selected: selected,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTabSelected(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: AppColors.accentGlow,
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            )
                          ]
                        : [],
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tabs[i].label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : context.kcSub,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

enum _FiltreAlani { universite, kategori, altKategori, esyaDurumu, hedefKitle, kelime }

class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.filter,
    required this.onRemove,
    required this.onTemizle,
  });

  final FilterOptions filter;
  final ValueChanged<_FiltreAlani> onRemove;
  final VoidCallback onTemizle;

  @override
  Widget build(BuildContext context) {
    final chips = <(_FiltreAlani, IconData, String)>[
      if (filter.etiket case final k? when k.isNotEmpty)
        (_FiltreAlani.kelime, Icons.search_rounded, k),
      if (filter.kategori case final k?)
        (_FiltreAlani.kategori, Icons.category_outlined, k),
      if (filter.altKategori case final a?)
        (_FiltreAlani.altKategori, Icons.subdirectory_arrow_right_rounded, a),
      if (filter.esyaDurumu case final d?)
        (
          _FiltreAlani.esyaDurumu,
          EsyaDurumu.bul(d)?.ikon ?? Icons.verified_outlined,
          d,
        ),
      if (filter.universite case final u?)
        (
          _FiltreAlani.universite,
          Icons.school_outlined,
          u.contains('Teknik') ? 'ETÜ' : 'Atatürk Üni.',
        ),
      if (filter.hedefKitle case final h?)
        (_FiltreAlani.hedefKitle, Icons.group_outlined, h),
    ];

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: const Cubic(0.25, 1, 0.5, 1),
      alignment: Alignment.topCenter,
      child: chips.isEmpty
          ? const SizedBox(width: double.infinity)
          : SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
                children: [
                  for (final (alan, ikon, etiket) in chips)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _FilterChipItem(
                        ikon: ikon,
                        label: etiket,
                        onDelete: () => onRemove(alan),
                      ),
                    ),
                  if (chips.length > 1)
                    TextButton(
                      onPressed: onTemizle,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: context.kcSub,
                      ),
                      child: const Text(
                        'Tümünü Temizle',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({
    required this.ikon,
    required this.label,
    required this.onDelete,
  });
  final IconData ikon;
  final String label;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label filtresini kaldır',
      excludeSemantics: true,
      child: Material(
        color: context.kcVurguZemin,
        shape: StadiumBorder(
          side: BorderSide(color: context.kcVurgu.withValues(alpha: 0.3)),
        ),
        child: InkWell(
          onTap: onDelete,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ikon, size: 14, color: context.kcVurgu),
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.kcVurgu,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Icon(Icons.close_rounded, size: 15, color: context.kcVurgu),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sekmede gösterilecek ilan yok ─────────────────────────────────────────────
class _BosAkis extends StatelessWidget {
  const _BosAkis({
    required this.paylasimTuru,
    required this.filtreli,
    required this.onTemizle,
    required this.onIlanVer,
    this.onDahaEski,
  });

  final String paylasimTuru;
  final bool filtreli;
  final VoidCallback onTemizle;
  final VoidCallback onIlanVer;
  final VoidCallback? onDahaEski;

  @override
  Widget build(BuildContext context) {
    if (filtreli) {
      return KampusDurum(
        ikon: Icons.filter_alt_off_rounded,
        ton: KampusTon.ipucu,
        baslik: onDahaEski == null
            ? 'Bu filtreye uyan ilan yok'
            : 'Son ilanlarda eşleşme yok',
        mesaj: onDahaEski == null
            ? 'Bir filtreyi kaldırınca daha fazla ilan görebilirsin.'
            : 'İstersen daha eski ilanlara da bakabilir ya da filtreleri temizleyebilirsin.',
        aksiyonEtiketi:
            onDahaEski == null ? 'Filtreleri Temizle' : 'Daha Eskilere Bak',
        aksiyonIkonu:
            onDahaEski == null ? Icons.restart_alt_rounded : Icons.history_rounded,
        aksiyon: onDahaEski ?? onTemizle,
        ikincilEtiket: onDahaEski == null ? null : 'Filtreleri Temizle',
        ikincil: onDahaEski == null ? null : onTemizle,
      );
    }
    final (ikon, baslik, mesaj) = switch (paylasimTuru) {
      PostType.kayipEsya => (
          Icons.travel_explore_rounded,
          'Kayıp eşya ilanı yok',
          'Bir şey bulduysan ya da kaybettiysen ilan ver; sahibine ulaşmasına yardım edelim.',
        ),
      PostType.bagis => (
          Icons.volunteer_activism_outlined,
          'Henüz bağış ilanı yok',
          'Kullanmadığın bir eşya başka bir öğrencinin işine yarayabilir.',
        ),
      _ => (
          Icons.storefront_outlined,
          'Henüz ikinci el ilan yok',
          'İlk ilanı sen ver, kampüsteki herkes görsün.',
        ),
    };
    return KampusDurum(
      ikon: ikon,
      baslik: baslik,
      mesaj: mesaj,
      aksiyonEtiketi: 'İlan Ver',
      aksiyonIkonu: Icons.add_rounded,
      aksiyon: onIlanVer,
    );
  }
}

// ── Yeni ilan düğmesi ─────────────────────────────────────────────────────────
// Kullanıcı aşağıdayken gelen ilanları duyurur; dokununca başa döner.
class _YeniIlanDugmesi extends StatelessWidget {
  const _YeniIlanDugmesi({required this.sayi, required this.onTap});

  final int sayi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gorunur = sayi > 0;
    return IgnorePointer(
      ignoring: !gorunur,
      child: AnimatedSlide(
        offset: gorunur ? Offset.zero : const Offset(0, -0.6),
        duration: Duration(milliseconds: gorunur ? 260 : 180),
        curve: const Cubic(0.25, 1, 0.5, 1),
        child: AnimatedOpacity(
          opacity: gorunur ? 1 : 0,
          duration: Duration(milliseconds: gorunur ? 200 : 140),
          child: Semantics(
            button: true,
            label: '$sayi yeni ilan, başa dön',
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      sayi == 1 ? '1 yeni ilan' : '$sayi yeni ilan',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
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

// ── Akışın sonu ───────────────────────────────────────────────────────────────
// Sonraki sayfa yükleniyor / okunamadı / hepsi görüldü.
class _AkisSonu extends StatelessWidget {
  const _AkisSonu({
    required this.yukleniyor,
    required this.hata,
    required this.cevrimDisi,
    required this.bitti,
    required this.filtreli,
    required this.onTekrar,
    this.onDahaEski,
  });

  final bool yukleniyor;
  final bool hata;
  final bool cevrimDisi;
  final bool bitti;
  final bool filtreli;
  final VoidCallback onTekrar;

  /// Birkaç sayfa okundu ama ekranda az ilan kaldı: devamı istenirse okunur.
  final VoidCallback? onDahaEski;

  @override
  Widget build(BuildContext context) {
    if (yukleniyor) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.accent),
          ),
        ),
      );
    }
    if (hata) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: KampusIpucu(
          ton: cevrimDisi ? KampusTon.bilgi : KampusTon.uyari,
          ikon: cevrimDisi ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
          baslik: cevrimDisi
              ? 'Devamı için bağlantı gerekiyor'
              : 'Daha fazla ilan yüklenemedi',
          mesaj: 'İnternetin gelince kaldığın yerden devam edebilirsin.',
          yogun: true,
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Tekrar Dene',
              ikon: Icons.refresh_rounded,
              onTap: onTekrar,
            ),
          ],
        ),
      );
    }
    if (bitti) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_outline_rounded, size: 16, color: context.kcSub),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                filtreli
                    ? 'Filtrene uyan ilanların hepsi bu kadar'
                    : 'Hepsini gördün · Yeni ilanlar geldikçe burada',
                style: TextStyle(fontSize: 12.5, color: context.kcSub),
              ),
            ),
          ],
        ),
      );
    }
    if (onDahaEski != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: TextButton.icon(
            onPressed: onDahaEski,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('Daha Eski İlanlara Bak'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              foregroundColor: context.kcVurgu,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}
