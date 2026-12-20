import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_talepleri_ekrani.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NotificationService — bildirim izni, abonelik kimliği ve tıklamalar
//
//  Bildirimleri uygulama GÖNDERMEZ: Firestore'a yazılan olaya (mesaj, not
//  talebi…) bakarak sunucu gönderir (functions/index.js). OneSignal
//  anahtarı yalnızca sunucuda durur.
// ─────────────────────────────────────────────────────────────────────────────

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _appId = '91f1b684-c228-4c9a-9fa6-14a1bf370680';

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static void Function(String senderUserId)? _chatCallback;
  static void registerChatCallback(void Function(String senderUserId) cb) {
    _chatCallback = cb;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BAŞLAT
  // ══════════════════════════════════════════════════════════════════════════

  /// İzin burada istenmez: sistem penceresi açılışı bekletiyordu (ilk
  /// kurulumda uygulama, kullanıcı pencereye cevap verene kadar açılmıyordu).
  /// İzin, kullanıcı akışı gördükten sonra [izinIste] ile sorulur.
  Future<void> initialize() async {
    OneSignal.initialize(_appId);

    // Token hazır olduğunda Firestore'a kaydet
    OneSignal.User.pushSubscription.addObserver((state) {
      final newId = state.current.id;
      if (newId != null && newId.isNotEmpty) {
        _tokenGelinceFirsatStoruna(newId);
      }
    });

    OneSignal.Notifications.addClickListener((event) {
      final data = event.notification.additionalData;
      if (data == null) return;

      final type = data['type']?.toString() ?? '';
      if (type == 'chat') {
        final senderUid = data['senderUserId']?.toString().trim() ?? '';
        if (senderUid.isNotEmpty) _chatCallback?.call(senderUid);
        return;
      }

      // Ders notu bildirimleri: talep geldi (satıcı), talep onaylandı /
      // not talebi karşılandı (alıcı).
      final noteId = data['noteId']?.toString().trim() ?? '';
      if (noteId.isNotEmpty &&
          (type == 'notTalebi' || type == 'notErisim' || type == 'noteTalep')) {
        _notuAc(noteId, talepler: type == 'notTalebi');
        return;
      }

      final postId = data['postId']?.toString().trim() ?? '';
      if (postId.isNotEmpty) _openPostDetail(postId);
    });

    OneSignal.Notifications.addForegroundWillDisplayListener((event) {
      event.preventDefault();
      event.notification.display();
    });
  }

  /// Sistem izin penceresini gösterir; daha önce sorulduysa (reddedildiyse)
  /// false döner, çağıran yumuşak bir hatırlatma gösterebilir.
  Future<bool> izinIste() async {
    if (OneSignal.Notifications.permission) return true;
    if (!await OneSignal.Notifications.canRequest()) return false;
    return OneSignal.Notifications.requestPermission(true);
  }

  // ── Token gelince Firestore güncelle ──────────────────────────────────────

  Future<void> _tokenGelinceFirsatStoruna(String token) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'pushToken': token});
    } catch (_) {}
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DETAY SAYFASINI AÇ
  // ══════════════════════════════════════════════════════════════════════════

  void _openPostDetail(String postId) {
    navigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => PostDetailScreen(postId: postId),
    ));
  }

  /// Notu açar; satıcıya gelen talep bildiriminde doğrudan talepler listesi.
  /// Not silinmişse ya da erişim yoksa ekranlar bunu kendileri anlatır.
  void _notuAc(String noteId, {required bool talepler}) {
    if (FirebaseAuth.instance.currentUser == null) return;
    navigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => talepler
          ? NotTalepleriEkrani(notId: noteId)
          : NotDetayEkrani(notId: noteId),
    ));
  }
}
