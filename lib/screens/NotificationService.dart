import 'dart:convert';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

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

  // Aynı kişiye 30 saniye içinde tekrar bildirim gönderme
  static final Map<String, DateTime> _lastSent = {};
  static const _cooldown = Duration(seconds: 30);

  static bool _canSend(String key) {
    final last = _lastSent[key];
    if (last == null || DateTime.now().difference(last) > _cooldown) {
      _lastSent[key] = DateTime.now();
      return true;
    }
    return false;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BAŞLAT
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> initialize() async {
    OneSignal.initialize(_appId);
    await OneSignal.Notifications.requestPermission(true);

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

      final postId = data['postId']?.toString().trim() ?? '';
      if (postId.isNotEmpty) _openPostDetail(postId);
    });

    OneSignal.Notifications.addForegroundWillDisplayListener((event) {
      event.preventDefault();
      event.notification.display();
    });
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
  //  MESAJ BİLDİRİMİ GÖNDER
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> sendMesajBildirimi({
    required String hedefPushToken,
    required String gonderenAd,
    required String gonderenUserId,
    required String mesaj,
    required String oneSignalRestApiKey,
  }) async {
    if (hedefPushToken.isEmpty || oneSignalRestApiKey.isEmpty) return;
    if (!_canSend(hedefPushToken)) return;

    try {
      await http.post(
        Uri.parse('https://onesignal.com/api/v1/notifications'),
        headers: {
          'Content-Type':  'application/json',
          'Authorization': 'Basic $oneSignalRestApiKey',
        },
        body: jsonEncode({
          'app_id':                   _appId,
          'include_subscription_ids': [hedefPushToken],
          'headings':  {'en': gonderenAd.isNotEmpty ? gonderenAd : 'Yeni Mesaj'},
          'contents':  {'en': mesaj.isNotEmpty ? mesaj : '📷 Resim'},
          'data': {
            'type':         'chat',
            'senderUserId': gonderenUserId,
          },
        }),
      );
    } catch (_) {}
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  KAYIP EŞYA BİLDİRİMİ GÖNDER
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> sendKayipEsyaNotification({
    required String postId,
    required String kayipEsyaSahibi,
    required String oneSignalRestApiKey,
  }) async {
    if (kayipEsyaSahibi.trim().isEmpty || oneSignalRestApiKey.isEmpty ||
        postId.trim().isEmpty) return;

    final arananNorm = _normalize(kayipEsyaSahibi.trim());
    final snapshot =
        await FirebaseFirestore.instance.collection('users').get();

    String? targetPushToken;
    String? gercekIsim;

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final tamAd = '${data['ad'] ?? ''} ${data['soyad'] ?? ''}'.trim();
      if (_normalize(tamAd) == arananNorm) {
        targetPushToken = data['pushToken'] as String?;
        gercekIsim = tamAd;
        break;
      }
    }

    if (targetPushToken == null || targetPushToken.isEmpty) return;

    try {
      await http.post(
        Uri.parse('https://onesignal.com/api/v1/notifications'),
        headers: {
          'Content-Type':  'application/json',
          'Authorization': 'Basic $oneSignalRestApiKey',
        },
        body: jsonEncode({
          'app_id':                   _appId,
          'include_subscription_ids': [targetPushToken],
          'headings':  {'en': 'Kayıp Eşyan Bulunmuş Olabilir! 🥳'},
          'contents':  {
            'en': '$gercekIsim, biri senin adına bir kayıp eşya ilanı paylaştı.',
          },
          'data': {'postId': postId.trim()},
        }),
      );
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

  // ══════════════════════════════════════════════════════════════════════════
  //  YARDIMCI
  // ══════════════════════════════════════════════════════════════════════════

  String _normalize(String text) {
    if (text.isEmpty) return '';
    return text
        .toLowerCase()
        .replaceAll('ğ', 'g').replaceAll('ü', 'u').replaceAll('ş', 's')
        .replaceAll('ı', 'i').replaceAll('ö', 'o').replaceAll('ç', 'c')
        .replaceAll('İ', 'i').replaceAll('I', 'i')
        .replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
