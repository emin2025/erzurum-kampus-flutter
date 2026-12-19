import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestFeedScreen.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestScreen.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../bilesenler/not_karti.dart';
import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_akisi.dart';
import 'not_detay_ekrani.dart';
import 'not_paylas_ekrani.dart';
import 'notlar_tanitim.dart';
import 'notlarim_ekrani.dart';

/// Ders notlarının ana sayfası.
class NotlarEkrani extends StatefulWidget {
  const NotlarEkrani({super.key});

  @override
  State<NotlarEkrani> createState() => _NotlarEkraniState();
}

class _NotlarEkraniState extends State<NotlarEkrani> {
  final _akis = NotAkisi();
  final _kaydirma = ScrollController();
  final _arama = TextEditingController();
  final _aramaOdagi = FocusNode();
  Timer? _gecikme;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _akis.yenile();
    _kaydirma.addListener(_kaydirildi);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NotlarTanitimi.gerekirseGoster(context);
    });
  }

  @override
  void dispose() {
    _gecikme?.cancel();
    _kaydirma.dispose();
    _arama.dispose();
    _aramaOdagi.dispose();
    _akis.dispose();
    super.dispose();
  }

  void _kaydirildi() {
    if (_kaydirma.position.extentAfter < 700) _akis.dahaFazla();
  }

  void _aramaDegisti(String metin) {
    setState(() {}); // temizle düğmesi
    _gecikme?.cancel();
    _gecikme = Timer(const Duration(milliseconds: 350), () => _akis.ara(metin));
  }

  void _aramayiTemizle() {
    _gecikme?.cancel();
    _arama.clear();
    _akis.ara('');
    setState(() {});
  }

  bool _girisVar() {
    if (_uid != null) return true;
    KampusToast.bilgi(
      'Önce giriş yapmalısın',
      mesaj: 'Not paylaşmak ve almak için hesabınla giriş yap.',
      context: context,
    );
    return false;
  }

  Future<void> _paylas() async {
    if (!_girisVar()) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotPaylasEkrani()),
    );
  }

  void _notuAc(DersNotu not) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => NotDetayEkrani(notId: not.id, ilk: not),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        backgroundColor: context.kcSurf,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF312E81), Color(0xFF6366F1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.menu_book_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Ders Notları',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: context.kcText,
              ),
            ),
          ],
        ),
        actions: [
          _UstDugme(
            ikon: Icons.folder_special_rounded,
            ipucu: 'Notlarım',
            onTap: () {
              if (!_girisVar()) return;
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotlarimEkrani()),
              );
            },
          ),
          _UstDugme(
            ikon: Icons.help_outline_rounded,
            ipucu: 'Nasıl çalışır?',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotlarRehberiEkrani()),
            ),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: _AramaVeFiltre(
            akis: _akis,
            arama: _arama,
            odak: _aramaOdagi,
            degisti: _aramaDegisti,
            temizle: _aramayiTemizle,
          ),
        ),
      ),
      floatingActionButton: _PaylasDugmesi(onTap: _paylas),
      body: ListenableBuilder(
        listenable: _akis,
        builder: (context, _) => RefreshIndicator(
          color: AppColors.accent,
          onRefresh: _akis.yenile,
          child: _govde(),
        ),
      ),
    );
  }

  Widget _govde() {
    final a = _akis;
    final notlar = a.notlar;

    // İlk sayfa bekleniyor
    if (!a.yuklendi && notlar.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 10),
        children: const [_Iskelet(), _Iskelet(), _Iskelet(), _Iskelet()],
      );
    }

    if (a.hata != null && notlar.isEmpty) {
      return _TamEkranMesaj(
        ikon: Icons.wifi_off_rounded,
        baslik: 'Notlar yüklenemedi',
        metin: DostcaHata.metin(a.hata!),
        dugme: 'Tekrar dene',
        onTap: a.yenile,
      );
    }

    if (notlar.isEmpty) {
      if (a.aramaVar || a.filtre != NotFiltresi.hepsi) {
        return _TamEkranMesaj(
          ikon: Icons.manage_search_rounded,
          baslik: a.aramaVar
              ? '"${a.arama.trim()}" için not bulamadık'
              : 'Bu filtrede not yok',
          metin:
              'Bir not isteği aç; notu olan biri paylaştığında sana haber verelim.',
          dugme: 'Not isteği aç',
          onTap: _istekAc,
        );
      }
      return _TamEkranMesaj(
        ikon: Icons.auto_stories_rounded,
        baslik: 'İlk notu sen paylaş',
        metin:
            'Kampüste henüz paylaşılan not yok. Elindeki notları paylaş, '
            'arkadaşlarının işine yarasın.',
        dugme: 'Not paylaş',
        onTap: _paylas,
      );
    }

    final istekKarti = !a.aramaVar;
    final ekstra = istekKarti ? 1 : 0;
    return ListView.builder(
      controller: _kaydirma,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 110),
      itemCount: notlar.length + ekstra + 1,
      itemBuilder: (context, i) {
        if (istekKarti && i == 0) {
          return _IstekKarti(
            istekAc: _istekAc,
            istekleriGor: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NoteRequestFeedScreen()),
            ),
          );
        }
        final j = i - ekstra;
        if (j == notlar.length) return _ListeSonu(akis: a);
        return NotKarti(
          not: notlar[j],
          benimUid: _uid,
          onTap: () => _notuAc(notlar[j]),
        );
      },
    );
  }

  void _istekAc() {
    if (!_girisVar()) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NoteRequestScreen()),
    );
  }
}

