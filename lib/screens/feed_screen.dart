
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/screens/FilterBottomSheet.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/InboxScreen.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCard.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/screens/options_side_menu.dart';
import 'package:erzurum_kampus/services/ilan_akisi.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ad_banner_widget.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  // ── Firebase referansları ────────────────────────────────────────────────
  final _auth = FirebaseAuth.instance;
  final _db   = FirebaseFirestore.instance;
  String get _userId => _auth.currentUser?.uid ?? '';

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot>? _mesajSubscription;
  StreamSubscription<QuerySnapshot>? _blockedSubscription;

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

  String _paylasimTuru = 'İkinci El Eşya';
  int _tabIndex = 0;

  FilterOptions _aktifFiltre = FilterOptions();
  String? _profileImageUrl;
  int _unreadCount = 0;

  final ScrollController _scrollController = ScrollController();

  static const List<_TabDef> _tabs = [
    _TabDef(label: 'İkinci El',  paylasimTuru: 'İkinci El Eşya'),
    _TabDef(label: 'Kayıp Eşya', paylasimTuru: 'Kayıp Eşya'),
    _TabDef(label: 'Bağış',      paylasimTuru: 'Bağış'),
    _TabDef(label: 'Notlar',     paylasimTuru: 'Notlar'),
  ];

  IlanAkisi get _akis => _akislar.putIfAbsent(
        _paylasimTuru,
        () => IlanAkisi(
          paylasimTuru: _paylasimTuru,
          kullaniciUid: _userId.isEmpty ? null : _userId,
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.notifications_off_outlined, color: Colors.white, size: 20),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Kayıp eşya ve mesaj bildirimlerini almak için izin verin',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'İzin Ver',
          textColor: Colors.amber,
          onPressed: () => OneSignal.Notifications.requestPermission(true),
        ),
        duration: const Duration(seconds: 8),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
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
      } else {
        _engellenenDinle();
        _kontrolMesajlar();
      }
      // Hesap değişti: akışlar yeni kullanıcıyla (kendi ilanını hemen görme
      // kuralı için) yeniden kurulsun.
      if (user?.uid != oncekiUid) {
        oncekiUid = user?.uid;
        setState(_akislariKapat);
      }
    });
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
    if (f.etiket != null && f.etiket!.isNotEmpty) {
      final etiketler = post.etiketler;
      if (etiketler == null ||
          !etiketler.contains(f.etiket!.toLowerCase())) {
        return false;
      }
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
      onReset: () {
        _aktifFiltre = FilterOptions();
        _filtreDegisti();
      },
    );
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
    if (_userId.isEmpty) return;
    try {
      final doc = await _db.collection('users').doc(_userId).get();
      if (!doc.exists) return;
      final url = await ProfilFotografi.coz(_userId, doc.data());
      if (mounted) setState(() => _profileImageUrl = url);
    } catch (e) {
      debugPrint('Profil fotoğrafı okunamadı: $e');
    }
  }

  void _onTabChanged(int index) {
    // Notlar sekmesi: ayrı sayfaya yönlendir, tabIndex değişmez
    if (index == 3) {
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

    // Sekmenin akışı daha önce açıldıysa olduğu gibi, kaldığı yerden gelir.
    setState(() {
      _tabIndex = index;
      _paylasimTuru = _tabs[index].paylasimTuru;
    });
    _temizleTabaOzelFiltreler();
    _otomatikSayfa = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _kaydirildi();
    });
    _gerekirseDahaYukle();
  }

  void _temizleTabaOzelFiltreler() {
    if (_paylasimTuru != 'İkinci El Eşya') {
      _aktifFiltre.esyaDurumu = null;
    }
    if (_paylasimTuru != 'Kayıp Eşya' &&
        _aktifFiltre.kategori == 'Kimlik / Kart') {
      _aktifFiltre.kategori = null;
      _aktifFiltre.altKategori = null;
    }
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

  void _guestUyari() {
    // Önce kullanıcıya ufak bir bilgi veriyoruz
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bu işlem için giriş yapmalısınız.')),
    );
    
    // Sonra doğrudan Giriş/Kayıt sayfasına yönlendiriyoruz
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const GirisEkrani()),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  UI (Arayüzde değişiklik yok)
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
                
                // 1. MESAJLAR (INBOX) BUTONU
                onMessagesPressed: () {
                  if (_userId.isEmpty) {
                    _guestUyari(); // Giriş yapmamışsa uyar ve logine at
                  } else {
                    // Giriş yapmışsa Inbox'a gönder
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const InboxScreen()),
                    );
                  }
                },
                
                // 2. KENDİ PROFİLİNE GİTME BUTONU
                onProfilePressed: () {
                  if (_userId.isEmpty) {
                    _guestUyari();
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ProfileScreen(
                          userId: _userId,
                          nereden: 'KendiProfili', // Kendi profili olduğunu belirtiyoruz
                        ),
                      ),
                    );
                  }
                },
                
                
                // 3. SAĞ MENÜ (Burası zaten çalışıyordu)
                onOptionsPressed: () {
                  showOptionsSideMenu(context, paylasimTuru: _paylasimTuru);
                },
              ),
              // 🔥 KAYBOLAN SEKMELER (İkinci El, Kayıp Eşya, Bağış) BURADA 🔥
              _FeedTabBar(
                tabs: _tabs,
                selectedIndex: _tabIndex,
                onTabSelected: _onTabChanged,
              ),

              // 🔥 KAYBOLAN AKTİF FİLTRE BALONCUKLARI BURADA 🔥
              _ActiveFilterChips(
                filter: _aktifFiltre,
                onRemove: (field) {
                  setState(() {
                    if (field == 'universite') _aktifFiltre.universite = null;
                    if (field == 'kategori') _aktifFiltre.kategori = null;
                    if (field == 'altKategori') _aktifFiltre.altKategori = null;
                    if (field == 'esyaDurumu') _aktifFiltre.esyaDurumu = null;
                    if (field == 'hedefKitle') _aktifFiltre.hedefKitle = null;
                    if (field == 'etiket') _aktifFiltre.etiket = null;
                  });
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
        bottomNavigationBar: const SafeArea(
          child: AdBannerWidget(),
        ),
      ),
    );
  }

  Widget _buildListe() {
    final akis = _akis;
    final ilanlar = _postListesi;

    if (ilanlar.isEmpty) {
      final hata = akis.hata != null;
      final araniyor = akis.ilkYukleme ||
          akis.sayfaYukleniyor ||
          (akis.dahaVar &&
              akis.sayfaHatasi == null &&
              _otomatikSayfa < _otomatikSayfaSiniri);
      // Boşken de kaydırılabilir: aşağı çekip yenilemek her durumda çalışsın.
      return LayoutBuilder(
        builder: (context, kutu) => ListView(
          key: PageStorageKey('akis_bos_$_paylasimTuru'),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: kutu.maxHeight,
              child: hata
                  ? _HataDurumu(onTekrar: _yenile)
                  : araniyor
                      ? const _LoadingIndicator()
                      : _EmptyState(
                          paylasimTuru: _paylasimTuru,
                          filtreli: !_aktifFiltre.isEmpty,
                        ),
            ),
          ],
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
            onTekrar: akis.dahaFazlaYukle,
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
          child: PostCard(
            post: post,
            onTap: () {},
            onMessage: () {},
            onBookmark: () {},
            currentUserId: _userId,
          ),
        );
      },
    );
  }

  Widget _buildFabs() {
    final filterLabel = _aktifFiltre.activeCount > 0
        ? 'Filtrele (${_aktifFiltre.activeCount})'
        : 'Filtrele';

    // Column yerine Row kullanıyoruz ki butonlar yan yana gelsin
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end, // Butonları sağa yaslar
      crossAxisAlignment: CrossAxisAlignment.center, // Dikeyde ortalar
      children: [
        // 1. Soldaki Buton (Filtrele)
        FloatingActionButton.extended(
          heroTag: 'fab_filter',
          onPressed: _filtreAc,
          label: Text(
            filterLabel,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Colors.white,
              fontSize: 14,
            ),
          ),
          icon: const Icon(Icons.filter_list_rounded, color: Colors.white, size: 20),
          backgroundColor: _aktifFiltre.isEmpty ? AppColors.primary : AppColors.accent,
          elevation: 3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        ),
        
        // İki buton arasındaki yatay boşluk (height yerine width yaptık)
        const SizedBox(width: 11), 
        
       // 2. Sağdaki Buton (İlan Paylaş)
        FloatingActionButton(
          heroTag: 'fab_post',
          onPressed: () {
            if (_userId.isEmpty) {
              _guestUyari(); // Giriş yapmamışsa uyar
            } else {
              // GİRİŞ YAPMIŞSA YENİ İLAN SAYFASINA GİT
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const NewPostScreen(), // Sayfanın adını kontrol et
                ),
              );
            }
          },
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
//  ALT BİLEŞENLER (Buradan aşağısı arayüz kodları, değişiklik yapılmadı)
// ══════════════════════════════════════════════════════════════════════════════

