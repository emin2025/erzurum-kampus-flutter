import 'dart:async';
import 'dart:math' as math;

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/sozlesme.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlarim_ekrani.dart';
import 'package:erzurum_kampus/screens/InboxScreen.dart';
import 'package:erzurum_kampus/screens/NotificationService.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/ProfilDuzenle.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/Sifre_Degisme_Ekrani.dart';
import 'package:erzurum_kampus/screens/engellenenler_ekrani.dart';
import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/services/oturum_servisi.dart';
import 'package:erzurum_kampus/services/theme_service.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/destek_penceresi.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

/// Akışın sağından kayarak açılan seçenekler menüsü.
///
/// [okunmamis], "Mesajlarım" satırında görünen okunmamış mesaj sayısıdır.
void showOptionsSideMenu(
  BuildContext context, {
  int okunmamis = 0,
  @visibleForTesting User? kullanici,
}) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Menüyü kapat',
    barrierColor: Colors.black.withValues(alpha: 0.5),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (menuContext, _, _) => Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        // Menü sağa itilerek de kapanır.
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 350) Navigator.maybePop(menuContext);
        },
        child: Material(
          elevation: 16,
          color: menuContext.kcBg,
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: math.min(MediaQuery.sizeOf(menuContext).width * 0.78, 340),
            height: double.infinity,
            child: _Menu(
              sayfa: context,
              okunmamis: okunmamis,
              kullanici: kullanici,
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, animasyon, _, child) => SlideTransition(
      position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(
        CurvedAnimation(
          parent: animasyon,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      ),
      child: child,
    ),
  );
}

class _Menu extends StatefulWidget {
  const _Menu({
    required this.sayfa,
    required this.okunmamis,
    required this.kullanici,
  });

  /// Menüyü açan sayfa: menü kapandıktan sonra açılan pencereler buna bağlanır.
  final BuildContext sayfa;
  final int okunmamis;
  final User? kullanici;

  @override
  State<_Menu> createState() => _MenuState();
}

class _MenuState extends State<_Menu> {
  late final User? _kullanici =
      widget.kullanici ?? FirebaseAuth.instance.currentUser;
  late final AppLifecycleListener _yasam;

  String? _ad;
  String? _foto;
  bool _hazir = false;
  bool _cikiliyor = false;

  String get _uid => _kullanici?.uid ?? '';

