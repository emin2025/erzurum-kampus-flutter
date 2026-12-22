import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/engelleme_akisi.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:erzurum_kampus/widgets/sikayet_penceresi.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Paylaşılan bağlantı: uygulama yüklüyse ilanı açar, değilse mağazaya götürür.
const _paylasimAdresi = 'https://etucampusapp.web.app/post';

/// Seçenekler menüsünün, onu açan ekrana bildirdiği sonuç.
enum PostSecenekSonucu {
  /// İlan düzenlenip kaydedildi: ilanı gösteren ekran yeniden yüklemeli.
  duzenlendi,

  /// İlan silindi: ilanı gösteren ekran kapanmalı.
  silindi,

  /// İlan sahibi engellendi: onun ilanında kalmanın anlamı yok.
  engellendi,

  /// İlan "tamamlandı" yapıldı ya da yeniden yayına alındı.
  durumDegisti,
}

/// Menünün kendi içinde döndürdüğü seçim. Düzenleme ekranı [show]dan açılır
/// ki kaydedilip kaydedilmediği çağırana iletilebilsin.
enum _Secim { duzenle, silindi, engellendi, durumDegisti }

enum _Islem { durum, sil, sikayet, engelle }

class PostOptionsBottomSheet extends StatefulWidget {
  const PostOptionsBottomSheet({
    super.key,
    required this.postId,
    required this.isOwner,
    required this.ownerId,
    required this.kategori,
    this.postTitle,
    this.paylasimTuru,
    this.kayipTuru,
    this.durum,
  });

  final String postId;
  final bool isOwner;
  final String ownerId;
  final String? kategori;
  final String? postTitle;
  final String? paylasimTuru;
  final String? kayipTuru;

  /// İlanın durumu (bkz. IlanDurumu); sahibine "Satıldı" / "Yeniden Yayına
  /// Al" seçeneğini doğru göstermek için.
  final String? durum;

  /// Menüyü açar. Düzenleme seçilirse düzenleme ekranını da açar; ilan
  /// kaydedilirse [PostSecenekSonucu.duzenlendi] döner.
  static Future<PostSecenekSonucu?> show({
    required BuildContext context,
    required String postId,
    required bool isOwner,
    required String ownerId,
    required String? kategori,
    String? postTitle,
    String? paylasimTuru,
    String? kayipTuru,
    String? durum,
  }) async {
    final secim = await showModalBottomSheet<_Secim>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PostOptionsBottomSheet(
        postId: postId,
        isOwner: isOwner,
        ownerId: ownerId,
        kategori: kategori,
        postTitle: postTitle,
        paylasimTuru: paylasimTuru,
        kayipTuru: kayipTuru,
        durum: durum,
      ),
    );
    // Sayfalanan listeler canlı dinlenmez: değişikliği olay olarak duyur.
    switch (secim) {
      case _Secim.duzenle:
        if (!context.mounted) return null;
        return await duzenle(context, postId) ? PostSecenekSonucu.duzenlendi : null;
      case _Secim.silindi:
        IlanOlaylari.yayinla(IlanSilindi(postId));
        return PostSecenekSonucu.silindi;
      case _Secim.engellendi:
        return PostSecenekSonucu.engellendi;
      case _Secim.durumDegisti:
        return PostSecenekSonucu.durumDegisti; // olayı servis yayınladı
      case null:
        return null;
    }
  }

  /// Düzenleme ekranını açar; ilan kaydedildiyse listelere duyurup `true` döner.
  static Future<bool> duzenle(BuildContext context, String postId) async {
    final kaydedildi = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => NewPostScreen(editPostId: postId)),
    );
    if (kaydedildi != true) return false;
    IlanOlaylari.yayinla(IlanDegisti(postId));
    return true;
  }

  @override
  State<PostOptionsBottomSheet> createState() => _PostOptionsBottomSheetState();
}

class _PostOptionsBottomSheetState extends State<PostOptionsBottomSheet> {
  late final _db = FirebaseFirestore.instance;

  _Islem? _suren;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  String get _baglanti => '$_paylasimAdresi?postId=${widget.postId}';
  bool get _tamamlandi => IlanDurumu.tamamlandiMi(widget.durum);

  /// Kampüs ekibinin ilanı: engellenemez ve şikâyet edilemez.
  bool get _ekipIlani => Yonetici.mi(widget.ownerId);