class _TabDef {
  const _TabDef({required this.label, required this.paylasimTuru});
  final String label;
  final String paylasimTuru;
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
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Erzurum Kampüs',
                  style: Theme.of(context)
                      .textTheme
                      .displaySmall
                      ?.copyWith(fontSize: 22),
                ),
                Text(
                  'Kampüste neler oluyor?',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              _ToolbarButton(
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: onMessagesPressed,
              ),
              if (unreadCount > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: _MessageBadge(count: unreadCount),
                ),
            ],
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onProfilePressed,
            child: _ProfileAvatar(imageUrl: profileImageUrl),
          ),
          const SizedBox(width: 8),
          _ToolbarButton(
            icon: Icons.more_vert_rounded,
            onPressed: onOptionsPressed,
          ),
        ],
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({required this.icon, required this.onPressed});
  final IconData icon;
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
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 20, color: context.kcText),
        onPressed: onPressed,
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({this.imageUrl});
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl != null && imageUrl!.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl      : imageUrl!,
        memCacheWidth : 80,
        memCacheHeight: 80,
        imageBuilder: (context, imageProvider) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.accentSoft,
            boxShadow: [
              BoxShadow(
                color: AppColors.shadowSoft,
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
            image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
          ),
        ),
        placeholder: (context, url) => _buildPlaceholder(),
        errorWidget: (context, url, error) => _buildPlaceholder(),
      );
    }
    return _buildPlaceholder();
  }

  // Resim yüklenirken veya resim yoksa gösterilecek yuvarlak adam ikonu
  Widget _buildPlaceholder() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.accentSoft,
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowSoft,
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(Icons.person_rounded, size: 22, color: AppColors.accent),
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
        border: Border.all(color: Colors.white, width: 1.5),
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
            child: GestureDetector(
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
                child: Text(
                  tabs[i].label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : context.kcSub,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.filter,
    required this.onRemove,
  });

  final FilterOptions filter;
  final ValueChanged<String> onRemove;

  static String _kisalt(String uni) {
    if (uni.contains('Teknik')) return 'ETÜ';
    if (uni.contains('Atatürk')) return 'ATA';
    return uni;
  }

  @override
  Widget build(BuildContext context) {
    final chips = <(String field, String label)>[
      if (filter.universite != null)
        ('universite', '🎓 ${_kisalt(filter.universite!)}'),
      if (filter.kategori != null)
        ('kategori', '📦 ${filter.kategori}'),
      if (filter.altKategori != null)
        ('altKategori', '→ ${filter.altKategori}'),
      if (filter.esyaDurumu != null)
        ('esyaDurumu', '🔖 ${filter.esyaDurumu}'),
      if (filter.hedefKitle != null)
        ('hedefKitle', '👥 ${filter.hedefKitle}'),
      if (filter.etiket != null && filter.etiket!.isNotEmpty)
        ('etiket', '🏷️ ${filter.etiket}'),
    ];

    if (chips.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chips.length,
        itemBuilder: (_, i) {
          final (field, label) = chips[i];
          return Padding(
            padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
            child: _FilterChipItem(
              label: label,
              onDelete: () => onRemove(field),
            ),
          );
        },
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({required this.label, required this.onDelete});
  final String label;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 10, right: 6, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.accent.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: const Icon(
              Icons.close_rounded,
              size: 14,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingIndicator extends StatelessWidget {
  const _LoadingIndicator();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(
        color: AppColors.accent,
        strokeWidth: 2.5,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.paylasimTuru, this.filtreli = false});
  final String paylasimTuru;
  final bool filtreli;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String msg) = switch (paylasimTuru) {
      _ when filtreli  => (Icons.filter_alt_off_outlined, 'Bu filtreye uyan ilan yok'),
      'İkinci El Eşya' => (Icons.storefront_outlined, 'Henüz ikinci el ilan yok'),
      'Kayıp Eşya'     => (Icons.search_off_rounded, 'Kayıp eşya ilanı bulunamadı'),
      'Bağış'          => (Icons.volunteer_activism_outlined, 'Henüz bağış ilanı yok'),
      _                => (Icons.inbox_outlined, 'İlan bulunamadı'),
    };

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: AppColors.textMuted),
          const SizedBox(height: 16),
          Text(
            msg,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 8),
          Text(
            filtreli
                ? 'Filtreleri değiştirip yeniden bakabilirsin'
                : 'Aşağı çekerek yenile',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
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
    required this.onTekrar,
  });

  final bool yukleniyor;
  final bool hata;
  final bool cevrimDisi;
  final bool bitti;
  final VoidCallback onTekrar;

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
            Icon(Icons.check_circle_outline_rounded, size: 16, color: context.kcMuted),
            const SizedBox(width: 6),
            Text(
              'Hepsini gördün · Yeni ilanlar geldikçe burada',
              style: TextStyle(fontSize: 12, color: context.kcMuted),
            ),
          ],
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}

// ── İlk sayfa okunamadı ───────────────────────────────────────────────────────
class _HataDurumu extends StatelessWidget {
  const _HataDurumu({required this.onTekrar});

  final Future<void> Function() onTekrar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: KampusIpucu(
          ton: KampusTon.uyari,
          ikon: Icons.cloud_off_rounded,
          baslik: 'İlanlar yüklenemedi',
          mesaj: 'Bağlantını kontrol edip tekrar dener misin? Aşağı çekerek de yenileyebilirsin.',
          aksiyonlar: [
            KampusIpucuAksiyonu(
              etiket: 'Tekrar Dene',
              ikon: Icons.refresh_rounded,
              vurgulu: true,
              onTap: () => onTekrar(),
            ),
          ],
        ),
      ),
    );
  }
}
