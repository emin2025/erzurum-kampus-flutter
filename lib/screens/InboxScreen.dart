
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';

import 'ChatScreen.dart';
import '../core/dostca_hata.dart';
import '../core/turkce.dart';
import '../core/yonetici.dart';
import '../services/sohbet_temizleyici.dart';
import '../theme/app_colors.dart';
import '../widgets/kampus_bildirim.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late final String _currentUserId;

  @override
  void initState() {
    super.initState();
    _currentUserId = _auth.currentUser?.uid ?? '';
  }

  @override
  Widget build(BuildContext context) {
    if (_currentUserId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mesajlarım')),
        body: const Center(child: Text("Lütfen giriş yapın.")),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mesajlarım', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _db
            .collection('users')
            .doc(_currentUserId)
            .collection('inbox')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: KampusIpucu(
                  ton   : KampusTon.hata,
                  ikon  : Icons.cloud_off_rounded,
                  baslik: 'Mesajların yüklenemedi',
                  mesaj : DostcaHata.metin(snapshot.error!),
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppColors.accent));
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mail_outline_rounded, size: 80, color: context.kcMuted),
                  const SizedBox(height: 16),
                  Text("Henüz hiç mesajın yok.",
                      style: TextStyle(color: context.kcSub, fontSize: 16)),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: docs.length,
            separatorBuilder: (ctx, _) => Divider(height: 1, indent: 80, color: ctx.kcBord),
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              // Anahtar şart: sıralama değişince (yeni mesaj gelen sohbet öne
              // çıkınca) satırlar başka kişinin adını göstermesin.
              return _InboxTile(
                key: ValueKey(docs[index].id),
                data: data,
                currentUserId: _currentUserId,
                onDeleteChat: (targetId) => _clearChatHistory(targetId),
              );
            },
          );
        },
      ),
    );
  }

  // ── Sohbeti temizle (yalnızca benim için) ──────────────────────────────────
  Future<void> _clearChatHistory(String otherUserId) async {
    try {
      final cevrimici = await SohbetTemizleyici.temizle(
          benim: _currentUserId, diger: otherUserId, db: _db);
      KampusToast.basari(
        'Sohbet temizlendi',
        mesaj: cevrimici
            ? 'Mesajlar yalnızca senin için silindi.'
            : 'Bağlantı gelince tamamlanacak.',
        ikon: Icons.cleaning_services_rounded,
      );
    } catch (e) {
      debugPrint('Sohbet temizlenemedi: $e');
      KampusToast.hata('Sohbet temizlenemedi', mesaj: DostcaHata.metin(e));
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Her Bir Sohbet Satırı (Tile)
// ══════════════════════════════════════════════════════════════════════════════
class _InboxTile extends StatefulWidget {
  final Map<String, dynamic> data;
  final String currentUserId;
  final Function(String) onDeleteChat;

  const _InboxTile({
    super.key,
    required this.data,
    required this.currentUserId,
    required this.onDeleteChat,
  });

  @override
  State<_InboxTile> createState() => _InboxTileState();
}

class _InboxTileState extends State<_InboxTile> {
  /// Oturum boyunca kişi bilgisi: listeye her dönüşte "Bilinmeyen Kullanıcı"
  /// yanıp sönmesin, her satır için tekrar tekrar okuma yapılmasın.
  static final Map<String, _Kisi> _onbellek = {};
  static const _tazelikSuresi = Duration(minutes: 10);

  _Kisi? _kisi;

  String get _name => _kisi?.ad ?? 'Kullanıcı';
  String? get _profileUrl => _kisi?.foto;

  @override
  void initState() {
    super.initState();
    final otherId = widget.data['otherUserId'] as String?;
    _kisi = otherId == null ? null : _onbellek[otherId];
    _loadOtherUserInfo();
  }

  static String? _dolu(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  Future<void> _loadOtherUserInfo() async {
    final otherId = widget.data['otherUserId'] as String?;
    if (otherId == null) return;
    final eski = _onbellek[otherId];
    if (eski != null && DateTime.now().difference(eski.zaman) < _tazelikSuresi) {
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(otherId).get();
      if (!doc.exists) {
        // Sunucu da "yok" diyorsa hesap kapatılmıştır.
        if (!doc.metadata.isFromCache) {
          _guncelle(otherId, _Kisi.silinmis());
        }
        return;
      }
      final d   = doc.data() ?? const <String, dynamic>{};
      final ham = '${_dolu(d['ad']) ?? ''} ${_dolu(d['soyad']) ?? ''}'.trim();
      final ad  = Turkce.isimFormatla(ham.isNotEmpty ? ham : (_dolu(d['tamAd']) ?? ''));
      var foto  = _dolu(d['profilResmiUrl']) ?? _dolu(d['photoUrl']) ?? eski?.foto;
      _guncelle(otherId, _Kisi(ad.isNotEmpty ? ad : 'Kullanıcı', foto));

      // Fotoğraf adresi belgeye yazılmamış eski hesaplar: tek seferlik arama.
      if (foto == null && !(eski?.depodaArandi ?? false)) {
        try {
          foto = await FirebaseStorage.instance
              .ref('profil_images/${otherId}_.jpg')
              .getDownloadURL();
        } catch (_) {
          // Fotoğrafı yok; varsayılan avatar kalır.
        }
        _guncelle(otherId, _Kisi(_name, foto, depodaArandi: true));
      }
    } catch (e) {
      debugPrint('Sohbet kişisi okunamadı: $e');
    }
  }

  void _guncelle(String otherId, _Kisi kisi) {
    _onbellek[otherId] = kisi;
    if (mounted) setState(() => _kisi = kisi);
  }

  // Java'daki SimpleDateFormat karşılığı
  String _formatTime(dynamic ts) {
    if (ts == null) return "";
    
    DateTime dt;
    if (ts is Timestamp) {
      dt = ts.toDate();
    } else if (ts is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(ts);
    } else {
      return "";
    }

    final now = DateTime.now();
    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return DateFormat('HH:mm').format(dt);
    }
    // Dün mü? (Ay ve yıl dönümlerinde de doğru çalışsın diye gün farkıyla.)
    final gunFarki = DateTime(now.year, now.month, now.day)
        .difference(DateTime(dt.year, dt.month, dt.day))
        .inDays;
    if (gunFarki == 1) return 'Dün';
    return DateFormat('dd MMM', 'tr_TR').format(dt); // Örn: 12 Nis
  }

  @override
  Widget build(BuildContext context) {
    final otherId = widget.data['otherUserId'];
    final lastMsg = widget.data['lastMessage'] ?? "Mesaj yok";
    final seen = widget.data['seen'] ?? true;
    final timeStr = _formatTime(widget.data['timestamp']);

    if (otherId == null) return const SizedBox.shrink(); // Çökme Önlemi

    return InkWell(
      // Tıklayınca Sohbete Git
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => ChatScreen(hedefUserId: otherId)),
        );
      },
      // ── UZUN BASINCA SİLME İŞLEMİ ──
      onLongPress: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Sohbeti Temizle'),
            content: const Text(
                'Bu kullanıcıyla olan tüm sohbet geçmişini SADECE sizin için silmek istiyor musunuz? Bu işlem geri alınamaz.'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('İptal', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onDeleteChat(otherId); // Üst widget'a silme emrini gönder
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Evet, Temizle', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // Profil Resmi
            CircleAvatar(
              radius: 28,
              backgroundColor:
                  (_kisi?.silinmis ?? false) ? context.kcSurf2 : AppColors.accentSoft,
              backgroundImage:
                  _profileUrl != null ? CachedNetworkImageProvider(_profileUrl!) : null,
              child: _profileUrl != null
                  ? null
                  : (_kisi?.silinmis ?? false)
                      ? Icon(Icons.person_off_outlined, color: context.kcSub, size: 28)
                      : const Icon(Icons.person_rounded, color: AppColors.accent, size: 30),
            ),
            const SizedBox(width: 16),
            // Mesaj ve İsim Detayları
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize  : 16,
                                  color     : context.kcText,
                                  fontWeight: seen ? FontWeight.w600 : FontWeight.w800,
                                ),
                              ),
                            ),
                            if (Yonetici.mi(otherId))
                              const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(Icons.verified_rounded,
                                    color: Color(0xFF1D9BF0), size: 16),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize  : 12,
                          color     : seen ? context.kcMuted : context.kcText,
                          fontWeight: seen ? FontWeight.normal : FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lastMsg,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: seen ? context.kcSub : context.kcText,
                            fontWeight: seen ? FontWeight.normal : FontWeight.bold,
                          ),
                        ),
                      ),
                      // Mavi Nokta (Okunmamış Mesaj Belirteci)
                      if (!seen) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Color(0xFF15C0A4), // Mavi/Yeşil okundu noktası
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sohbet listesinde gösterilen kişi bilgisi.
class _Kisi {
  _Kisi(this.ad, this.foto, {this.depodaArandi = false})
      : silinmis = false,
        zaman = DateTime.now();

  _Kisi.silinmis()
      : ad = 'Silinmiş hesap',
        foto = null,
        silinmis = true,
        depodaArandi = true,
        zaman = DateTime.now();

  final String ad;
  final String? foto;
  final bool silinmis;
  final bool depodaArandi;
  final DateTime zaman;
}