  void _girisGerekli() => KampusToast.bilgi(
        'Önce giriş yapman gerekiyor',
        mesaj: 'Giriş yaptıktan sonra ilanları bildirebilir, kullanıcıları engelleyebilirsin.',
      );

  /// İşlem sürerken satırda gösterge döner ve menü kapatılamaz.
  Future<void> _yurut(_Islem islem, Future<void> Function() is_) async {
    if (_suren != null || !mounted) return;
    setState(() => _suren = islem);
    try {
      await is_();
    } finally {
      if (mounted) setState(() => _suren = null);
    }
  }

  void _kapat([_Secim? secim]) {
    if (mounted) Navigator.pop(context, secim);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  PAYLAŞ
  // ══════════════════════════════════════════════════════════════════════════

  /// Paylaşım metni ilanın türüne göre konuşur: kayıp eşyada yardım ister,
  /// bağışta ihtiyacı olana ulaşmayı, ikinci elde göz atmayı önerir.
  String get _paylasimMetni {
    final baslik = (widget.postTitle ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    final ozet = baslik.characters.length > 90
        ? '${baslik.characters.take(89).toString().trimRight()}…'
        : baslik;
    final cagri = switch ((widget.paylasimTuru, widget.kayipTuru)) {
      (PostType.kayipEsya, KayipTuru.buldum) =>
        'Bu eşya bulundu, sahibini arıyor. Sahibini tanıyor olabilirsin, paylaşır mısın?',
      (PostType.kayipEsya, KayipTuru.kaybettim) =>
        'Bu eşya kayıp. Gördüysen ya da bulduysan Erzurum Kampüs\'te ilan sahibine yazabilirsin.',
      (PostType.kayipEsya, _) =>
        'Bu kayıp eşyanın sahibine ulaşmasına yardım eder misin?',
      (PostType.bagis, _) =>
        'Bu eşya ücretsiz veriliyor. İhtiyacı olan birine ulaşsın!',
      _ => 'Erzurum Kampüs uygulamasında bu ilana göz at!',
    };
    return '${ozet.isEmpty ? '' : '$ozet\n\n'}$cagri\n\n$_baglanti';
  }

  Future<void> _paylas() async {
    // iPad'de paylaşım penceresi ekrandaki bir kaynağa bağlanmak zorunda:
    // menü kapanmadan konumunu al.
    final kutu = context.findRenderObject() as RenderBox?;
    final kaynak = (kutu != null && kutu.hasSize)
        ? kutu.localToGlobal(Offset.zero) & kutu.size
        : null;
    final metin = _paylasimMetni;
    _kapat();
    try {
      await SharePlus.instance.share(ShareParams(
        text: metin,
        subject: 'Erzurum Kampüs · ${widget.paylasimTuru ?? 'İlan'}',
        sharePositionOrigin: kaynak,
      ));
    } catch (e) {
      debugPrint('Paylaşım açılamadı: $e');
      KampusToast.hata(
        'Paylaşım açılamadı',
        mesaj: '"Bağlantıyı Kopyala" ile alıp kendin de gönderebilirsin.',
      );
    }
  }

  Future<void> _baglantiyiKopyala() async {
    await Clipboard.setData(ClipboardData(text: _baglanti));
    HapticFeedback.selectionClick();
    KampusToast.basari(
      'Bağlantı kopyalandı',
      mesaj: 'İstediğin yere yapıştırıp paylaşabilirsin.',
      ikon: Icons.link_rounded,
    );
    _kapat();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DURUM — Satıldı / Teslim Edildi / Sahibine Ulaştı ⇄ Yeniden Yayına Al
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _durumuDegistir() async {
    var degisti = false;
    if (_tamamlandi) {
      await _yurut(_Islem.durum, () async {
        degisti = await IlanDurumAkisi.yenidenAc(widget.postId);
      });
    } else {
      degisti = await IlanDurumAkisi.tamamla(
        context,
        postId: widget.postId,
        paylasimTuru: widget.paylasimTuru,
        kayipTuru: widget.kayipTuru,
        onaylandi: () {
          if (mounted) setState(() => _suren = _Islem.durum);
        },
      );
      if (mounted) setState(() => _suren = null);
    }
    if (degisti) _kapat(_Secim.durumDegisti);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SİL
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _sil() async {
    final onay = await kampusOnay(
      context,
      baslik: 'İlan silinsin mi?',
      mesaj: _tamamlandi
          ? 'Fotoğraf ve videolarıyla birlikte kalıcı olarak silinir.'
          : 'Fotoğraf ve videolarıyla birlikte kalıcı olarak silinir. '
              'Amacına ulaştıysa silmek yerine '
              '"${IlanMetinleri.tamamlandiEtiketi(widget.paylasimTuru, widget.kayipTuru)}" '
              'olarak da işaretleyebilirsin.',
      onay: 'Sil',
      tehlikeli: true,
      ikon: Icons.delete_outline_rounded,
    );
    if (!onay) return;

    await _yurut(_Islem.sil, () async {
      try {
        final ref = _db.collection('Posts').doc(widget.postId);
        final veri = (await ref.get().timeout(const Duration(seconds: 12))).data();

        if (veri == null) {
          KampusToast.bilgi('Bu ilan zaten kaldırılmış',
              ikon: Icons.delete_outline_rounded);
          _kapat(_Secim.silindi);
          return;
        }
        if (veri['userId'] != _uid) {
          KampusToast.uyari('Bu ilan sana ait değil',
              mesaj: 'Yalnızca kendi ilanlarını silebilirsin.');
          return;
        }

        // Önce kayıt silinir, medya ondan sonra temizlenir: silme yarıda
        // kalırsa ilan kırık fotoğraflarla akışta kalmasın.
        final silme = ref.delete();
        PostCacheService.instance.ilanDegisti(widget.postId);
        unawaited(silme.then(
          (_) => PostUploadService.instance.ilanMedyasiniSil(veri),
          onError: (Object _) {},
        ));
        final ulasti = await DostcaHata.yaz(silme);

        HapticFeedback.mediumImpact();
        KampusToast.basari(
          'İlanın silindi',
          mesaj: ulasti
              ? 'Fotoğraf ve videolarıyla birlikte kaldırıldı.'
              : 'Bağlantın yavaş; silme işlemi internet gelince tamamlanacak.',
          ikon: Icons.delete_outline_rounded,
        );
        _kapat(_Secim.silindi);
      } catch (e) {
        debugPrint('İlan silinemedi: $e');
        KampusToast.hata('İlan silinemedi', mesaj: DostcaHata.metin(e));
      }
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ŞİKÂYET
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _sikayetEt() async {
    final uid = _uid;
    if (uid == null) return _girisGerekli();
    final veri = await SikayetPenceresi.ac(context);
    if (veri == null) return;

    await _yurut(_Islem.sikayet, () async {
      try {
        if (await _dahaOnceBildirildi(uid)) {
          KampusToast.bilgi(
            'Bu ilanı zaten bildirmişsin',
            mesaj: 'Ekibimiz inceliyor; tekrar bildirmene gerek yok.',
            ikon: Icons.flag_rounded,
          );
        } else {
          final ulasti = await DostcaHata.yaz(_db.collection('Reports').add({
            'reportedPostId': widget.postId,
            'reportedUserId': widget.ownerId,
            'reporterUserId': uid,
            'kategori': widget.kategori ?? 'Bilinmiyor',
            'reason': veri.fullReason,
            'mainCategory': veri.mainCategory,
            'subCategory': veri.subCategory,
            'detail': veri.detail,
            'targetType': 'post',
            'timestamp': FieldValue.serverTimestamp(),
            'status': 'Bekliyor',
          }));
          KampusToast.basari(
            'Bildirimin bize ulaştı',
            mesaj: ulasti
                ? 'Ekibimiz en kısa sürede inceleyecek. Kampüsü güvenli tuttuğun için teşekkürler.'
                : 'Bağlantın yavaş; bildirimin internet gelince otomatik iletilecek.',
            ikon: Icons.flag_rounded,
          );
        }
        _kapat();
      } catch (e) {
        debugPrint('Şikâyet gönderilemedi: $e');
        KampusToast.hata('Bildirimin gönderilemedi', mesaj: DostcaHata.metin(e));
      }
    });
  }

  /// Aynı kişinin aynı ilanı ikinci kez bildirmesini önler. Okuma izni yoksa
  /// ya da sorgu başarısız olursa bildirim yine de gönderilir: tekrar eden
  /// bir bildirim, hiç ulaşmayan bir bildirimden iyidir.
  Future<bool> _dahaOnceBildirildi(String uid) async {
    try {
      final onceki = await _db
          .collection('Reports')
          .where('reportedPostId', isEqualTo: widget.postId)
          .where('reporterUserId', isEqualTo: uid)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 6));
      return onceki.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Önceki şikâyet kontrol edilemedi: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ENGELLE
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _engelle() async {
    final uid = _uid;
    if (uid == null) return _girisGerekli();
    final engellendi = await EngellemeAkisi.engelle(
      context,
      benim: uid,
      hedef: widget.ownerId,
      kaynak: 'ilan',
      onaylandi: () {
        if (mounted) setState(() => _suren = _Islem.engelle);
      },
    );
    if (mounted) setState(() => _suren = null);
    if (engellendi) _kapat(_Secim.engellendi);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final yesil = context.isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    final turuncu = context.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final mavi = context.isDark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);

    return PopScope(
      canPop: _suren == null,
      child: Container(
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.kcBord,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                if (widget.isOwner) ...[
                  _tamamlandi
                      ? _satir(
                          ikon: Icons.replay_rounded,
                          etiket: 'Yeniden Yayına Al',
                          aciklama: 'İlan tekrar akışta görünür',
                          renk: context.kcVurgu,
                          islem: _Islem.durum,
                          onTap: _durumuDegistir,
                        )
                      : _satir(
                          ikon: Icons.check_circle_rounded,
                          etiket: IlanMetinleri.tamamlaEylemi(
                              widget.paylasimTuru, widget.kayipTuru),
                          aciklama: 'Akıştan kalkar, profilinde rozetiyle kalır',
                          renk: yesil,
                          islem: _Islem.durum,
                          onTap: _durumuDegistir,
                        ),
                  _satir(
                    ikon: Icons.edit_rounded,
                    etiket: 'Düzenle',
                    aciklama: 'Fotoğrafları ve bilgileri güncelle',
                    renk: context.kcVurgu,
                    onTap: () => _kapat(_Secim.duzenle),
                  ),
                ],
                _satir(
                  ikon: Icons.share_rounded,
                  etiket: 'Paylaş',
                  aciklama: 'Arkadaşlarına gönder',
                  renk: mavi,
                  onTap: _paylas,
                ),
                _satir(
                  ikon: Icons.link_rounded,
                  etiket: 'Bağlantıyı Kopyala',
                  renk: mavi,
                  onTap: _baglantiyiKopyala,
                ),
                if (widget.isOwner || !_ekipIlani)
                  Divider(height: 17, indent: 20, endIndent: 20, color: context.kcBord),
                if (widget.isOwner)
                  _satir(
                    ikon: Icons.delete_outline_rounded,
                    etiket: 'Sil',
                    aciklama: 'Bu işlem geri alınamaz',
                    renk: context.kcHata,
                    tehlikeli: true,
                    islem: _Islem.sil,
                    onTap: _sil,
                  )
                else if (!_ekipIlani) ...[
                  _satir(
                    ikon: Icons.flag_outlined,
                    etiket: 'İlanı Şikâyet Et',
                    aciklama: 'Uygunsuz ya da yanıltıcıysa bize bildir',
                    renk: turuncu,
                    islem: _Islem.sikayet,
                    onTap: _sikayetEt,
                  ),
                  _satir(
                    ikon: Icons.block_rounded,
                    etiket: 'Kullanıcıyı Engelle',
                    aciklama: 'İlanlarını görmezsin, sana yazamaz',
                    renk: context.kcHata,
                    tehlikeli: true,
                    islem: _Islem.engelle,
                    onTap: _engelle,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _satir({
    required IconData ikon,
    required String etiket,
    String? aciklama,
    required Color renk,
    required VoidCallback onTap,
    _Islem? islem,
    bool tehlikeli = false,
  }) {
    final suruyor = islem != null && _suren == islem;
    return InkWell(
      onTap: _suren != null ? null : onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: _suren == null || suruyor ? 1 : 0.45,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: renk.withValues(alpha: context.isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: suruyor
                    ? Padding(
                        padding: const EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2, color: renk),
                      )
                    : Icon(ikon, size: 21, color: renk),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      etiket,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: tehlikeli ? context.kcHata : context.kcText,
                      ),
                    ),
                    if (aciklama != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        aciklama,
                        style: TextStyle(fontSize: 12.5, color: context.kcSub),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