// ── Parçalar ────────────────────────────────────────────────────────────────

class _UstDugme extends StatelessWidget {
  const _UstDugme({
    required this.ikon,
    required this.ipucu,
    required this.onTap,
  });
  final IconData ikon;
  final String ipucu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: ipucu,
    onPressed: onTap,
    icon: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF1E1B4B) : AppColors.accentSoft,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(
        ikon,
        size: 19,
        color: context.isDark ? const Color(0xFFA5B4FC) : AppColors.accent,
      ),
    ),
  );
}

class _AramaVeFiltre extends StatelessWidget {
  const _AramaVeFiltre({
    required this.akis,
    required this.arama,
    required this.odak,
    required this.degisti,
    required this.temizle,
  });

  final NotAkisi akis;
  final TextEditingController arama;
  final FocusNode odak;
  final ValueChanged<String> degisti;
  final VoidCallback temizle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.kcSurf,
        border: Border(
          bottom: BorderSide(color: context.kcBord.withValues(alpha: 0.5)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        children: [
          SizedBox(
            height: 46,
            child: TextField(
              controller: arama,
              focusNode: odak,
              onChanged: degisti,
              textInputAction: TextInputAction.search,
              onTapOutside: (_) => odak.unfocus(),
              style: TextStyle(fontSize: 15, color: context.kcText),
              decoration: InputDecoration(
                hintText: 'Ders, konu ya da bölüm ara',
                hintStyle: TextStyle(color: context.kcMuted, fontSize: 14.5),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: context.kcSub,
                  size: 21,
                ),
                suffixIcon: arama.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Temizle',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: context.kcSub,
                        ),
                        onPressed: temizle,
                      ),
                filled: true,
                fillColor: context.kcSurf2.withValues(
                  alpha: context.isDark ? 1 : 0.7,
                ),
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: AppColors.accent,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          ListenableBuilder(
            listenable: akis,
            builder: (context, _) => Row(
              children: [
                for (final (f, etiket, ikon) in const [
                  (NotFiltresi.hepsi, 'Tümü', Icons.apps_rounded),
                  (
                    NotFiltresi.ucretsiz,
                    'Ücretsiz',
                    Icons.volunteer_activism_rounded,
                  ),
                  (NotFiltresi.satilik, 'Satılık', Icons.sell_rounded),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FiltreCipi(
                      etiket: etiket,
                      ikon: ikon,
                      secili: akis.filtre == f,
                      onTap: () => akis.filtrele(f),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FiltreCipi extends StatelessWidget {
  const _FiltreCipi({
    required this.etiket,
    required this.ikon,
    required this.secili,
    required this.onTap,
  });
  final String etiket;
  final IconData ikon;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final yazi = secili ? Colors.white : context.kcSub;
    return Semantics(
      selected: secili,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            gradient: secili
                ? const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                  )
                : null,
            color: secili
                ? null
                : context.kcSurf2.withValues(alpha: context.isDark ? 1 : 0.7),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 15, color: yazi),
              const SizedBox(width: 6),
              Text(
                etiket,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: yazi,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaylasDugmesi extends StatelessWidget {
  const _PaylasDugmesi({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(
              0xFF4F46E5,
            ).withValues(alpha: context.isDark ? 0.2 : 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, color: Colors.white, size: 22),
                SizedBox(width: 6),
                Text(
                  'Not paylaş',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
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

class _IstekKarti extends StatelessWidget {
  const _IstekKarti({required this.istekAc, required this.istekleriGor});
  final VoidCallback istekAc;
  final VoidCallback istekleriGor;

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: koyu ? const Color(0xFF1A1838) : AppColors.accentSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.accent.withValues(alpha: koyu ? 0.25 : 0.14),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: koyu
                    ? AppColors.accent.withValues(alpha: 0.25)
                    : Colors.white,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                Icons.campaign_rounded,
                size: 20,
                color: koyu ? const Color(0xFFA5B4FC) : AppColors.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aradığın not yok mu?',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.kcText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'İstek aç, notu olan haber versin.',
                    style: TextStyle(fontSize: 12.5, color: context.kcSub),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: istekleriGor,
              style: TextButton.styleFrom(
                foregroundColor: koyu
                    ? const Color(0xFFA5B4FC)
                    : AppColors.accent,
                minimumSize: const Size(44, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text(
                'İstekler',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            FilledButton(
              onPressed: istekAc,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: const Text(
                'İstek aç',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListeSonu extends StatelessWidget {
  const _ListeSonu({required this.akis});
  final NotAkisi akis;

  @override
  Widget build(BuildContext context) {
    if (akis.hata != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton.icon(
            onPressed: akis.yenile,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Devamı yüklenemedi, tekrar dene'),
          ),
        ),
      );
    }
    if (!akis.bitti) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.accent,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Center(
        child: Text(
          'Hepsi bu kadar',
          style: TextStyle(fontSize: 12.5, color: context.kcMuted),
        ),
      ),
    );
  }
}

class _TamEkranMesaj extends StatelessWidget {
  const _TamEkranMesaj({
    required this.ikon,
    required this.baslik,
    required this.metin,
    required this.dugme,
    required this.onTap,
  });

  final IconData ikon;
  final String baslik;
  final String metin;
  final String dugme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, kutu) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: kutu.maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(36, 24, 36, 100),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: context.isDark
                        ? const Color(0xFF1E1B4B)
                        : AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Icon(
                    ikon,
                    size: 40,
                    color: context.isDark
                        ? const Color(0xFFA5B4FC)
                        : AppColors.accent,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  baslik,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    height: 1.25,
                    color: context.kcText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  metin,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: context.kcSub,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: 220,
                  child: NotButonu(etiket: dugme, onPressed: onTap),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Yüklenirken kart biçiminde yer tutucu (hafif nabız).
class _Iskelet extends StatefulWidget {
  const _Iskelet();

  @override
  State<_Iskelet> createState() => _IskeletState();
}

class _IskeletState extends State<_Iskelet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renk = context.kcSurf2.withValues(alpha: context.isDark ? 1 : 0.9);
    Widget kutu(double w, double h, [double r = 6]) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: renk,
        borderRadius: BorderRadius.circular(r),
      ),
    );
    return FadeTransition(
      opacity: Tween(begin: 0.55, end: 1.0).animate(_c),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            kutu(84, 112, 12),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  kutu(double.infinity, 14),
                  const SizedBox(height: 8),
                  kutu(140, 14),
                  const SizedBox(height: 10),
                  kutu(100, 11),
                  const SizedBox(height: 26),
                  kutu(70, 20, 8),
                  const SizedBox(height: 10),
                  kutu(120, 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kimliği bilinen bir notu açar (bildirim, bağlantı, istek kartı).
Future<void> notuKimliktenAc(NavigatorState? nav, String notId) async {
  if (nav == null || notId.isEmpty) return;
  await nav.push(
    MaterialPageRoute(builder: (_) => NotDetayEkrani(notId: notId)),
  );
}