  @override
  void initState() {
    super.initState();
    // Telefonun ayarlarından dönüldü: bildirim izni değişmiş olabilir.
    _yasam = AppLifecycleListener(onResume: () {
      if (mounted) setState(() {});
    });
    unawaited(_kisiyiOku());
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  Future<void> _kisiyiOku() async {
    final cache = PostCacheService.instance;
    final ad = await cache.getKullaniciAdi(_uid);
    if (!mounted) return;
    setState(() {
      _ad = ad?.tamAd;
      _hazir = true;
    });
    // Fotoğraf aranırken ad bekletilmez.
    final foto = await cache.getProfilUrl(_uid);
    if (mounted) setState(() => _foto = foto);
  }

  /// Menüyü kapatıp sayfayı açar.
  void _git(Widget sayfa) {
    Navigator.of(context)
      ..pop()
      ..push(MaterialPageRoute<void>(builder: (_) => sayfa));
  }

  void _destek() {
    Navigator.pop(context);
    // Menü kapandı; pencere, altındaki sayfanın üstünde açılır.
    if (widget.sayfa.mounted) unawaited(DestekPenceresi.ac(widget.sayfa));
  }

  Future<void> _bildirimler() async {
    final servis = NotificationService.instance;
    if (servis.izinVar) {
      KampusToast.basari(
        'Bildirimlerin açık',
        mesaj: 'Mesajları, teklifleri ve not taleplerini anında duyarsın.',
        ikon: Icons.notifications_active_rounded,
        aksiyonEtiketi: 'Ayarlar',
        aksiyon: () => unawaited(openAppSettings()),
      );
      return;
    }

    if (await servis.izinSorulabilir()) {
      final acildi = await servis.izinIste();
      if (acildi) {
        KampusToast.basari(
          'Bildirimlerin açıldı',
          mesaj: 'Mesajları, teklifleri ve not taleplerini anında duyarsın.',
          ikon: Icons.notifications_active_rounded,
        );
      }
      if (mounted) setState(() {});
      return;
    }

    if (!mounted) return;
    final ayarlar = await kampusOnay(
      context,
      baslik: 'Bildirimler kapalı',
      mesaj: 'Yeni mesajları, teklifleri ve not taleplerini kaçırmamak için '
          'telefonunun ayarlarından Erzurum Kampüs bildirimlerini açabilirsin.',
      onay: 'Ayarları Aç',
      vazgec: 'Sonra',
      ikon: Icons.notifications_off_rounded,
    );
    if (ayarlar) unawaited(openAppSettings());
  }

  Future<void> _instagram() async {
    var acildi = false;
    try {
      acildi = await launchUrl(
        Uri.parse('https://www.instagram.com/erzurumkampus/'),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Instagram açılamadı: $e');
    }
    if (!acildi) {
      KampusToast.bilgi(
        'Instagram açılamadı',
        mesaj: 'Bizi @erzurumkampus adıyla bulabilirsin.',
        ikon: Icons.link_off_rounded,
      );
    }
  }

  Future<void> _cikisYap() async {
    if (_cikiliyor) return;
    final onay = await kampusOnay(
      context,
      baslik: 'Çıkış yapılsın mı?',
      mesaj: 'İlanların ve mesajların silinmez. Yeniden giriş yapana kadar '
          'bu telefona bildirim gelmez.',
      onay: 'Çıkış Yap',
      tehlikeli: true,
      ikon: Icons.logout_rounded,
    );
    if (!onay || !mounted) return;
    setState(() => _cikiliyor = true);
    final nav = Navigator.of(context);
    try {
      await OturumServisi.cikisYap();
    } catch (e) {
      debugPrint('Çıkış yapılamadı: $e');
      KampusToast.hata('Çıkış yapılamadı', mesaj: DostcaHata.metin(e));
      if (mounted) setState(() => _cikiliyor = false);
      return;
    }
    unawaited(nav.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const GirisEkrani()),
      (_) => false,
    ));
    KampusToast.bilgi(
      'Oturumun kapatıldı',
      mesaj: 'Görüşmek üzere!',
      ikon: Icons.waving_hand_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bildirimAcik = NotificationService.instance.izinVar;

    return SafeArea(
      left: false,
      child: AbsorbPointer(
        absorbing: _cikiliyor,
        child: Column(
          children: [
            _Baslik(
              ad: _ad,
              eposta: _kullanici?.email ?? '',
              foto: _foto,
              hazir: _hazir,
              onTap: () => _git(ProfileScreen(userId: _uid)),
            ),
            Divider(height: 1, color: context.kcBord),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
                children: [
                  _MenuSatiri(
                    ikon: Icons.person_outline_rounded,
                    baslik: 'Profilim',
                    onTap: () => _git(ProfileScreen(userId: _uid)),
                  ),
                  _MenuSatiri(
                    ikon: Icons.edit_outlined,
                    baslik: 'Profili Düzenle',
                    onTap: () => _git(const ProfilDuzenle()),
                  ),
                  _MenuSatiri(
                    ikon: Icons.chat_bubble_outline_rounded,
                    baslik: 'Mesajlarım',
                    sag: widget.okunmamis > 0
                        ? _SayiRozeti(sayi: widget.okunmamis)
                        : null,
                    onTap: () => _git(const InboxScreen()),
                  ),
                  const _BolumBasligi('Ders notları'),
                  _MenuSatiri(
                    ikon: Icons.menu_book_rounded,
                    baslik: 'Tüm Notlar',
                    onTap: () => _git(const NotlarEkrani()),
                  ),
                  _MenuSatiri(
                    ikon: Icons.collections_bookmark_outlined,
                    baslik: 'Notlarım',
                    altYazi: 'Paylaştıkların, aldıkların ve taleplerin',
                    onTap: () => _git(const NotlarimEkrani()),
                  ),
                  const _BolumBasligi('Ayarlar'),
                  _MenuSatiri(
                    ikon: bildirimAcik
                        ? Icons.notifications_outlined
                        : Icons.notifications_off_outlined,
                    baslik: 'Uygulama Bildirimleri',
                    sag: _DurumYazisi(acik: bildirimAcik),
                    onTap: _bildirimler,
                  ),
                  const _KaranlikModSatiri(),
                  if (SifreDegismeEkrani.kullanilabilir(_kullanici))
                    _MenuSatiri(
                      ikon: Icons.lock_outline_rounded,
                      baslik: 'Şifre İşlemleri',
                      onTap: () => _git(const SifreDegismeEkrani()),
                    ),
                  _MenuSatiri(
                    ikon: Icons.block_rounded,
                    baslik: 'Engellenen Kullanıcılar',
                    onTap: () => _git(const EngellenenlerEkrani()),
                  ),
                  const _BolumBasligi('Bize ulaş'),
                  _MenuSatiri(
                    ikon: Icons.help_outline_rounded,
                    baslik: 'Yardım ve Destek',
                    altYazi: 'Öneri, hata bildirimi ve sorular',
                    onTap: _destek,
                  ),
                  _InstagramSatiri(onTap: _instagram),
                  const _BolumBasligi('Gizlilik ve yasal'),
                  _MenuSatiri(
                    ikon: Icons.privacy_tip_outlined,
                    baslik: 'KVKK Aydınlatma Metni',
                    onTap: openAydinlatmaMetni,
                  ),
                  _MenuSatiri(
                    ikon: Icons.gavel_rounded,
                    baslik: 'Kullanıcı Sözleşmesi',
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => const ContractDialog(onayIste: false),
                    ),
                  ),
                  _MenuSatiri(
                    ikon: Icons.ads_click_rounded,
                    baslik: 'Reklam Tercihleri',
                    onTap: () =>
                        AdConsentService.instance.showConsentDialog(context),
                  ),
                  Divider(height: 25, color: context.kcBord),
                  _MenuSatiri(
                    ikon: Icons.logout_rounded,
                    baslik: _cikiliyor ? 'Çıkış yapılıyor…' : 'Oturumu Kapat',
                    renk: context.kcHata,
                    sag: _cikiliyor
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.kcHata,
                            ),
                          )
                        : null,
                    onTap: _cikisYap,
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

// ── Parçalar ─────────────────────────────────────────────────────────────────

class _Baslik extends StatelessWidget {
  const _Baslik({
    required this.ad,
    required this.eposta,
    required this.foto,
    required this.hazir,
    required this.onTap,
  });

  final String? ad;
  final String eposta;
  final String? foto;
  final bool hazir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isim = ad ?? '';
    return Material(
      color: context.kcSurf,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 22),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                KisiAvatari(url: foto, ad: isim, boyut: 72),
                const SizedBox(height: 12),
                if (!hazir)
                  const IskeletNabzi(child: IskeletKutu(en: 130, boy: 18))
                else
                  Text(
                    isim.isEmpty ? 'Profilim' : isim,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      letterSpacing: -0.3,
                      fontWeight: FontWeight.w800,
                      color: context.kcText,
                    ),
                  ),
                if (eposta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    eposta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: context.kcSub),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BolumBasligi extends StatelessWidget {
  const _BolumBasligi(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
        child: Semantics(
          header: true,
          child: Text(
            metin,
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 0.2,
              fontWeight: FontWeight.w700,
              color: context.kcMuted,
            ),
          ),
        ),
      );
}

class _MenuSatiri extends StatelessWidget {
  const _MenuSatiri({
    required this.ikon,
    required this.baslik,
    required this.onTap,
    this.altYazi,
    this.renk,
    this.sag,
  });

  final IconData ikon;
  final String baslik;
  final String? altYazi;
  final VoidCallback onTap;

  /// Yalnızca dikkat çekmesi gereken satırda (çıkış) verilir.
  final Color? renk;
  final Widget? sag;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(
          children: [
            Icon(ikon, size: 22, color: renk ?? context.kcVurgu),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    baslik,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: renk ?? context.kcText,
                    ),
                  ),
                  if (altYazi != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      altYazi!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: context.kcSub,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (sag != null) ...[const SizedBox(width: 10), sag!],
          ],
        ),
      ),
    );
  }
}

class _KaranlikModSatiri extends StatelessWidget {
  const _KaranlikModSatiri();

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    return MergeSemantics(
      child: InkWell(
        onTap: ThemeService.instance.toggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(
            children: [
              Icon(
                koyu ? Icons.dark_mode_rounded : Icons.light_mode_outlined,
                size: 22,
                color: context.kcVurgu,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Karanlık Mod',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.kcText,
                  ),
                ),
              ),
              Switch.adaptive(
                value: koyu,
                onChanged: (_) => ThemeService.instance.toggle(),
                activeThumbColor: Colors.white,
                activeTrackColor: const Color(0xFF6366F1),
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: context.kcMuted.withValues(alpha: 0.45),
                trackOutlineColor:
                    const WidgetStatePropertyAll(Colors.transparent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DurumYazisi extends StatelessWidget {
  const _DurumYazisi({required this.acik});
  final bool acik;

  @override
  Widget build(BuildContext context) => Text(
        acik ? 'Açık' : 'Kapalı',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: acik ? context.kcSub : context.kcHata,
        ),
      );
}

class _SayiRozeti extends StatelessWidget {
  const _SayiRozeti({required this.sayi});
  final int sayi;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$sayi okunmamış mesaj',
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFDC2626),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Text(
            sayi > 99 ? '99+' : '$sayi',
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      );
}

class _InstagramSatiri extends StatelessWidget {
  const _InstagramSatiri({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE1306C), Color(0xFFFF9A00)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.camera_alt_outlined,
                  size: 18, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Instagram',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: context.kcText,
                    ),
                  ),
                  Text(
                    '@erzurumkampus',
                    style: TextStyle(fontSize: 12, color: context.kcSub),
                  ),
                ],
              ),
            ),
            Icon(Icons.open_in_new_rounded, size: 16, color: context.kcMuted),
          ],
        ),
      ),
    );
  }
}
