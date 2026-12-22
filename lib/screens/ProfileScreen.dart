import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_karti.dart';
import 'package:erzurum_kampus/notlar/ders_notu.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_paylas_ekrani.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/screens/PostCard.dart';
import 'package:erzurum_kampus/screens/ProfilDuzenle.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/services/favori_ilanlar.dart';
import 'package:erzurum_kampus/services/iletisim_bilgisi.dart';
import 'package:erzurum_kampus/services/kullanici_olaylari.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ad_banner_widget.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/esit_yazi.dart';
import 'package:erzurum_kampus/widgets/engelleme_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:erzurum_kampus/widgets/kullanici_sikayeti.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

enum _Sekme {
  ilanlar('İlanlarım', Icons.grid_view_rounded),
  favoriler('Favorilerim', Icons.favorite_border_rounded),
  notlar('Notlarım', Icons.menu_book_rounded);

  const _Sekme(this.etiket, this.ikon);
  final String etiket;
  final IconData ikon;
}

/// Kişinin profili: fotoğrafı, bölümü, telefonu, ilanları ve notları.
///
/// Kendi profilinde ilanlar, favoriler ve notlar sekme sekmedir; başkasının
/// profilinde önce ilanları, altında notları görünür.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.userId,
    this.sohbettenAcildi = false,
    @visibleForTesting this.db,
    @visibleForTesting this.benimUid,
    @visibleForTesting this.notServisi,
  });

  final String userId;

  /// Bu kişiyle açık sohbetten gelindiyse "Mesaj Gönder" o sohbete geri döner;
  /// üst üste ikinci bir sohbet açılmaz.
  final bool sohbettenAcildi;

  final FirebaseFirestore? db;
  final String? benimUid;
  final NotServisi? notServisi;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final FirebaseFirestore _db = widget.db ?? FirebaseFirestore.instance;
  late final String? _benim =
      widget.benimUid ?? FirebaseAuth.instance.currentUser?.uid;
  late final NotServisi _notServisi = widget.notServisi ?? NotServisi.instance;

  // ── Kişi ──────────────────────────────────────────────────────────────────
  Map<String, dynamic>? _kisi;
  bool _okundu = false;
  Object? _kisiHatasi;
  String? _foto;
  bool _fotoArandi = false;
  bool _engelli = false;
  bool _engelIsleniyor = false;

  // ── İçerik ────────────────────────────────────────────────────────────────
  _Sekme _sekme = _Sekme.ilanlar;
  List<Post>? _ilanlar;
  Object? _ilanHatasi;
  List<DersNotu>? _notlar;
  Object? _notHatasi;
  FavoriIlanlar? _favoriler;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _ilanAboneligi;
  StreamSubscription<List<DersNotu>>? _notAboneligi;
  StreamSubscription<bool>? _engelAboneligi;
  StreamSubscription<String>? _kisiAboneligi;

  bool get _benimProfilim => widget.userId == _benim;
  bool get _ekip => Yonetici.mi(widget.userId);

  String _alan(String ad) => '${_kisi?[ad] ?? ''}'.trim();
  String get _adSoyad =>
      Turkce.isimFormatla('${_alan('ad')} ${_alan('soyad')}');

  // ══════════════════════════════════════════════════════════════════════════
  //  VERİ
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    unawaited(_kisiyiOku());
    _ilanlariDinle();
    // Kendi profilinde favoriler ve notlar, sekmeleri açılınca okunur.
    if (!_benimProfilim) {
      _notlariDinle();
      _engeliDinle();
    }
    _kisiAboneligi = KullaniciOlaylari.akis.listen((uid) {
      if (uid == widget.userId) unawaited(_kisiyiOku());
    });
  }

  @override
  void dispose() {
    _ilanAboneligi?.cancel();
    _notAboneligi?.cancel();
    _engelAboneligi?.cancel();
    _kisiAboneligi?.cancel();
    _favoriler?.dispose();
    super.dispose();
  }

  /// Okuyabildiyse `true`.
  Future<bool> _kisiyiOku() async {
    try {
      final belge = await _db.collection('users').doc(widget.userId).get();
      final veri = belge.data();
      if (veri == null && belge.metadata.isFromCache) {
        throw TimeoutException('Profil okunamadı: çevrim dışı');
      }
      if (!mounted) return true;
      final adres = ProfilFotografi.belgeden(veri);
      setState(() {
        _kisi = veri;
        _okundu = true;
        _kisiHatasi = null;
        if (adres != null || !_fotoArandi) _foto = adres;
        _fotoArandi = _fotoArandi || adres != null || veri == null;
      });
      // Adresi belgeye yazılmamış eski hesaplar: fotoğraf Storage'da olabilir.
      if (adres == null && veri != null) {
        final depo = await ProfilFotografi.depodan(widget.userId);
        if (!mounted) return true;
        setState(() {
          _foto = depo;
          _fotoArandi = true;
        });
      }
      return true;
    } catch (e) {
      debugPrint('Profil okunamadı: $e');
      if (mounted) setState(() => _kisiHatasi = e);
      return false;
    }
  }

  void _ilanlariDinle() {
    _ilanAboneligi?.cancel();
    if (_ilanHatasi != null) setState(() => _ilanHatasi = null);
    _ilanAboneligi = _db
        .collection('Posts')
        .where('userId', isEqualTo: widget.userId)
        .snapshots(includeMetadataChanges: true)
        .listen((s) {
      if (!mounted) return;
      // Yalnızca "sunucuya ulaştı" bilgisi değişti: listeyi yeniden kurma.
      if (_ilanlar != null && _ilanHatasi == null && s.docChanges.isEmpty) return;
      // Bağlantı yokken önbellek boş: "ilanı yok" demek yanıltıcı olur.
      if (s.docs.isEmpty && s.metadata.isFromCache) {
        setState(() => _ilanHatasi = TimeoutException('İlanlar: çevrim dışı'));
        return;
      }
      setState(() {
        _ilanHatasi = null;
        _ilanlar = _sirala([
          for (final d in s.docs) ?Post.fromMap(d.data(), d.id),
        ]);
      });
    }, onError: (Object e) {
      debugPrint('Profil ilanları okunamadı: $e');
      if (mounted) setState(() => _ilanHatasi = e);
    });
  }

  /// Yayındaki ilanlar önce, satılan / teslim edilenler sonra; ikisi de yeniden
  /// eskiye. Az önce paylaşılan ilanın tarihi sunucudan gelene kadar boştur, o
  /// en üsttedir (eskiden bir an için en alta düşüyordu).
  static List<Post> _sirala(List<Post> ilanlar) {
    int an(Post p) => p.timestamp?.millisecondsSinceEpoch ??
        (p.tarihStr == null ? 1 << 52 : 0);
    return ilanlar
      ..sort((a, b) => a.tamamlandi != b.tamamlandi
          ? (a.tamamlandi ? 1 : -1)
          : an(b).compareTo(an(a)));
  }

  void _notlariDinle() {
    _notAboneligi?.cancel();
    if (_notHatasi != null) setState(() => _notHatasi = null);
    _notAboneligi = _notServisi
        .kullanicininNotlari(widget.userId, kaldirilanlarDahil: _benimProfilim)
        .listen((notlar) {
      if (mounted) {
        setState(() {
          _notlar = notlar;
          _notHatasi = null;
        });
      }
    }, onError: (Object e) {
      debugPrint('Profil notları okunamadı: $e');
      if (mounted) setState(() => _notHatasi = e);
    });
  }

  void _engeliDinle() {
    final benim = _benim;
    if (benim == null || _ekip) return;
    _engelAboneligi = EngellemeServisi.engelliMi(
      benim: benim,
      hedef: widget.userId,
      db: _db,
    ).listen((engelli) {
      if (mounted && engelli != _engelli) setState(() => _engelli = engelli);
    }, onError: (Object e) => debugPrint('Engel bilgisi okunamadı: $e'));
  }

  Future<void> _yenile() async {
    if (_ilanHatasi != null) _ilanlariDinle();
    if (_notHatasi != null) _notlariDinle();
    final (kisiTamam, _) =
        await (_kisiyiOku(), _favoriler?.yenile() ?? Future<void>.value()).wait;
    if (!kisiTamam && mounted && _kisi != null) {
      KampusToast.uyari('Yenilenemedi', mesaj: DostcaHata.metin(_kisiHatasi));
    }
  }

  void _tekrarDene() {
    setState(() => _kisiHatasi = null);
    unawaited(_kisiyiOku());
    if (_ilanHatasi != null) _ilanlariDinle();
    if (_notHatasi != null) _notlariDinle();
  }

  void _sekmeSec(_Sekme sekme) {
    if (sekme == _sekme) return;
    HapticFeedback.selectionClick();
    setState(() => _sekme = sekme);
    switch (sekme) {
      case _Sekme.favoriler when _favoriler == null && _benim != null:
        _favoriler = FavoriIlanlar(uid: _benim, db: _db)
          ..addListener(() {
            if (mounted) setState(() {});
          });
        unawaited(_favoriler!.yenile());
      case _Sekme.notlar when _notAboneligi == null:
        _notlariDinle();
      case _:
        break;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  EYLEMLER
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _git(Widget sayfa) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => sayfa));

  void _mesajGonder() {
    if (widget.sohbettenAcildi) {
      Navigator.pop(context);
      return;
    }
    _git(ChatScreen(hedefUserId: widget.userId));
  }

  void _fotografaDokun() {
    if (_foto case final foto?) {
      ImageDetailScreen.ac(context, imageUrls: [foto]);
    } else if (_benimProfilim) {
      _git(const ProfilDuzenle());
    }
  }

  Future<void> _ara(String telefon) async {
    final uri = Uri(scheme: 'tel', path: telefon.replaceAll(RegExp(r'[^0-9+]'), ''));
    var acildi = false;
    try {
      acildi = await launchUrl(uri);
    } catch (e) {
      debugPrint('Arama açılamadı: $e');
    }
    if (acildi) return;
    // Arama yapamayan cihaz (tablet): numara elinin altında olsun.
    await Clipboard.setData(ClipboardData(text: telefon));
    KampusToast.bilgi(
      'Numara kopyalandı',
      mesaj: 'Bu cihazdan arama başlatılamadı; numarayı istediğin yere yapıştırabilirsin.',
      ikon: Icons.content_copy_rounded,
    );
  }

  Future<void> _engelle() async {
    final benim = _benim;
    if (benim == null) return;
    await EngellemeAkisi.engelle(
      context,
      benim: benim,
      hedef: widget.userId,
      kaynak: 'profil',
      db: _db,
    );
  }

  Future<void> _engeliKaldir() async {
    final benim = _benim;
    if (benim == null || _engelIsleniyor) return;
    setState(() => _engelIsleniyor = true);
    await EngellemeAkisi.kaldir(
      benim: benim,
      hedef: widget.userId,
      kaynak: 'profil',
      db: _db,
    );
    if (mounted) setState(() => _engelIsleniyor = false);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: Text(
          _benimProfilim ? 'Profilim' : 'Profil',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        leading: IconButton(
          tooltip: 'Geri',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: [
          if (_benimProfilim)
            IconButton(
              tooltip: 'Profili düzenle',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _git(const ProfilDuzenle()),
            )
          else if (_kisi != null && !_ekip)
            _menu(),
        ],
      ),
      floatingActionButton: _hizliDugme(),
      // Reklam alt çubukta durur: "İlan Ver" düğmesi üstüne binmez.
      bottomNavigationBar: const SafeArea(top: false, child: AdBannerWidget()),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: _govde(),
      ),
    );
  }

  Widget _govde() {
    if (_kisi != null) {
      return RefreshIndicator(
        key: const ValueKey('profil'),
        onRefresh: _yenile,
        color: AppColors.accent,
        backgroundColor: context.kcSurf,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: _baslik()),
            ..._icerik(),
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      );
    }
    if (_kisiHatasi != null) {
      return KampusDurumSayfasi(
        key: const ValueKey('hata'),
        child: KampusDurum.hata(
          hata: _kisiHatasi,
          baslik: 'Profil yüklenemedi',
          tekrar: _tekrarDene,
        ),
      );
    }
    if (_okundu) {
      return KampusDurumSayfasi(
        key: const ValueKey('yok'),
        child: _benimProfilim
            ? KampusDurum(
                ikon: Icons.person_outline_rounded,
                baslik: 'Profilin hazırlanıyor',
                mesaj: 'Bilgilerin birkaç saniye içinde burada olacak.',
                aksiyonEtiketi: 'Yenile',
                aksiyonIkonu: Icons.refresh_rounded,
                aksiyon: _tekrarDene,
              )
            : KampusDurum(
                ikon: Icons.person_off_rounded,
                baslik: 'Bu hesap artık yok',
                mesaj: 'Kişi hesabını kapatmış olabilir.',
                aksiyonEtiketi: 'Geri Dön',
                aksiyon: () => Navigator.maybePop(context),
              ),
      );
    }
    return _ProfilIskeleti(key: const ValueKey('iskelet'), benim: _benimProfilim);
  }

  Widget _menu() {
    PopupMenuItem<VoidCallback> satir(
            VoidCallback eylem, IconData ikon, Color renk, String etiket) =>
        PopupMenuItem(
          value: eylem,
          child: Row(
            children: [
              Icon(ikon, color: renk, size: 20),
              const SizedBox(width: 12),
              Text(
                etiket,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.kcText,
                ),
              ),
            ],
          ),
        );

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Seçenekler',
      icon: const Icon(Icons.more_vert_rounded),
      color: context.kcSurf,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (eylem) => eylem(),
      itemBuilder: (_) => [
        satir(
          () => KullaniciSikayeti.bildir(context, hedefUid: widget.userId),
          Icons.flag_outlined,
          context.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
          'Kullanıcıyı Şikâyet Et',
        ),
        _engelli
            ? satir(_engeliKaldir, Icons.person_add_alt_1_rounded,
                context.kcVurgu, 'Engeli Kaldır')
            : satir(_engelle, Icons.block_rounded, context.kcHata,
                'Kullanıcıyı Engelle'),
      ],
    );
  }

  /// Boş listede aynı düğme zaten ekranın ortasındadır; iki kez gösterilmez.
  Widget? _hizliDugme() {
    if (!_benimProfilim || _kisi == null) return null;
    final (etiket, sayfa) = switch (_sekme) {
      _Sekme.ilanlar when _ilanlar?.isNotEmpty ?? false =>
        ('İlan Ver', const NewPostScreen() as Widget),
      _Sekme.notlar when _notlar?.isNotEmpty ?? false =>
        ('Not Paylaş', const NotPaylasEkrani() as Widget),
      _ => (null, null),
    };
    if (etiket == null || sayfa == null) return null;
    return FloatingActionButton.extended(
      key: ValueKey(etiket),
      heroTag: 'profil_hizli_dugme',
      onPressed: () => _git(sayfa),
      backgroundColor: const Color(0xFF4F46E5),
      foregroundColor: Colors.white,
      elevation: 6,
      icon: const Icon(Icons.add_rounded, size: 22),
      label: Text(
        etiket,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    );
  }

  // ── Üst bölüm: kim? ──────────────────────────────────────────────────────

  Widget _baslik() {
    final ad = _adSoyad;
    final bio = _alan('bio');
    final bolum = _alan('bolum');
    final telefon = IletisimBilgisi.gorunenTelefon(_kisi);
    final uyelik = switch (_kisi?['olusturmaTarihi']) {
      final Timestamp t => Zaman.uyelik(t.toDate()),
      _ => null,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: [
          Semantics(
            button: _foto != null || _benimProfilim,
            label: _foto != null
                ? 'Profil fotoğrafını büyüt'
                : _benimProfilim
                    ? 'Profil fotoğrafı ekle'
                    : 'Profil fotoğrafı yok',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: _fotografaDokun,
              child: Hero(
                tag: 'profil-foto-${widget.userId}',
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent
                            .withValues(alpha: context.isDark ? 0.28 : 0.2),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: KisiAvatari(url: _foto, ad: ad, boyut: 108),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  ad.isEmpty ? 'Kampüs öğrencisi' : ad,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 21,
                    height: 1.25,
                    letterSpacing: -0.4,
                    fontWeight: FontWeight.w800,
                    color: context.kcText,
                  ),
                ),
              ),
              if (_ekip)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.verified_rounded,
                    color: const Color(0xFF1D9BF0),
                    size: 22,
                    semanticLabel: 'Onaylı Kampüs hesabı',
                  ),
                ),
            ],
          ),
          if (bolum.isNotEmpty) ...[
            const SizedBox(height: 8),
            _BolumRozeti(bolum),
          ],
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.kcSub, fontSize: 14, height: 1.5),
            ),
          ],
          if (uyelik != null) ...[
            const SizedBox(height: 10),
            Text(
              uyelik,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.kcMuted, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 20),
          if (telefon.isNotEmpty && !_engelli) ...[
            _TelefonSatiri(telefon: telefon, onTap: () => _ara(telefon)),
            const SizedBox(height: 12),
          ],
          if (!_benimProfilim)
            _engelli ? _engelBilgisi() : _mesajDugmesi()
          else if (_fotoArandi && _foto == null)
            KampusIpucu(
              baslik: 'Fotoğrafın eksik',
              mesaj: 'Profil fotoğrafı olan kişilere daha kolay güveniliyor. '
                  'İstersen şimdi ekle.',
              ikon: Icons.add_a_photo_rounded,
              hatirlaAnahtari: 'profil.fotograf',
              aksiyonlar: [
                KampusIpucuAksiyonu(
                  etiket: 'Fotoğraf Ekle',
                  vurgulu: true,
                  onTap: () => _git(const ProfilDuzenle()),
                ),
              ],
            ),
          const SizedBox(height: 20),
          if (_benimProfilim) _SekmeCubugu(secili: _sekme, onSec: _sekmeSec),
        ],
      ),
    );
  }

  Widget _mesajDugmesi() => SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _benim == null ? null : _mesajGonder,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 50),
            backgroundColor: const Color(0xFF4F46E5),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
          label: const Text(
            'Mesaj Gönder',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      );

  Widget _engelBilgisi() => KampusIpucu(
        baslik: 'Bu kişiyi engelledin',
        mesaj: 'İlanları ve notları gizli, sana mesaj da atamaz.',
        ton: KampusTon.uyari,
        ikon: Icons.block_rounded,
        yukleniyor: _engelIsleniyor,
        aksiyonlar: [
          KampusIpucuAksiyonu(etiket: 'Engeli Kaldır', onTap: _engeliKaldir),
        ],
      );

  // ── Alt bölüm: neler paylaştı? ───────────────────────────────────────────

  List<Widget> _icerik() {
    if (_benimProfilim) {
      return switch (_sekme) {
        _Sekme.ilanlar => _ilanlarim(),
        _Sekme.favoriler => _favorilerim(),
        _Sekme.notlar => _notlarim(),
      };
    }
    if (_engelli) return const [];

    final ilanlar = _ilanlar;
    final notlar = _notlar;
    final notlarBekleniyor = notlar == null && _notHatasi == null;

    if (ilanlar == null) {
      return [_ilanHatasi == null ? _iskelet() : _hata(_ilanHatasi, _ilanlariDinle)];
    }
    if (ilanlar.isEmpty) {
      if (notlarBekleniyor) return [_iskelet()];
      if (notlar == null || notlar.isEmpty) {
        return [
          _tekParca(const KampusDurum(
            ikon: Icons.inbox_rounded,
            baslik: 'Henüz paylaşımı yok',
            mesaj: 'Yeni bir ilan ya da not paylaştığında burada görürsün.',
            yogun: true,
          )),
        ];
      }
    }
    return [
      if (ilanlar.isNotEmpty) ...[
        _bolumBasligi(Icons.grid_view_rounded, 'İlanları', ilanlar.length),
        _ilanListesi(ilanlar),
      ],
      if (notlar != null && notlar.isNotEmpty) ...[
        _bolumBasligi(Icons.menu_book_rounded, 'Notları', notlar.length),
        _notListesi(notlar),
      ],
    ];
  }

  List<Widget> _ilanlarim() {
    final ilanlar = _ilanlar;
    if (ilanlar == null) {
      return [_ilanHatasi == null ? _iskelet() : _hata(_ilanHatasi, _ilanlariDinle)];
    }
    if (ilanlar.isEmpty) {
      return [
        _tekParca(KampusDurum(
          ikon: Icons.add_photo_alternate_rounded,
          baslik: 'İlk ilanını ver',
          mesaj: 'Kullanmadığın eşyanı sat, bağışla ya da kaybettiğin bir '
              'eşyayı duyur. İlanların burada toplanır.',
          aksiyonEtiketi: 'İlan Ver',
          aksiyonIkonu: Icons.add_rounded,
          aksiyon: () => _git(const NewPostScreen()),
          yogun: true,
        )),
      ];
    }
    return [_ilanListesi(ilanlar)];
  }

  List<Widget> _favorilerim() {
    final f = _favoriler;
    if (f == null || (!f.hazir && f.hata == null)) return [_iskelet()];
    if (f.ilanlar.isEmpty) {
      if (f.hata != null) return [_hata(f.hata, f.yenile)];
      return [
        _tekParca(const KampusDurum(
          ikon: Icons.favorite_rounded,
          baslik: 'Henüz favorin yok',
          mesaj: 'Beğendiğin ilanlarda kalbe dokun; burada saklansın, '
              'sonra kolayca bul.',
          ton: KampusTon.sihir,
          yogun: true,
        )),
      ];
    }
    return [
      _ilanListesi(f.ilanlar),
      if (f.dahaVar)
        SliverToBoxAdapter(
          child: _DahaFazla(key: ValueKey(f.ilanlar.length), yukle: f.dahaFazla),
        ),
    ];
  }

  List<Widget> _notlarim() {
    final notlar = _notlar;
    if (notlar == null) {
      return [_notHatasi == null ? _notIskeleti() : _hata(_notHatasi, _notlariDinle)];
    }
    if (notlar.isEmpty) {
      return [
        _tekParca(KampusDurum(
          ikon: Icons.menu_book_rounded,
          baslik: 'Henüz not paylaşmadın',
          mesaj: 'Ders notlarını ücretsiz ya da satılık paylaş; '
              'hem arkadaşların faydalansın hem sen kazan.',
          aksiyonEtiketi: 'Not Paylaş',
          aksiyonIkonu: Icons.add_rounded,
          aksiyon: () => _git(const NotPaylasEkrani()),
          yogun: true,
        )),
      ];
    }
    return [_notListesi(notlar)];
  }

  // ── Listeler ─────────────────────────────────────────────────────────────

  /// Her üç ilandan sonra bir reklam şeridi.
  Widget _ilanListesi(List<Post> ilanlar) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      sliver: SliverList.builder(
        itemCount: ilanlar.length + ilanlar.length ~/ 3,
        findChildIndexCallback: (anahtar) {
          if (anahtar is! ValueKey<String?>) return null;
          final i = ilanlar.indexWhere((p) => p.documentId == anahtar.value);
          return i < 0 ? null : i + i ~/ 3;
        },
        itemBuilder: (_, i) {
          if ((i + 1) % 4 == 0) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: AdBannerWidget(),
            );
          }
          final ilan = ilanlar[i - i ~/ 4];
          return PostCard(
            key: ValueKey<String?>(ilan.documentId),
            post: ilan,
            currentUserId: _benim,
          );
        },
      ),
    );
  }

  Widget _notListesi(List<DersNotu> notlar) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      sliver: SliverList.builder(
        itemCount: notlar.length,
        itemBuilder: (_, i) => NotKarti(
          key: ValueKey(notlar[i].id),
          not: notlar[i],
          benimUid: _benim,
          sahipGorunumu: _benimProfilim,
          onTap: () => _git(NotDetayEkrani(notId: notlar[i].id, ilk: notlar[i])),
        ),
      ),
    );
  }

  Widget _bolumBasligi(IconData ikon, String baslik, int adet) =>
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Row(
            children: [
              Icon(ikon, size: 18, color: context.kcVurgu),
              const SizedBox(width: 8),
              Text(
                baslik,
                style: TextStyle(
                  fontSize: 17,
                  letterSpacing: -0.2,
                  fontWeight: FontWeight.w800,
                  color: context.kcText,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.kcVurguZemin,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$adet',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.kcVurgu,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _tekParca(Widget w) => SliverToBoxAdapter(
        child: Padding(padding: const EdgeInsets.only(top: 12), child: w),
      );

  Widget _hata(Object? hata, VoidCallback tekrar) =>
      _tekParca(KampusDurum.hata(hata: hata, tekrar: tekrar, yogun: true));

  Widget _iskelet() => const SliverToBoxAdapter(
        child: IskeletNabzi(child: Column(children: [IlanIskeleti(), IlanIskeleti()])),
      );

  Widget _notIskeleti() => const SliverToBoxAdapter(
        child: IskeletNabzi(
          child: Column(children: [_NotIskeleti(), _NotIskeleti(), _NotIskeleti()]),
        ),
      );
}

// ═════════════════════════════════════════════════════════════════════════════
//  PARÇALAR
// ═════════════════════════════════════════════════════════════════════════════

class _BolumRozeti extends StatelessWidget {
  const _BolumRozeti(this.bolum);
  final String bolum;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: context.kcVurguZemin,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.school_rounded, size: 14, color: context.kcVurgu),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                bolum,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.kcVurgu,
                ),
              ),
            ),
          ],
        ),
      );
}

