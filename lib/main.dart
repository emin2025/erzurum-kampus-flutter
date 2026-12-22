import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:erzurum_kampus/core/sayfa_yonlendirici.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/services/aktif_sohbet.dart';
import 'package:erzurum_kampus/services/hesap_silme_service.dart';
import 'package:erzurum_kampus/services/kullanici_profil_senkron.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/oturum_servisi.dart';
import 'package:erzurum_kampus/services/sohbet_temizleyici.dart';
import 'package:erzurum_kampus/services/theme_service.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // İnternet kesilince yükleme varsayılan on dakika boyunca sessizce
  // denenmesin; kullanıcı kısa sürede haberdar olup yeniden denesin.
  FirebaseStorage.instance
    ..setMaxUploadRetryTime(const Duration(seconds: 75))
    ..setMaxOperationRetryTime(const Duration(seconds: 20));

  // Reklam SDK'sı burada beklenmez: ilk reklam alanı onu başlatır
  // (bkz. ReklamSdk). Kalan hazırlıklar birbirinden bağımsız, birlikte yürür.
  await Future.wait([
    ThemeService.instance.load(),
    AdConsentService.instance.load(),
    KapatilanIpuclari.yukle(),
    initializeDateFormatting('tr_TR', null),
  ]);

  // Giriş ekranlarındaki Outfit yazı tipinin lisansı (SIL OFL 1.1).
  LicenseRegistry.addLicense(() async* {
    final metin = await rootBundle.loadString('assets/fonts/Outfit-OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Outfit'], metin);
  });

  // Bilgilendirme bildirimleri (KampusToast) her ekranın üstünde, sayfa
  // kapansa bile görünebilsin diye kök navigator'a bağlanır.
  KampusToast.navigatorKey = NotificationService.navigatorKey;
  SayfaYonlendirici.navigatorKey = NotificationService.navigatorKey;

  // Chat bildirimine tıklanınca ilgili ChatScreen'e yönlendir.
  NotificationService.registerChatCallback((senderUserId) {
    SayfaYonlendirici.ac((nav) {
      final benim = FirebaseAuth.instance.currentUser?.uid;
      // O sohbet zaten ekrandaysa üstüne ikincisi açılmaz.
      if (benim != null &&
          AktifSohbet.simdiki ==
              SohbetTemizleyici.sohbetKimligi(benim, senderUserId)) {
        return;
      }
      nav.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(hedefUserId: senderUserId),
        ),
      );
    });
  });

  // Tıklama dinleyicisi burada kurulur; uygulamayı açan bildirim hemen
  // iletilebildiği için sohbet yönlendirmesi önceden hazır olmalı.
  await NotificationService.instance.initialize();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // iPad'de tüm yönlere izin ver (Info.plist'ten); iPhone ve Android'de dikey kilitle
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final shortestSide = view.physicalSize.shortestSide / view.devicePixelRatio;
  if (shortestSide < 600) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  runApp(const ErzurumKampusApp());
}

class ErzurumKampusApp extends StatefulWidget {
  const ErzurumKampusApp({super.key});

  @override
  State<ErzurumKampusApp> createState() => _ErzurumKampusAppState();
}

