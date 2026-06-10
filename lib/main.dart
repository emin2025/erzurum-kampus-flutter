import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/screens/login_screen.dart';
import 'package:erzurum_kampus/screens/notes/Note.dart';
import 'package:erzurum_kampus/screens/notes/NoteDetailScreen.dart';
import 'package:erzurum_kampus/services/theme_service.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await MobileAds.instance.initialize();
  await ThemeService.instance.load();

  await NotificationService.instance.initialize();

  // Chat bildirimine tıklanınca ilgili ChatScreen'e yönlendir.
  NotificationService.registerChatCallback((senderUserId) {
    NotificationService.navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(hedefUserId: senderUserId),
      ),
    );
  });

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  await initializeDateFormatting('tr_TR', null);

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
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final online = state == AppLifecycleState.resumed;
    _setOnline(uid, online);
  }

  void _initPresence() {
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _currentUid = user.uid;
        _setOnline(user.uid, true);
      } else if (_currentUid != null) {
        // Kullanıcı çıkış yaptı — offline yap
        _setOnline(_currentUid!, false);
        _currentUid = null;
      }
    });
  }

  void _setOnline(String uid, bool online) {
    FirebaseFirestore.instance.collection('users').doc(uid).update({
      'isOnline': online,
      'lastSeen': FieldValue.serverTimestamp(),
    }).catchError((_) {});
  }

  void _initDeepLinks() {
    _appLinks = AppLinks();

    _appLinks.getInitialLink().then((uri) {
      if (uri != null) _ilanaYonlendir(uri);
    });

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
        NotificationService.navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (context) => PostDetailScreen(postId: postId),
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

  Future<void> _notaYonlendir(String noteId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('notes')
          .doc(noteId)
          .get();
      if (!doc.exists) return;
      final note = Note.fromMap(doc.data()!, doc.id);
      NotificationService.navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => NoteDetailScreen(
            note: note,
            currentUserId: FirebaseAuth.instance.currentUser?.uid,
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance,
      builder: (_, themeMode, __) {
        return MaterialApp(
          navigatorKey: NotificationService.navigatorKey,
          title: 'Erzurum Kampüs',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Sistem karanlık modu devre dışı — sadece uygulama içi toggle çalışır
          themeMode: themeMode,
          home: const LoginScreen(),
        );
      },
    );
  }
}