class _TelefonSatiri extends StatelessWidget {
  const _TelefonSatiri({required this.telefon, required this.onTap});
  final String telefon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final yaricap = BorderRadius.circular(14);
    return Semantics(
      button: true,
      label: 'Telefon: $telefon. Aramak için dokun',
      excludeSemantics: true,
      child: Material(
        color: context.kcSurf,
        shape: RoundedRectangleBorder(
          borderRadius: yaricap,
          side: BorderSide(
            color: AppColors.accent.withValues(alpha: context.isDark ? 0.3 : 0.15),
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.kcVurguZemin,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.phone_rounded, size: 18, color: context.kcVurgu),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    telefon,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.kcText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Ara',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.kcVurgu,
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

class _SekmeCubugu extends StatelessWidget {
  const _SekmeCubugu({required this.secili, required this.onSec});
  final _Sekme secili;
  final ValueChanged<_Sekme> onSec;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: context.kcShadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, sinir) {
          // Üç etiket hep aynı boyda durur; yer daralınca simgeler kalkar.
          const simge = 22.0;
          final adlar = [for (final s in _Sekme.values) s.etiket];
          const yazi = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
          final yer = sinir.maxWidth / adlar.length - 12;
          final enUzun = EsitYazi.enGenis(context, adlar, yazi);
          final olcek = EsitYazi.olcek(
            context,
            etiketler: adlar,
            stil: yazi,
            yer: yer,
          );
          final simgeli = yer >= enUzun * olcek + simge;
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: olcek,
            child: Row(
              children: [
                for (final s in _Sekme.values)
                  Expanded(child: _sekme(context, s, simgeli)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sekme(BuildContext context, _Sekme s, bool simgeli) {
    final aktif = s == secili;
    final renk = aktif ? Colors.white : context.kcSub;
    return Semantics(
      button: true,
      selected: aktif,
      label: s.etiket,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSec(s),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: const Cubic(0.25, 1, 0.5, 1),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
          decoration: BoxDecoration(
            color: aktif ? const Color(0xFF4F46E5) : const Color(0x004F46E5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (simgeli) ...[
                  Icon(s.ikon, size: 16, color: renk),
                  const SizedBox(width: 6),
                ],
                Text(
                  s.etiket,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: renk,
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

/// Listenin sonu görününce devamını kendiliğinden getirir; gelmezse
/// dokunup yeniden denenir.
class _DahaFazla extends StatefulWidget {
  const _DahaFazla({super.key, required this.yukle});
  final Future<void> Function() yukle;

  @override
  State<_DahaFazla> createState() => _DahaFazlaState();
}

class _DahaFazlaState extends State<_DahaFazla> {
  bool _olmadi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _dene());
  }

  Future<void> _dene() async {
    if (!mounted) return;
    if (_olmadi) setState(() => _olmadi = false);
    try {
      await widget.yukle();
    } catch (e) {
      debugPrint('Favorilerin devamı okunamadı: $e');
      if (mounted) setState(() => _olmadi = true);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 72,
        child: Center(
          child: _olmadi
              ? TextButton.icon(
                  onPressed: _dene,
                  style: TextButton.styleFrom(foregroundColor: context.kcVurgu),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Devamını yükle'),
                )
              : const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.accent,
                  ),
                ),
        ),
      );
}

// ── Yer tutucular ───────────────────────────────────────────────────────────

class _ProfilIskeleti extends StatelessWidget {
  const _ProfilIskeleti({super.key, required this.benim});
  final bool benim;

  @override
  Widget build(BuildContext context) => IskeletNabzi(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8),
          children: [
            const Center(child: IskeletKutu(boy: 108, daire: true)),
            const SizedBox(height: 18),
            const Center(child: IskeletKutu(en: 170, boy: 20)),
            const SizedBox(height: 12),
            const Center(child: IskeletKutu(en: 120, boy: 14)),
            const SizedBox(height: 28),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: IskeletKutu(en: double.infinity, boy: 50, yaricap: 14),
            ),
            const SizedBox(height: 16),
            if (!benim) const SizedBox(height: 8),
            const IlanIskeleti(),
          ],
        ),
      );
}

class _NotIskeleti extends StatelessWidget {
  const _NotIskeleti();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.kcBord.withValues(alpha: 0.6)),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IskeletKutu(en: 84, boy: 112, yaricap: 12),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 4),
                  IskeletKutu(en: double.infinity, boy: 15),
                  SizedBox(height: 9),
                  IskeletKutu(en: 130, boy: 12),
                  SizedBox(height: 30),
                  IskeletKutu(en: 76, boy: 24, yaricap: 8),
                ],
              ),
            ),
          ],
        ),
      );
}
