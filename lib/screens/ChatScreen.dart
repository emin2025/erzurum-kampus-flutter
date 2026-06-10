
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';

const _kAdminUid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

// ─────────────────────────────────────────────────────────────────────────────
//  MODEL: PostTeklif
// ─────────────────────────────────────────────────────────────────────────────

class PostTeklif {
  final String postId;
  final String baslik;
  final String? resimUrl;
  final String? fiyat;
  final String? kategori;

  const PostTeklif({
    required this.postId,
    required this.baslik,
    this.resimUrl,
    this.fiyat,
    this.kategori,
  });

  Map<String, dynamic> toMap() => {
        'postId': postId,
        'baslik': baslik,
        'resimUrl': resimUrl,
        'fiyat': fiyat,
        'kategori': kategori,
      };

  factory PostTeklif.fromMap(Map<String, dynamic> map) => PostTeklif(
        postId: map['postId'] ?? '',
        baslik: map['baslik'] ?? '',
        resimUrl: map['resimUrl'],
        fiyat: map['fiyat'],
        kategori: map['kategori'],
      );
}

// ─────────────────────────────────────────────────────────────────────────────
//  CHATSCREEN
// ─────────────────────────────────────────────────────────────────────────────

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.hedefUserId,
    this.kategori,
    this.teklifMesaj,
    this.teklifPostId,
    this.teklifPostBaslik,
    this.teklifPostResim,
    this.teklifPostFiyat,
  });

  final String hedefUserId;
  final String? kategori;
  final String? teklifMesaj;
  final String? teklifPostId;
  final String? teklifPostBaslik;
  final String? teklifPostResim;
  final String? teklifPostFiyat;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  // ── Firebase ──────────────────────────────────────────────────────────────
  final _db   = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  late final String _currentUserId;
  late final String _chatId;

  // ── UI ────────────────────────────────────────────────────────────────────
  final TextEditingController _msgCtrl    = TextEditingController();
  final ScrollController       _scrollCtrl = ScrollController();
  final FocusNode              _focusNode  = FocusNode();

  // ── setState gerektiren (çok nadir değişen) state ─────────────────────────
  String  _hedefAd           = '';
  String? _hedefProfilUrl;
  String? _hedefPushToken;
  String  _benimAd           = '';
  String  _oneSignalKey      = '';
  bool    _isBlockedByMe     = false;
  bool    _isBlockedByTarget = false;
  bool    _isUploadingImage  = false;

  // ── ValueNotifier'lar — setState olmadan rebuild tetikler ─────────────────
  // Bu sayede kullanıcı yazarken mesaj listesi YENİDEN BUILD OLMAZ.
  final ValueNotifier<bool>    _hasText        = ValueNotifier(false);
  final ValueNotifier<bool>    _isTypingNotif  = ValueNotifier(false);
  final ValueNotifier<bool>    _showScrollDown = ValueNotifier(false);
  final ValueNotifier<bool>    _isOnline       = ValueNotifier(false);
  StreamSubscription?          _onlineSub;

  // ── İç durum ──────────────────────────────────────────────────────────────
  bool _amITyping         = false;
  bool _initialScrollDone = false;
  int  _lastDocCount      = 0;
  bool _hasPendingTeklif  = false;
  Map<String, dynamic>? _pendingReply; // yanıtlanacak mesaj önizlemesi

  // Seen güncellemelerini build dışında topluca yapmak için:
  final Set<DocumentReference> _pendingSeenRefs = {};
  bool _seenFlushScheduled = false;

  // ── Subscriptions ─────────────────────────────────────────────────────────
  StreamSubscription? _myBlockSub;
  StreamSubscription? _targetBlockSub;
  StreamSubscription? _typingSub;
  Timer?              _typingTimer;

  // ── Animasyonlar ──────────────────────────────────────────────────────────
  late final AnimationController _fabAnim;

  // ─────────────────────────────────────────────────────────────────────────
  //  INIT / DISPOSE
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();

    _fabAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    final user = _auth.currentUser;
    if (user == null || widget.hedefUserId.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
      return;
    }
    _currentUserId = user.uid;
    _chatId        = _genChatId(_currentUserId, widget.hedefUserId);

    _loadTargetUser();
    _loadCurrentUserName();
    _loadApiKey();
    _listenBlockStatus();
    _listenTyping();
    _listenOnlineStatus();
    // Kullanıcının aktif sohbetini Firestore'a yaz — bildirim filtresi için
    _db.collection('users').doc(_currentUserId)
        .update({'activeChat': _chatId}).catchError((_) {});
    _scrollCtrl.addListener(_onScroll);

    // Yalnızca gönder butonunun durumu (hasText) değişirse rebuild yap
    // Mesaj listesi HİÇ ETKİLENMEZ
    _msgCtrl.addListener(() {
      final hasText = _msgCtrl.text.trim().isNotEmpty;
      if (_hasText.value != hasText) {
        _hasText.value = hasText;
      }
      _sendTypingIndicator(_msgCtrl.text.isNotEmpty);
    });

    // Teklif mesajı varsa input'a yaz
    if (widget.teklifMesaj != null && widget.teklifMesaj!.isNotEmpty) {
      _msgCtrl.text  = widget.teklifMesaj!;
      _hasText.value = true;
    }

    // Teklif varsa ön izleme moduna geç (artık otomatik gönderilmiyor)
    if (widget.teklifPostId != null && widget.teklifPostId!.isNotEmpty) {
      _hasPendingTeklif = true;
      _hasText.value    = true; // gönder butonu aktif olsun
    }
  }

  @override
  void dispose() {
    _myBlockSub?.cancel();
    _targetBlockSub?.cancel();
    _typingSub?.cancel();
    _onlineSub?.cancel();
    _typingTimer?.cancel();
    _fabAnim.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    _hasText.dispose();
    _isTypingNotif.dispose();
    _showScrollDown.dispose();
    _isOnline.dispose();

    // Aktif sohbeti temizle
    _db.collection('users').doc(_currentUserId)
        .update({'activeChat': FieldValue.delete()}).catchError((_) {});
    // Yazıyor göstergesini kapat
    _db
        .collection('typing')
        .doc(_chatId)
        .collection('users')
        .doc(_currentUserId)
        .delete()
        .catchError((_) {});
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  SCROLL
  // ─────────────────────────────────────────────────────────────────────────

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    // reverse:true ile pixels==0 en yeni mesajlar, pixels>0 yukarı kaydırılmış
    final notAtBottom = _scrollCtrl.position.pixels > 120;
    if (_showScrollDown.value != notAtBottom) {
      _showScrollDown.value = notAtBottom;
    }
  }

  void _scrollToBottom({bool animated = true}) {
    if (!_scrollCtrl.hasClients) return;
    if (animated) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollCtrl.jumpTo(0);
    }
  }

  // Yeni mesaj gelince scroll yönetimi
  void _handleScrollAfterUpdate(int newCount) {
    if (!_initialScrollDone && newCount > 0) {
      _initialScrollDone = true;
      _lastDocCount = newCount;
      // reverse:true ile liste zaten en yeni mesajda (pixels=0) başlar, ek scroll gerekmez
      return;
    }

    if (newCount > _lastDocCount) {
      _lastDocCount = newCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollCtrl.hasClients) return;
        // Kullanıcı en altta (yeni mesajlarda) ise otomatik kaydır
        if (_scrollCtrl.position.pixels < 200) {
          _scrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  SEEN GÜNCELLEMELER (build dışında toplu)
  // ─────────────────────────────────────────────────────────────────────────

  // itemBuilder içinde doğrudan Firestore write yaparsak:
  //   write → snapshot → rebuild → write → ... döngüsü oluşur ve titrer.
  // Bunun yerine referansları toplayıp frame bittikten sonra tek batch'te yaparız.
  void _queueSeen(DocumentReference ref) {
    _pendingSeenRefs.add(ref);
    if (_seenFlushScheduled) return;
    _seenFlushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _seenFlushScheduled = false;
      if (_pendingSeenRefs.isEmpty || !mounted) return;
      final batch = _db.batch();
      for (final r in _pendingSeenRefs) {
        batch.update(r, {'seen': true});
      }
      _pendingSeenRefs.clear();
      batch.commit().catchError((_) {});
      _db
          .collection('users')
          .doc(_currentUserId)
          .collection('inbox')
          .doc(widget.hedefUserId)
          .update({'seen': true}).catchError((_) {});
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  YARDIMCI
  // ─────────────────────────────────────────────────────────────────────────

  String _genChatId(String a, String b) =>
      a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

  Future<void> _loadTargetUser() async {
    try {
      final doc = await _db.collection('users').doc(widget.hedefUserId).get();
      if (!doc.exists || !mounted) return;
      final d   = doc.data() as Map<String, dynamic>? ?? {};
      final ad  = d['ad']    as String? ?? '';
      final soy = d['soyad'] as String? ?? '';
      _hedefPushToken = d['pushToken'] as String?;

      setState(() => _hedefAd = '$ad $soy'.trim());

      try {
        final url = await FirebaseStorage.instance
            .ref('profil_images/${widget.hedefUserId}_.jpg')
            .getDownloadURL();
        if (mounted) setState(() => _hedefProfilUrl = url);
      } catch (_) {}
    } catch (_) {}
  }

  Future<void> _loadCurrentUserName() async {
    try {
      final doc = await _db.collection('users').doc(_currentUserId).get();
      if (!doc.exists) return;
      final d   = doc.data() as Map<String, dynamic>? ?? {};
      final ad  = d['ad']    as String? ?? '';
      final soy = d['soyad'] as String? ?? '';
      _benimAd = '$ad $soy'.trim();
    } catch (_) {}
  }

  Future<void> _loadApiKey() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.fetchAndActivate();
      _oneSignalKey = rc.getString('onesignal_rest_api_key');
    } catch (_) {}
  }

  Future<void> _sendChatNotification(String icerik) async {
    if (_hedefPushToken == null || _hedefPushToken!.isEmpty) return;
    if (_oneSignalKey.isEmpty) await _loadApiKey();
    if (_oneSignalKey.isEmpty) return;

    // Alıcı bu sohbette açıksa bildirim gönderme
    try {
      final doc = await _db.collection('users').doc(widget.hedefUserId).get();
      if ((doc.data()?['activeChat'] as String?) == _chatId) return;
    } catch (_) {}

    try {
      await NotificationService.instance.sendMesajBildirimi(
        hedefPushToken:      _hedefPushToken!,
        gonderenAd:          _benimAd.isNotEmpty ? _benimAd : 'Biri',
        gonderenUserId:      _currentUserId,
        mesaj:               icerik,
        oneSignalRestApiKey: _oneSignalKey,
      );
    } catch (_) {}
  }

  void _listenBlockStatus() {
    _myBlockSub = _db
        .collection('users')
        .doc(_currentUserId)
        .collection('blockedUsers')
        .doc(widget.hedefUserId)
        .snapshots()
        .listen((s) {
      if (mounted) setState(() => _isBlockedByMe = s.exists);
    });

    _targetBlockSub = _db
        .collection('users')
        .doc(widget.hedefUserId)
        .collection('blockedUsers')
        .doc(_currentUserId)
        .snapshots()
        .listen((s) {
      if (mounted) setState(() => _isBlockedByTarget = s.exists);
    });
  }

  // ── Yazıyor göstergesi ────────────────────────────────────────────────────

  void _sendTypingIndicator(bool isTyping) {
    if (_amITyping == isTyping) return; // Aynı durum ise Firestore'u yorma
    _amITyping = isTyping;

    _typingTimer?.cancel();
    final ref = _db
        .collection('typing')
        .doc(_chatId)
        .collection('users')
        .doc(_currentUserId);

    if (isTyping) {
      ref.set({'typing': true, 'ts': FieldValue.serverTimestamp()});
      _typingTimer = Timer(const Duration(seconds: 3), () {
        ref.delete().catchError((_) {});
        _amITyping = false;
      });
    } else {
      ref.delete().catchError((_) {});
    }
  }

  void _listenOnlineStatus() {
    _onlineSub = _db
        .collection('users')
        .doc(widget.hedefUserId)
        .snapshots()
        .listen((s) {
      final data = s.data() ?? {};
      _isOnline.value = data['isOnline'] as bool? ?? false;
    });
  }

  void _listenTyping() {
    _typingSub = _db
        .collection('typing')
        .doc(_chatId)
        .collection('users')
        .doc(widget.hedefUserId)
        .snapshots()
        .listen((s) {
      // ValueNotifier — setState değil
      _isTypingNotif.value = s.exists;
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  MESAJ GÖNDERME
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _sendMessage({String? imageUrl}) async {
    if (_isBlockedByMe || _isBlockedByTarget) return;

    final text    = _msgCtrl.text.trim();
    final isImage = imageUrl != null;

    // Hiç içerik yok → gönderme
    if (text.isEmpty && !isImage && !_hasPendingTeklif) return;

    _msgCtrl.clear();
    _hasText.value = false;
    _sendTypingIndicator(false);

    final ts = DateTime.now().millisecondsSinceEpoch;

    // Bekleyen teklif kartı varsa ve bu resim gönderimi değilse → ilan kartını gönder
    if (_hasPendingTeklif && !isImage) {
      final teklif = PostTeklif(
        postId  : widget.teklifPostId!,
        baslik  : widget.teklifPostBaslik ?? 'İlan',
        resimUrl: widget.teklifPostResim,
        fiyat   : widget.teklifPostFiyat,
        kategori: widget.kategori,
      );

      final teklifData = {
        'senderId'   : _currentUserId,
        'receiverId' : widget.hedefUserId,
        'message'    : text.isEmpty ? 'Teklif Verdi' : text,
        'imageUrl'   : null,
        'messageType': 'teklif',
        'postTeklif' : teklif.toMap(),
        'timestamp'  : ts,
        'seen'       : false,
        'messageId'  : _db.collection('chats').doc().id,
        'deletedFor' : <String>[],
      };

      await _db
          .collection('chats')
          .doc(_chatId)
          .collection('messages')
          .add(teklifData);
      _updateInbox('📦 Teklif: ${teklif.baslik}', ts);
      _sendChatNotification('📦 Teklif: ${teklif.baslik}').catchError((_) {});
      if (mounted) setState(() => _hasPendingTeklif = false);
      return;
    }

    // Normal metin / resim mesajı
    if (text.isEmpty && !isImage) return;

    final replySnap = _pendingReply;
    if (mounted) setState(() => _pendingReply = null);

    final msgData = {
      'senderId'   : _currentUserId,
      'receiverId' : widget.hedefUserId,
      'message'    : isImage ? '' : text,
      'imageUrl'   : imageUrl,
      'messageType': isImage ? 'image' : 'text',
      'postTeklif' : null,
      'timestamp'  : ts,
      'seen'       : false,
      'recalled'   : false,
      'messageId'  : _db.collection('chats').doc().id,
      'deletedFor' : <String>[],
      if (replySnap != null) 'replyTo': replySnap,
    };

    await _db
        .collection('chats')
        .doc(_chatId)
        .collection('messages')
        .add(msgData);
    _updateInbox(isImage ? '📷 Resim' : text, ts);
    _sendChatNotification(isImage ? '📷 Resim gönderdi' : text).catchError((_) {});
  }

  Future<void> _updateInbox(String lastMsg, int ts) async {
    final batch = _db.batch();
    batch.set(
      _db
          .collection('users')
          .doc(_currentUserId)
          .collection('inbox')
          .doc(widget.hedefUserId),
      {
        'otherUserId': widget.hedefUserId,
        'lastMessage': lastMsg,
        'timestamp'  : ts,
        'seen'       : true,
      },
      SetOptions(merge: true),
    );
    batch.set(
      _db
          .collection('users')
          .doc(widget.hedefUserId)
          .collection('inbox')
          .doc(_currentUserId),
      {
        'otherUserId': _currentUserId,
        'lastMessage': lastMsg,
        'timestamp'  : ts,
        'seen'       : false,
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  // ── Resim yükleme ─────────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file   = await picker.pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (file == null) return;

    setState(() => _isUploadingImage = true);
    try {
      final ref = FirebaseStorage.instance.ref(
          'chat_images/$_currentUserId/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(File(file.path));
      final url = await ref.getDownloadURL();
      await _sendMessage(imageUrl: url);
    } catch (_) {
      _snack('Resim yüklenemedi.');
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  // ── Yanıtlama ─────────────────────────────────────────────────────────────

  void _setReply(Map<String, dynamic> data, String senderName) {
    setState(() {
      _pendingReply = {
        'senderId'    : data['senderId'],
        'senderName'  : senderName,
        'message'     : data['message']  as String? ?? '',
        'messageType' : data['messageType'] as String? ?? 'text',
        'imageUrl'    : data['imageUrl'],
      };
      _hasText.value = true;
    });
    _focusNode.requestFocus();
  }

  void _cancelReply() {
    setState(() => _pendingReply = null);
    final hasText = _msgCtrl.text.trim().isNotEmpty;
    _hasText.value = hasText || _hasPendingTeklif;
  }

  // ── Herkesten sil (geri al) ───────────────────────────────────────────────

  Future<void> _recallMessage(DocumentReference ref) async {
    try {
      await ref.update({
        'recalled'   : true,
        'message'    : '',
        'imageUrl'   : null,
        'postTeklif' : null,
        'messageType': 'text',
      });
    } catch (_) {
      _snack('Mesaj geri alınamadı.');
    }
  }

  // ── Emoji reaksiyon ───────────────────────────────────────────────────────

  Future<void> _toggleReaction(DocumentReference ref, String emoji,
      Map<String, dynamic> reactions) async {
    final current = reactions[_currentUserId] as String?;
    try {
      if (current == emoji) {
        await ref.update(
            {'reactions.$_currentUserId': FieldValue.delete()});
      } else {
        await ref.update({'reactions.$_currentUserId': emoji});
      }
    } catch (_) {}
  }

  // ── Mesaj silme ───────────────────────────────────────────────────────────

  Future<void> _deleteMessageForMe(DocumentReference ref) async {
    try {
      await ref.update({
        'deletedFor': FieldValue.arrayUnion([_currentUserId]),
      });
    } catch (_) {
      _snack('Mesaj silinemedi.');
    }
  }

  // ── Engelleme ─────────────────────────────────────────────────────────────

  Future<void> _toggleBlock() async {
    if (_isBlockedByMe) {
      // Engeli kaldırmak için onay gerekmez
      await _db
          .collection('users')
          .doc(_currentUserId)
          .collection('blockedUsers')
          .doc(widget.hedefUserId)
          .delete();
      if (mounted) _snack('Engel kaldırıldı.');
    } else {
      // Engellemeden önce onay iste
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          shape  : RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title  : const Text('Kullanıcıyı Engelle',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: Text(
            '$_hedefAd adlı kullanıcıyı engellerseniz mesajlaşamazsınız.\nEngeli ayarlardan kaldırabilirsiniz.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Vazgeç',
                  style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF97316),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Engelle',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      await _db
          .collection('users')
          .doc(_currentUserId)
          .collection('blockedUsers')
          .doc(widget.hedefUserId)
          .set({'timestamp': FieldValue.serverTimestamp()});
      if (mounted) _snack('Kullanıcı engellendi.');
    }
  }

  // ── Sohbeti sil ───────────────────────────────────────────────────────────

  void _deleteChat() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape  : RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title  : const Text('Sohbeti Temizle'),
        content: Text(
            '$_hedefAd ile sohbeti sadece sizin için silmek istiyor musunuz?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('İptal')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sil', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final msgs  = await _db
          .collection('chats')
          .doc(_chatId)
          .collection('messages')
          .get();
      final batch = _db.batch();
      for (final doc in msgs.docs) {
        final List<dynamic> df = doc.data()['deletedFor'] ?? [];
        if (!df.contains(_currentUserId)) {
          batch.update(doc.reference, {
            'deletedFor': FieldValue.arrayUnion([_currentUserId]),
          });
        }
      }
      batch.delete(_db
          .collection('users')
          .doc(_currentUserId)
          .collection('inbox')
          .doc(widget.hedefUserId));
      await batch.commit();
      if (mounted) {
        _snack('Sohbet temizlendi.');
        Navigator.pop(context);
      }
    } catch (e) {
      _snack('Silme hatası: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content : Text(msg),
        behavior: SnackBarBehavior.floating,
        shape   : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin  : const EdgeInsets.all(16),
      ));
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  ZAMAN FORMATI
  // ─────────────────────────────────────────────────────────────────────────

  String _formatTime(int ts) {
    final dt  = DateTime.fromMillisecondsSinceEpoch(ts);
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return DateFormat('HH:mm').format(dt);
    }
    if (dt.year == now.year) return DateFormat('d MMM HH:mm', 'tr').format(dt);
    return DateFormat('d MMM yy', 'tr').format(dt);
  }

  String _formatDateHeader(int ts) {
    final dt   = DateTime.fromMillisecondsSinceEpoch(ts);
    final now  = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day)
        .difference(DateTime(dt.year, dt.month, dt.day))
        .inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    if (dt.year == now.year) return DateFormat('d MMMM', 'tr').format(dt);
    return DateFormat('d MMMM yyyy', 'tr').format(dt);
  }

  bool _isSameDay(int ts1, int ts2) {
    final a = DateTime.fromMillisecondsSinceEpoch(ts1);
    final b = DateTime.fromMillisecondsSinceEpoch(ts2);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.kcSurf2,
        appBar          : _buildAppBar(),
        body: Column(
          children: [
            // RepaintBoundary: mesaj listesi input bar'ın değişiminden izole edildi
            Expanded(
              child: RepaintBoundary(child: _buildMessageList()),
            ),
            // Yazıyor balonu — ValueListenableBuilder, setState yok
            ValueListenableBuilder<bool>(
              valueListenable: _isTypingNotif,
              builder: (_, isTyping, __) =>
                  isTyping ? _buildTypingBubble() : const SizedBox.shrink(),
            ),
            // Yanıt önizlemesi
            if (_pendingReply != null) _buildReplyPreviewBar(),
            // Bekleyen ilan önizlemesi
            if (_hasPendingTeklif) _buildTeklifPreviewBar(),
            _buildInputBar(),
          ],
        ),
        // Aşağı kaydır butonu — ValueListenableBuilder, setState yok
        floatingActionButton: ValueListenableBuilder<bool>(
          valueListenable: _showScrollDown,
          builder: (_, show, __) => show
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 90),
                  child: FloatingActionButton.small(
                    onPressed      : _scrollToBottom,
                    backgroundColor: const Color(0xFF15C0A4),
                    child: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: Colors.white),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      elevation          : 0,
      backgroundColor    : context.kcSurf,
      systemOverlayStyle : context.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      leading: IconButton(
        icon     : const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        color    : context.kcText,
        onPressed: () => Navigator.pop(context),
      ),
      title: GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => ProfileScreen(userId: widget.hedefUserId),
        )),
        child: Row(
          children: [
            _buildAvatar(radius: 19),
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
                          _hedefAd.isNotEmpty ? _hedefAd : 'Kullanıcı',
                          style: TextStyle(
                              fontSize  : 15,
                              fontWeight: FontWeight.w700,
                              color     : context.kcText),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.hedefUserId == _kAdminUid)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(Icons.verified_rounded,
                              color: Color(0xFF1D9BF0), size: 16),
                        ),
                    ],
                  ),
                  // Typing / online durumu — ValueListenableBuilder ile izole
                  ValueListenableBuilder<bool>(
                    valueListenable: _isTypingNotif,
                    builder: (_, isTyping, __) => AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: isTyping
                          ? const Text(
                              'yazıyor...',
                              key  : ValueKey('typing'),
                              style: TextStyle(
                                  fontSize  : 12,
                                  color     : Color(0xFF15C0A4),
                                  fontWeight: FontWeight.w500),
                            )
                          : ValueListenableBuilder<bool>(
                              valueListenable: _isOnline,
                              builder: (_, online, __) => Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width : 7,
                                    height: 7,
                                    margin: const EdgeInsets.only(right: 5),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: online
                                          ? const Color(0xFF22C55E)
                                          : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  Text(
                                    online ? 'çevrimiçi' : 'çevrimdışı',
                                    key  : ValueKey(online),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color   : online
                                            ? const Color(0xFF22C55E)
                                            : const Color(0xFF94A3B8)),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        PopupMenuButton<int>(
          icon      : Icon(Icons.more_vert_rounded, color: context.kcText),
          shape     : RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onSelected: (v) {
            if (v == 1) Navigator.push(context, MaterialPageRoute(
              builder: (_) => ProfileScreen(userId: widget.hedefUserId),
            ));
            if (v == 2) {/* TODO: Şikayet et */}
            if (v == 3) _deleteChat();
            if (v == 4) _toggleBlock();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 1, child: Text('👤  Profile Git')),
            const PopupMenuItem(value: 2, child: Text('🚫  Şikayet Et')),
            PopupMenuItem(
                value: 4,
                child: Text(_isBlockedByMe ? '✅  Engeli Kaldır' : '⛔  Engelle')),
            const PopupMenuItem(
                value: 3,
                child: Text('🗑️  Sohbeti Sil',
                    style: TextStyle(color: Colors.red))),
          ],
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, color: context.kcBord),
      ),
    );
  }

  // ── Avatar ────────────────────────────────────────────────────────────────

  Widget _buildAvatar({double radius = 22}) {
    if (_hedefProfilUrl != null) {
      return CircleAvatar(
        radius         : radius,
        backgroundImage: CachedNetworkImageProvider(_hedefProfilUrl!),
        backgroundColor: const Color(0xFFE0FDF4),
      );
    }
    return CircleAvatar(
      radius         : radius,
      backgroundColor: const Color(0xFFE0FDF4),
      child: Icon(Icons.person_rounded,
          color: const Color(0xFF15C0A4), size: radius),
    );
  }

  // ── Mesaj listesi ─────────────────────────────────────────────────────────

  Widget _buildMessageList() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('chats')
          .doc(_chatId)
          .collection('messages')
          .orderBy('timestamp', descending: false)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(
              child: Text('Mesajlar yüklenemedi.',
                  style: TextStyle(color: Color(0xFF94A3B8))));
        }

        // İlk yükleme sırasında liste boşsa spinner göster
        if (snap.connectionState == ConnectionState.waiting &&
            !_initialScrollDone) {
          return const Center(
              child: CircularProgressIndicator(
                  color: Color(0xFF15C0A4), strokeWidth: 2));
        }

        final all     = snap.data?.docs ?? [];
        final visible = all.where((doc) {
          final d  = doc.data() as Map<String, dynamic>;
          final df = d['deletedFor'] as List<dynamic>? ?? [];
          return !df.contains(_currentUserId);
        }).toList();

        // Scroll yönetimi
        _handleScrollAfterUpdate(visible.length);

        if (visible.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.chat_bubble_outline_rounded,
                    size: 56, color: Colors.grey[300]),
                const SizedBox(height: 16),
                Text(
                  'Henüz mesaj yok\nİlk mesajı sen gönder!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color   : Colors.grey[400],
                      fontSize: 15,
                      height  : 1.5),
                ),
              ],
            ),
          );
        }

        // reverse:true için listeyi tersine çevir (index 0 = en yeni)
        final reversed = visible.reversed.toList();

        return ListView.builder(
          controller : _scrollCtrl,
          reverse    : true, // liste altta başlar, hiç scroll gerekmez
          padding    : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          cacheExtent: 500,
          itemCount  : reversed.length,
          itemBuilder: (ctx, i) {
            final doc  = reversed[i];
            final data = doc.data() as Map<String, dynamic>;
            final isMe = data['senderId'] == _currentUserId;
            final ts   = data['timestamp'] as int? ?? 0;

            // reversed listede i+1 bir önceki (daha eski) mesajdır
            final showDateHeader = i == reversed.length - 1 ||
                !_isSameDay(
                    ts,
                    (reversed[i + 1].data()
                        as Map<String, dynamic>)['timestamp'] as int? ?? 0);

            if (!isMe && data['seen'] == false) {
              _queueSeen(doc.reference);
            }

            final senderName = isMe ? _benimAd : _hedefAd;

            return _SwipeReplyWrapper(
              key     : ValueKey('swipe_${doc.id}'),
              onReply : () => _setReply(data, senderName),
              child   : Column(
                children: [
                  if (showDateHeader) _buildDateHeader(_formatDateHeader(ts)),
                  _buildBubble(doc, data, isMe, ts, senderName),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── Tarih başlığı ─────────────────────────────────────────────────────────

  Widget _buildDateHeader(String label) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Expanded(child: Divider(color: context.kcBord)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color       : context.kcSurf2,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize  : 11,
                      fontWeight: FontWeight.w600,
                      color     : context.kcSub)),
            ),
          ),
          Expanded(child: Divider(color: context.kcBord)),
        ],
      ),
    );
  }

  // ── Mesaj balonu ──────────────────────────────────────────────────────────

  Widget _buildBubble(
    QueryDocumentSnapshot doc,
    Map<String, dynamic> data,
    bool isMe,
    int ts,
    String senderName,
  ) {
    final recalled    = data['recalled'] as bool? ?? false;
    final type        = data['messageType'] as String? ?? 'text';
    final isTeklif    = type == 'teklif';
    final isImage     = type == 'image';
    final isKayipAdmin= type == 'kayipEsyaAdmin';
    final seen        = data['seen'] as bool? ?? false;
    final replyTo     = data['replyTo'] as Map<String, dynamic>?;
    final reactions   = Map<String, dynamic>.from(
        data['reactions'] as Map? ?? {});

    return GestureDetector(
      onLongPress: () => _showMessageOptions(doc, data, isMe, senderName),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.only(
            bottom: reactions.isEmpty ? 4 : 30,
            left  : isMe ? 48 : 0,
            right : isMe ? 0 : 48,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // ── Geri alınan mesaj ──
                  if (recalled)
                    _buildRecalledBubble(isMe)
                  else ...[
                    // ── Yanıt önizlemesi ──
                    if (replyTo != null)
                      _buildReplyQuote(replyTo, isMe),
                    // ── Ana balon ──
                    if (isTeklif)
                      _buildTeklifCard(data, isMe)
                    else if (isKayipAdmin)
                      _buildKayipEsyaAdminCard(data)
                    else
                      _buildNormalBubble(data, isMe, isImage),
                  ],
                  // ── Zaman + okundu ──
                  Padding(
                    padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_formatTime(ts),
                            style: const TextStyle(
                                fontSize: 10, color: Color(0xFF94A3B8))),
                        if (isMe) ...[
                          const SizedBox(width: 3),
                          Icon(
                            seen ? Icons.done_all_rounded : Icons.done_rounded,
                            size : 13,
                            color: seen
                                ? const Color(0xFF15C0A4)
                                : const Color(0xFF94A3B8),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              // ── Reaksiyon rozetleri ──
              if (reactions.isNotEmpty)
                Positioned(
                  bottom: -26,
                  left  : isMe ? null : 4,
                  right : isMe ? 4 : null,
                  child : _buildReactionRow(reactions, doc.reference),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Geri alınan mesaj balonu ───────────────────────────────────────────────

  Widget _buildRecalledBubble(bool isMe) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color       : context.kcSurf2,
        borderRadius: BorderRadius.circular(16),
        border      : Border.all(color: context.kcBord),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 13, color: context.kcSub),
          const SizedBox(width: 5),
          Text(
            'Bu mesaj geri alındı.',
            style: TextStyle(
              fontSize : 13,
              fontStyle: FontStyle.italic,
              color    : context.kcSub,
            ),
          ),
        ],
      ),
    );
  }

  // ── Yanıt alıntı kutusu (balon içinde) ───────────────────────────────────

  Widget _buildReplyQuote(Map<String, dynamic> reply, bool isMe) {
    final name    = reply['senderName']  as String? ?? '';
    final msg     = reply['message']     as String? ?? '';
    final type    = reply['messageType'] as String? ?? 'text';
    final imgUrl  = reply['imageUrl']    as String?;
    final isMine  = (reply['senderId'] as String?) == _currentUserId;
    final label   = isMine ? 'Sen' : name;

    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color       : isMe
            ? Colors.white.withValues(alpha: 0.18)
            : const Color(0xFF15C0A4).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: const Color(0xFF15C0A4), width: 3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize  : 11,
                        fontWeight: FontWeight.w700,
                        color     : Color(0xFF15C0A4))),
                const SizedBox(height: 2),
                Text(
                  type == 'image' ? '📷 Fotoğraf' : (msg.isEmpty ? '...' : msg),
                  maxLines : 1,
                  overflow : TextOverflow.ellipsis,
                  style    : TextStyle(
                      fontSize: 11.5,
                      color   : isMe ? Colors.white70 : context.kcSub),
                ),
              ],
            ),
          ),
          if (imgUrl != null && imgUrl.isNotEmpty) ...[
            const SizedBox(width: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CachedNetworkImage(
                imageUrl     : imgUrl,
                width        : 36,
                height       : 36,
                memCacheWidth: 72,
                fit          : BoxFit.cover,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Reaksiyon rozet satırı ────────────────────────────────────────────────

  Widget _buildReactionRow(
      Map<String, dynamic> reactions, DocumentReference ref) {
    // emoji → kaç kişi
    final counts = <String, int>{};
    for (final e in reactions.values) {
      counts[e as String] = (counts[e] ?? 0) + 1;
    }
    final myReaction = reactions[_currentUserId] as String?;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: counts.entries.map((entry) {
        final active = myReaction == entry.key;
        return GestureDetector(
          onTap: () => _toggleReaction(ref, entry.key, reactions),
          child: Container(
            margin   : const EdgeInsets.only(right: 4),
            padding  : const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color       : active
                  ? const Color(0xFF15C0A4).withValues(alpha: 0.15)
                  : context.kcSurf,
              borderRadius: BorderRadius.circular(12),
              border      : Border.all(
                color: active
                    ? const Color(0xFF15C0A4)
                    : context.kcBord,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(entry.key, style: const TextStyle(fontSize: 13)),
                if (entry.value > 1) ...[
                  const SizedBox(width: 3),
                  Text('${entry.value}',
                      style: TextStyle(
                          fontSize  : 10,
                          fontWeight: FontWeight.w700,
                          color     : active
                              ? const Color(0xFF15C0A4)
                              : context.kcSub)),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Normal metin / resim balonu ───────────────────────────────────────────

  Widget _buildNormalBubble(
      Map<String, dynamic> data, bool isMe, bool isImage) {
    final imageUrl = data['imageUrl'] as String?;
    final message  = data['message']  as String? ?? '';

    return Container(
      padding: isImage
          ? const EdgeInsets.all(3)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color       : isMe ? const Color(0xFF15C0A4) : context.kcSurf,
        borderRadius: BorderRadius.only(
          topLeft    : const Radius.circular(18),
          topRight   : const Radius.circular(18),
          bottomLeft : Radius.circular(isMe ? 18 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 18),
        ),
        boxShadow: [
          BoxShadow(
              color    : Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset   : const Offset(0, 2)),
        ],
      ),
      child: isImage && imageUrl != null
          ? _buildImageMessage(imageUrl)
          : Text(message,
              style: TextStyle(
                  color   : isMe ? Colors.white : context.kcText,
                  fontSize: 14.5,
                  height  : 1.4)),
    );
  }

  // ── Resim mesajı ──────────────────────────────────────────────────────────

  Widget _buildImageMessage(String url) {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => ImageDetailScreen(imageUrls: [url], initialIndex: 0),
        ));
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: CachedNetworkImage(
          imageUrl   : url,
          width      : 220,
          height     : 280,
          fit        : BoxFit.cover,
          placeholder: (_, __) => Container(
            width : 220,
            height: 280,
            color : const Color(0xFFE2E8F0),
            child : const Center(
              child: CircularProgressIndicator(
                  color: Color(0xFF15C0A4), strokeWidth: 2),
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            width : 220,
            height: 280,
            color : const Color(0xFFE2E8F0),
            child : const Icon(Icons.broken_image_outlined,
                color: Color(0xFF94A3B8), size: 40),
          ),
        ),
      ),
    );
  }

  // ── Kayıp Eşya Admin kartı ────────────────────────────────────────────────

  Widget _buildKayipEsyaAdminCard(Map<String, dynamic> data) {
    final postId   = data['postId']   as String? ?? '';
    final aciklama = data['aciklama'] as String? ?? '';
    final resimUrl = data['resimUrl'] as String?;

    const borderRadius = BorderRadius.only(
      topLeft    : Radius.circular(18),
      topRight   : Radius.circular(18),
      bottomLeft : Radius.circular(4),
      bottomRight: Radius.circular(18),
    );

    return GestureDetector(
      onTap: () {
        if (postId.isNotEmpty) {
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => PostDetailScreen(postId: postId),
          ));
        }
      },
      child: Container(
        width: 270,
        decoration: BoxDecoration(
          color      : context.kcSurf,
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color    : Colors.black.withOpacity(0.09),
              blurRadius: 12,
              offset   : const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Gradient başlık ──
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width : 32, height: 32,
                      decoration: BoxDecoration(
                        color : Colors.white.withOpacity(0.22),
                        shape : BoxShape.circle,
                      ),
                      child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Erzurum Kampüs',
                            style: TextStyle(
                              color     : Colors.white,
                              fontSize  : 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Kayıp Eşya Destek Ekibi',
                            style: TextStyle(color: Colors.white70, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.verified_rounded, color: Colors.white, size: 15),
                  ],
                ),
              ),

              // ── İlan görseli ──
              if (resimUrl != null && resimUrl.isNotEmpty)
                CachedNetworkImage(
                  imageUrl   : resimUrl,
                  height     : 128,
                  width      : double.infinity,
                  fit        : BoxFit.cover,
                  placeholder: (_, __) => Container(
                    height: 128,
                    color : context.isDark ? const Color(0xFF1A1200) : const Color(0xFFFFF7ED),
                    child : const Center(
                      child: CircularProgressIndicator(
                          color: Color(0xFFF59E0B), strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    height: 72,
                    color : context.isDark ? const Color(0xFF1A1200) : const Color(0xFFFFF7ED),
                    child : const Center(
                      child: Icon(Icons.image_not_supported_outlined,
                          color: Color(0xFFF59E0B), size: 32),
                    ),
                  ),
                )
              else
                Container(
                  height: 64,
                  color : context.isDark ? const Color(0xFF1A1200) : const Color(0xFFFFF7ED),
                  child : const Center(
                    child: Icon(Icons.search_rounded,
                        color: Color(0xFFF59E0B), size: 38),
                  ),
                ),

              // ── İçerik ──
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Rozet
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? const Color(0xFF2D1800)
                            : const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '🎉 Kayıp Eşya Bildirimi',
                        style: TextStyle(
                          fontSize     : 10,
                          fontWeight   : FontWeight.w700,
                          color        : Color(0xFFF59E0B),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'İşte harika haber.',
                      style: TextStyle(
                        fontSize  : 14,
                        fontWeight: FontWeight.w800,
                        color     : context.kcText,
                        height    : 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Sana harika bir haberim var! Birisi senin adına bir kayıp eşya ilanı yayımladı. Erzurum Kampüs topluluğu olarak bu ilanın en kısa sürede doğru kişilere ulaşması için tam anlamıyla arkandayız. Eşyan çok yakında sana kavuşacak! 💪',
                      style: TextStyle(
                        fontSize: 12.5,
                        color   : context.kcSub,
                        height  : 1.55,
                      ),
                    ),
                    if (aciklama.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.isDark
                              ? const Color(0xFF2D1800)
                              : const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: context.isDark
                                ? const Color(0xFF6B3A00)
                                : const Color(0xFFFDE68A),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.format_quote_rounded,
                                size: 14, color: Color(0xFFF59E0B)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                aciklama,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize  : 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.isDark
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFF92400E),
                                  height    : 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.open_in_new_rounded,
                              size: 13, color: Colors.white),
                          SizedBox(width: 6),
                          Text(
                            'İlana Git',
                            style: TextStyle(
                              fontSize  : 12,
                              fontWeight: FontWeight.w700,
                              color     : Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Teklif kartı ──────────────────────────────────────────────────────────

  Widget _buildTeklifCard(Map<String, dynamic> data, bool isMe) {
    final teklifMap = data['postTeklif'] as Map<String, dynamic>?;
    if (teklifMap == null) return const SizedBox.shrink();

    final teklif = PostTeklif.fromMap(teklifMap);
    final mesaj  = data['message'] as String? ?? '';

    return GestureDetector(
      onTap: () {
        if (teklif.postId.isNotEmpty) {
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => PostDetailScreen(postId: teklif.postId, currentUserId: _currentUserId),
          ));
        }
      },
      child: Container(
        width: 270,
        decoration: BoxDecoration(
          color       : isMe ? const Color(0xFF0D9488) : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft    : const Radius.circular(18),
            topRight   : const Radius.circular(18),
            bottomLeft : Radius.circular(isMe ? 18 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 18),
          ),
          boxShadow: [
            BoxShadow(
                color    : Colors.black.withOpacity(0.08),
                blurRadius: 10,
                offset   : const Offset(0, 3)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.only(
            topLeft    : const Radius.circular(18),
            topRight   : const Radius.circular(18),
            bottomLeft : Radius.circular(isMe ? 18 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── İlan resmi ──
              if (teklif.resimUrl != null && teklif.resimUrl!.isNotEmpty)
                CachedNetworkImage(
                  imageUrl   : teklif.resimUrl!,
                  height     : 140,
                  width      : double.infinity,
                  fit        : BoxFit.cover,
                  placeholder: (_, __) => Container(
                    height: 140,
                    color : isMe
                        ? const Color(0xFF0F766E)
                        : const Color(0xFFF1F5F9),
                    child : const Center(
                        child: CircularProgressIndicator(
                            color: Color(0xFF15C0A4), strokeWidth: 2)),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    height: 100,
                    color : isMe
                        ? const Color(0xFF0F766E)
                        : const Color(0xFFF1F5F9),
                    child : Icon(Icons.image_not_supported_outlined,
                        color: isMe ? Colors.white54 : const Color(0xFF94A3B8),
                        size : 36),
                  ),
                )
              else
                Container(
                  height: 80,
                  color : isMe
                      ? const Color(0xFF0F766E)
                      : const Color(0xFFF1F5F9),
                  child : Icon(Icons.storefront_outlined,
                      color: isMe ? Colors.white70 : const Color(0xFF15C0A4),
                      size : 36),
                ),

              // ── İlan bilgisi ──
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isMe
                            ? Colors.white.withOpacity(0.15)
                            : const Color(0xFFE0FDF4),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('📦 Teklif',
                          style: TextStyle(
                              fontSize     : 10,
                              fontWeight   : FontWeight.w700,
                              color        : isMe
                                  ? Colors.white
                                  : const Color(0xFF15C0A4),
                              letterSpacing: 0.3)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      teklif.baslik,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize  : 13,
                          fontWeight: FontWeight.w700,
                          color     : isMe ? Colors.white : const Color(0xFF1E1B4B),
                          height    : 1.3),
                    ),
                    if (teklif.fiyat != null && teklif.fiyat!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        teklif.fiyat!.startsWith('₺')
                            ? teklif.fiyat!
                            : '${teklif.fiyat} ₺',
                        style: TextStyle(
                            fontSize  : 15,
                            fontWeight: FontWeight.w800,
                            color     : isMe
                                ? Colors.white
                                : const Color(0xFF15C0A4)),
                      ),
                    ],
                    if (mesaj.isNotEmpty && mesaj != 'Teklif Verdi') ...[
                      Divider(
                          height: 16,
                          color : isMe
                              ? Colors.white30
                              : const Color(0xFFE2E8F0)),
                      Text(mesaj,
                          style: TextStyle(
                              fontSize: 13,
                              color   : isMe
                                  ? Colors.white.withOpacity(0.9)
                                  : const Color(0xFF475569),
                              height  : 1.4)),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.open_in_new_rounded,
                            size : 12,
                            color: isMe
                                ? Colors.white70
                                : const Color(0xFF15C0A4)),
                        const SizedBox(width: 4),
                        Text('İlana Git',
                            style: TextStyle(
                                fontSize  : 11,
                                fontWeight: FontWeight.w600,
                                color     : isMe
                                    ? Colors.white70
                                    : const Color(0xFF15C0A4))),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Yazıyor balonu ────────────────────────────────────────────────────────

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, bottom: 6, top: 2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color       : context.kcSurf,
            borderRadius: const BorderRadius.only(
              topLeft    : Radius.circular(18),
              topRight   : Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft : Radius.circular(4),
            ),
            boxShadow: [
              BoxShadow(
                  color    : Colors.black.withOpacity(0.05),
                  blurRadius: 6,
                  offset   : const Offset(0, 2)),
            ],
          ),
          child: const _TypingDots(),
        ),
      ),
    );
  }

  // ── Bekleyen ilan önizleme barı ───────────────────────────────────────────

  Widget _buildTeklifPreviewBar() {
    final baslik   = widget.teklifPostBaslik ?? 'İlan';
    final resimUrl = widget.teklifPostResim;
    final fiyat    = widget.teklifPostFiyat;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color       : context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border      : Border.all(color: const Color(0xFF15C0A4), width: 1.5),
        boxShadow: [
          BoxShadow(
            color    : const Color(0xFF15C0A4).withOpacity(0.08),
            blurRadius: 8,
            offset   : const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Küçük resim
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: resimUrl != null && resimUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl : resimUrl,
                    width    : 46,
                    height   : 46,
                    fit      : BoxFit.cover,
                    errorWidget: (_, __, ___) => _placeholderBox(),
                  )
                : _placeholderBox(),
          ),
          const SizedBox(width: 10),
          // Bilgi
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '📦 İlan gönderiliyor',
                  style: TextStyle(
                    fontSize  : 10,
                    fontWeight: FontWeight.w600,
                    color     : Color(0xFF15C0A4),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize  : 13,
                    fontWeight: FontWeight.w600,
                    color     : context.kcText,
                  ),
                ),
                if (fiyat != null && fiyat.trim().isNotEmpty && fiyat != '-')
                  Text(
                    fiyat.startsWith('₺') ? fiyat : '${fiyat.trim()} ₺',
                    style: const TextStyle(
                      fontSize  : 11,
                      fontWeight: FontWeight.w700,
                      color     : Color(0xFF15C0A4),
                    ),
                  ),
              ],
            ),
          ),
          // İptal butonu
          GestureDetector(
            onTap: () => setState(() {
              _hasPendingTeklif = false;
              _hasText.value    = _msgCtrl.text.trim().isNotEmpty;
            }),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: context.kcSurf2,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.close_rounded,
                size : 15,
                color: context.kcSub,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholderBox() => Container(
        width : 46,
        height: 46,
        decoration: BoxDecoration(
          color       : const Color(0xFFE0FDF4),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.storefront_outlined,
          color: Color(0xFF15C0A4),
          size : 22,
        ),
      );

  // ── Input bar ─────────────────────────────────────────────────────────────

  Widget _buildInputBar() {
    final isBlocked = _isBlockedByMe || _isBlockedByTarget;
    return Container(
      decoration: BoxDecoration(
        color    : context.kcSurf,
        boxShadow: [
          BoxShadow(
              color    : Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset   : const Offset(0, -3)),
        ],
      ),
      child: SafeArea(
        top  : false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child  : isBlocked ? _buildBlockedBar() : _buildActiveBar(),
        ),
      ),
    );
  }

  Widget _buildBlockedBar() {
    return Container(
      width     : double.infinity,
      padding   : const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color       : context.kcSurf2,
        borderRadius: BorderRadius.circular(20),
        border      : Border.all(color: context.kcBord),
      ),
      child: Text(
        _isBlockedByMe
            ? '⛔  Bu kullanıcıyı engellediniz.'
            : '🚫  Bu kullanıcı sizi engelledi.',
        textAlign: TextAlign.center,
        style: const TextStyle(
            color     : Color(0xFF64748B),
            fontWeight: FontWeight.w600,
            fontSize  : 13),
      ),
    );
  }

  Widget _buildActiveBar() {
    return Row(
      children: [
        // ── Resim butonu ──
        GestureDetector(
          onTap: _isUploadingImage ? null : _pickImage,
          child: AnimatedContainer(
            duration  : const Duration(milliseconds: 150),
            width     : 42,
            height    : 42,
            decoration: BoxDecoration(
              color       : context.kcSurf2,
              borderRadius: BorderRadius.circular(14),
            ),
            child: _isUploadingImage
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child  : CircularProgressIndicator(
                        strokeWidth: 2, color: Color(0xFF15C0A4)),
                  )
                : const Icon(Icons.photo_library_rounded,
                    color: Color(0xFF64748B), size: 22),
          ),
        ),
        const SizedBox(width: 8),

        // ── Text field ──
        Expanded(
          child: Container(
            constraints: const BoxConstraints(maxHeight: 120),
            decoration: BoxDecoration(
              color       : context.kcSurf2,
              borderRadius: BorderRadius.circular(24),
            ),
            child: TextField(
              controller     : _msgCtrl,
              focusNode      : _focusNode,
              maxLines       : null,
              textInputAction: TextInputAction.newline,
              style: TextStyle(fontSize: 14.5, color: context.kcText),
              decoration: InputDecoration(
                hintText      : 'Mesajınızı yazın...',
                hintStyle     : TextStyle(color: context.kcMuted, fontSize: 14.5),
                border        : InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 10),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // ── Gönder butonu — ValueListenableBuilder ile izole ──
        // Bu sayede her harf yazıldığında SADECE bu buton rebuild olur.
        // Mesaj listesi, AppBar veya diğer hiçbir widget etkilenmez.
        ValueListenableBuilder<bool>(
          valueListenable: _hasText,
          builder: (_, hasText, __) => GestureDetector(
            onTap: hasText ? _sendMessage : null,
            child: AnimatedContainer(
              duration  : const Duration(milliseconds: 150),
              width     : 44,
              height    : 44,
              decoration: BoxDecoration(
                gradient: hasText
                    ? const LinearGradient(
                        colors: [Color(0xFF15C0A4), Color(0xFF0EA5E9)],
                        begin : Alignment.topLeft,
                        end   : Alignment.bottomRight,
                      )
                    : null,
                color       : hasText ? null : context.kcSurf2,
                borderRadius: BorderRadius.circular(14),
                boxShadow: hasText
                    ? [
                        BoxShadow(
                            color    : const Color(0xFF15C0A4).withOpacity(0.4),
                            blurRadius: 10,
                            offset   : const Offset(0, 4))
                      ]
                    : null,
              ),
              child: Icon(
                Icons.send_rounded,
                color: hasText ? Colors.white : const Color(0xFF94A3B8),
                size : 20,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Yanıt önizleme çubuğu (input üstü) ───────────────────────────────────

  Widget _buildReplyPreviewBar() {
    final reply = _pendingReply!;
    final name  = (reply['senderId'] as String?) == _currentUserId
        ? 'Sen'
        : (reply['senderName'] as String? ?? '');
    final msg   = (reply['messageType'] as String?) == 'image'
        ? '📷 Fotoğraf'
        : (reply['message'] as String? ?? '');

    return Container(
      margin     : const EdgeInsets.fromLTRB(8, 0, 8, 4),
      padding    : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration : BoxDecoration(
        color       : context.kcSurf2,
        borderRadius: BorderRadius.circular(12),
        border      : Border(
          left: BorderSide(color: const Color(0xFF15C0A4), width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize      : MainAxisSize.min,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize  : 11,
                        fontWeight: FontWeight.w700,
                        color     : Color(0xFF15C0A4))),
                const SizedBox(height: 2),
                Text(msg,
                    maxLines : 1,
                    overflow : TextOverflow.ellipsis,
                    style    : TextStyle(fontSize: 12, color: context.kcSub)),
              ],
            ),
          ),
          GestureDetector(
            onTap: _cancelReply,
            child: Icon(Icons.close_rounded, size: 18, color: context.kcSub),
          ),
        ],
      ),
    );
  }

  // ── Mesaj seçenekleri (uzun basış) ────────────────────────────────────────

  void _showMessageOptions(
    QueryDocumentSnapshot doc,
    Map<String, dynamic> data,
    bool isMe,
    String senderName,
  ) {
    final recalled = data['recalled'] as bool? ?? false;
    final message  = data['message'] as String? ?? '';
    final reactions= Map<String, dynamic>.from(data['reactions'] as Map? ?? {});

    HapticFeedback.mediumImpact();

    const emojis = ['❤️', '😂', '🔥', '👍', '😮', '😢'];

    showModalBottomSheet(
      context         : context,
      backgroundColor : Colors.transparent,
      isScrollControlled: true,
      builder         : (ctx) => Container(
        margin    : const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color       : ctx.kcSurf,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Handle ──
            Container(
              margin    : const EdgeInsets.only(top: 12, bottom: 8),
              width     : 40,
              height    : 4,
              decoration: BoxDecoration(
                color       : ctx.kcBord,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // ── Emoji tepki şeridi ──
            if (!recalled)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: emojis.map((e) {
                    final active = reactions[_currentUserId] == e;
                    return GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        _toggleReaction(doc.reference, e, reactions);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding   : const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color       : active
                              ? const Color(0xFF15C0A4).withValues(alpha: 0.15)
                              : ctx.kcSurf2,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: active
                                ? const Color(0xFF15C0A4)
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(e,
                            style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  }).toList(),
                ),
              ),

            if (!recalled) const Divider(height: 1),

            // ── Yanıtla ──
            if (!recalled)
              _optionTile(
                ctx,
                icon : Icons.reply_rounded,
                label: 'Yanıtla',
                onTap: () {
                  Navigator.pop(context);
                  _setReply(data, senderName);
                },
              ),

            // ── Kopyala ──
            if (!recalled && message.isNotEmpty)
              _optionTile(
                ctx,
                icon : Icons.copy_rounded,
                label: 'Kopyala',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message));
                  Navigator.pop(context);
                  _snack('Kopyalandı.');
                },
              ),

            // ── Geri al (sadece kendi mesajı) ──
            if (isMe && !recalled)
              _optionTile(
                ctx,
                icon : Icons.undo_rounded,
                label: 'Geri Al',
                color: Colors.orange,
                onTap: () {
                  Navigator.pop(context);
                  _recallMessage(doc.reference);
                },
              ),

            // ── Benim için sil ──
            _optionTile(
              ctx,
              icon : Icons.delete_outline_rounded,
              label: 'Benim İçin Sil',
              color: Colors.red,
              onTap: () {
                Navigator.pop(context);
                _deleteMessageForMe(doc.reference);
              },
            ),

            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _optionTile(
    BuildContext ctx, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final c = color ?? ctx.kcText;
    return InkWell(
      onTap        : onTap,
      borderRadius : BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: c, size: 20),
            const SizedBox(width: 16),
            Text(label, style: TextStyle(fontSize: 15, color: c)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  KAYDIRARAK YANITLAMA WRAPPER
// ─────────────────────────────────────────────────────────────────────────────

class _SwipeReplyWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;

  const _SwipeReplyWrapper({
    super.key,
    required this.child,
    required this.onReply,
  });

  @override
  State<_SwipeReplyWrapper> createState() => _SwipeReplyWrapperState();
}

class _SwipeReplyWrapperState extends State<_SwipeReplyWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync   : this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onHorizontalUpdate(DragUpdateDetails d) {
    if (d.delta.dx < 0) return; // sadece sağa kaydırma
    final offset = (_ctrl.value * 80) + d.delta.dx;
    _ctrl.value = (offset / 80).clamp(0.0, 1.0);

    if (!_triggered && _ctrl.value >= 0.55) {
      _triggered = true;
      HapticFeedback.mediumImpact();
    }
  }

  void _onHorizontalEnd(DragEndDetails d) {
    if (_triggered) {
      widget.onReply();
    }
    _triggered = false;
    _ctrl.animateTo(0,
        duration: const Duration(milliseconds: 280),
        curve   : Curves.elasticOut);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: _onHorizontalUpdate,
      onHorizontalDragEnd   : _onHorizontalEnd,
      behavior              : HitTestBehavior.translucent,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder  : (_, child) => Transform.translate(
          offset: Offset(_ctrl.value * 44, 0),
          child : Stack(
            children: [
              if (_ctrl.value > 0.05)
                Positioned(
                  left: 0,
                  top : 0,
                  bottom: 0,
                  child: Opacity(
                    opacity: (_ctrl.value * 2).clamp(0.0, 1.0),
                    child: Center(
                      child: Container(
                        padding   : const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Color(0xFF15C0A4),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.reply_rounded,
                            color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ),
              child!,
            ],
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  YAZMA ANİMASYONU (üç nokta)
// ─────────────────────────────────────────────────────────────────────────────

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final List<Animation<double>> _anims;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync   : this,
        duration: const Duration(milliseconds: 1200))
      ..repeat();
    _anims = List.generate(3, (i) {
      final start = i * 0.2;
      return Tween<double>(begin: 0, end: -6).animate(CurvedAnimation(
        parent: _ctrl,
        curve : Interval(start, start + 0.4, curve: Curves.easeInOut),
      ));
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder  : (_, __) => Row(
        mainAxisSize: MainAxisSize.min,
        children    : List.generate(
          3,
          (i) => Padding(
            padding: EdgeInsets.only(right: i < 2 ? 4 : 0),
            child  : Transform.translate(
              offset: Offset(0, _anims[i].value),
              child : Container(
                width     : 8,
                height    : 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF94A3B8),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}