class _ErzurumKampusAppState extends State<ErzurumKampusApp>
    with WidgetsBindingObserver {
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<User?>? _authSub;
  String? _currentUid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initDeepLinks();
    _initPresence();
    _askAdConsentOnce();
  }

  /// KVKK: Kişiselleştirilmiş reklam için açık rızayı ilk açılışta bir kez sor.
  void _askAdConsentOnce() {
    if (AdConsentService.instance.hasAsked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Bildirim izni penceresiyle ve açılış animasyonuyla (3 sn) çakışmasın:
      // animasyonun ortasında açılan pencere akışı keser.
      Future.delayed(const Duration(milliseconds: 3800), () {
        final ctx = NotificationService.navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          AdConsentService.instance.askOnceIfNeeded(ctx);
        }
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSubscription?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final k = FirebaseAuth.instance.currentUser;
    if (k == null || !GirisServisi.oturumGecerli(k)) return;
    switch (state) {
      case AppLifecycleState.resumed:
        OturumServisi.cevrimiciYaz(k.uid, true);
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        OturumServisi.cevrimiciYaz(k.uid, false);
      case AppLifecycleState.inactive:
        // Bildirim çubuğu çekildi ya da bir izin penceresi açıldı: kişi hâlâ
        // uygulamada; boşuna yazma yapılmaz.
        break;
    }
  }

  void _initPresence() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      // Doğrulanmamış e-posta hesabı yalnızca kod/bağlantı göndermek için
      // birkaç saniyeliğine açılır; uygulamaya girmiş sayılmaz.
      if (user != null && !GirisServisi.oturumGecerli(user)) return;
      if (user != null) {
        _currentUid = user.uid;
        OturumServisi.cevrimiciYaz(user.uid, true);
        // tamAd / adAnahtar alanlarını doğrula (kayıp eşya eşleştirmesi için)
        unawaited(KullaniciProfilSenkron.senkronEt(user.uid));
        _arsivTemizliginiPlanla(user.uid);
      } else if (_currentUid != null) {
        // Oturum kapandı. Çevrimdışı bilgisi çıkıştan ÖNCE yazılır
        // (OturumServisi.cikisYap); burada artık yetki yoktur.
        _currentUid = null;
        OturumServisi.unut();
      }
    });
  }

  /// Yönetici oturumunda, açılış yükü geçtikten sonra 30 günü dolan silinmiş
  /// hesap arşivlerini temizler (günde en fazla bir kez).
  void _arsivTemizliginiPlanla(String uid) {
    if (!Yonetici.mi(uid)) return;
    Future.delayed(const Duration(seconds: 20), () async {
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      final adet = await SilinenHesapTemizleyici.gerekirseCalistir(uid);
      if (adet > 0) {
        KampusToast.bilgi(
          'Arşiv temizlendi',
          mesaj: '30 günü dolan $adet silinmiş hesabın verisi kalıcı olarak silindi.',
          ikon: Icons.cleaning_services_rounded,
        );
      }
    });
  }

  void _initDeepLinks() {
    _appLinks = AppLinks();

    // Uygulamayı açan ilk bağlantı da bu akıştan gelir; ayrıca
    // getInitialLink() okunursa aynı sayfa iki kez açılır.
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      _ilanaYonlendir(uri);
    }, onError: (err) {
    });
  }

  void _ilanaYonlendir(Uri uri) {
    // HTTPS Universal/App Links:  uri.path == '/post' veya '/note'
    // iOS custom scheme:          uri.host == 'post' veya 'note'
    final isPost = uri.path == '/post' || uri.host == 'post';
    final isNote = uri.path == '/note' || uri.host == 'note';

    if (isPost) {
      final String? postId = uri.queryParameters['postId'];
      if (postId != null && postId.isNotEmpty) {
        SayfaYonlendirici.ac(
          (nav) => nav.push(
            MaterialPageRoute(
              builder: (context) => PostDetailScreen(postId: postId),
            ),
          ),
        );
      }
    } else if (isNote) {
      final String? noteId = uri.queryParameters['noteId'];
      if (noteId != null && noteId.isNotEmpty) {
        _notaYonlendir(noteId);
      }
    }
  }

  void _notaYonlendir(String noteId) =>
      SayfaYonlendirici.ac((nav) => notuKimliktenAc(nav, noteId));

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance,
      builder: (_, themeMode, _) {
        return MaterialApp(
          navigatorKey: NotificationService.navigatorKey,
          title: 'Erzurum Kampüs',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Sistem karanlık modu devre dışı — sadece uygulama içi toggle çalışır
          themeMode: themeMode,
          // Yazı boyutu ayarına uyulur; kartlardaki tek satırlık bilgiler
          // taşmasın diye en fazla %35 büyür.
          builder: (_, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.85,
            maxScaleFactor: 1.35,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const GirisEkrani(acilis: true),
        );
      },
    );
  }
}
