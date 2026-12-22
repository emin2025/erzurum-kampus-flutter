import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestFeedScreen.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestScreen.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:flutter/material.dart';

import '../bilesenler/not_karti.dart';
import '../ders_notu.dart';
import '../not_akisi.dart';
import '../not_servisi.dart';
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
  StreamSubscription<List<EngelKaydi>>? _engeller;

  String? get _uid => NotServisi.instance.uid;

  @override
  void initState() {
    super.initState();
    _akis.yenile();
    _kaydirma.addListener(_kaydirildi);
    final u = _uid;
    if (u != null) {
      // Engellenen kişinin notları listede görünmez.
      _engeller = EngellemeServisi.kayitlar(u, db: NotServisi.instance.db)
          .listen(
            (l) => _akis.gizliSahipler = {for (final k in l) k.uid},
            onError: (Object e) => debugPrint('Engellenenler okunamadı: $e'),
          );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NotlarTanitimi.gerekirseGoster(context);
    });
  }

  @override
  void dispose() {
    _gecikme?.cancel();
    _engeller?.cancel();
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

  /// Aşağı çekip yenileme: eldeki notlar ekranda kalır, yenileri gelince
  /// yerlerine geçer. Yenilenemezse sebebi söylenir.
  Future<void> _tazele() async {
    await _akis.yenile(sessiz: true);
    if (!mounted || _akis.hata == null || _akis.notlar.isEmpty) return;
    KampusToast.uyari(
      'Notlar yenilenemedi',
      mesaj: DostcaHata.metin(_akis.hata),
      context: context,
    );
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
          onRefresh: _tazele,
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
      return const IskeletListesi(
        satir: _NotIskeleti(),
        dolgu: EdgeInsets.only(top: 8),
      );
    }

    if (notlar.isEmpty) {
      // Gelen sayfanın bütün notları engellenen kişilerinse sıradaki istenir.
      if (a.hata == null && !a.bitti) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            _ListeSonu(akis: a),
          ],
        );
      }
      return KampusDurumSayfasi(
        child: Padding(
          // Alttaki "Not paylaş" düğmesinin payı
          padding: const EdgeInsets.only(bottom: 72),
          child: _bosluk(a),
        ),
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
          return _IstekKarti(istekAc: _istekAc, istekleriGor: _istekleriGor);
        }
        final j = i - ekstra;
        if (j == notlar.length) return _ListeSonu(akis: a);
        return NotKarti(
          key: ValueKey(notlar[j].id),
          not: notlar[j],
          benimUid: _uid,
          onTap: () => _notuAc(notlar[j]),
        );
      },
    );
  }

  Widget _bosluk(NotAkisi a) {
    if (a.hata != null) {
      return KampusDurum.hata(
        hata: a.hata,
        baslik: 'Notlar yüklenemedi',
        tekrar: a.tekrarDene,
      );
    }
    if (a.aramaVar || a.filtre != NotFiltresi.hepsi) {
      return KampusDurum(
        ikon: Icons.manage_search_rounded,
        baslik: a.aramaVar
            ? '"${a.arama.trim()}" için not bulamadık'
            : 'Bu filtrede not yok',
        mesaj:
            'Bir not isteği aç; notu olan biri paylaştığında sana haber verelim.',
        aksiyonEtiketi: 'İstek aç',
        aksiyonIkonu: Icons.campaign_rounded,
        aksiyon: _istekAc,
        ikincilEtiket: 'Bütün notları göster',
        ikincil: () {
          _aramayiTemizle();
          a.filtrele(NotFiltresi.hepsi);
        },
      );
    }
    return KampusDurum(
      ikon: Icons.auto_stories_rounded,
      baslik: 'İlk notu sen paylaş',
      mesaj:
          'Kampüste henüz paylaşılan not yok. Elindeki notları paylaş, '
          'arkadaşlarının işine yarasın.',
      aksiyonEtiketi: 'Not paylaş',
      aksiyonIkonu: Icons.add_rounded,
      aksiyon: _paylas,
      ikincilEtiket: 'Not isteklerine bak',
      ikincil: _istekleriGor,
    );
  }

  void _istekleriGor() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const NoteRequestFeedScreen()),
  );

  void _istekAc() {
    if (!_girisVar()) return;
    // Aranan ders istek formuna hazır gelir.
    final aranan = _akis.arama.trim();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NoteRequestScreen(ders: aranan)),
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
        color: context.kcVurguZemin,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(ikon, size: 19, color: context.kcVurgu),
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
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
      child: Column(
        children: [
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                fillColor: context.kcAlan,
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
            // Büyük yazı boyutunda çipler taşmak yerine yana kayar.
            builder: (context, _) => SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 16, right: 8),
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
            color: secili ? null : context.kcAlan,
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

/// Listenin başındaki "Aradığın not yok mu?" kartı.
class _IstekKarti extends StatelessWidget {
  const _IstekKarti({required this.istekAc, required this.istekleriGor});
  final VoidCallback istekAc;
  final VoidCallback istekleriGor;

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    final sekil = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const yazi = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: koyu ? const Color(0xFF1A1838) : AppColors.accentSoft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.accent.withValues(alpha: koyu ? 0.25 : 0.14),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: koyu
                        ? AppColors.accent.withValues(alpha: 0.25)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.campaign_rounded,
                    size: 21,
                    color: context.kcVurgu,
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
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: context.kcText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'İstek aç, notu olan sana ulaşsın.',
                        style: TextStyle(fontSize: 12.5, color: context.kcSub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: istekleriGor,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.kcVurgu,
                      backgroundColor: koyu ? null : Colors.white,
                      side: BorderSide(
                        color: AppColors.accent.withValues(alpha: 0.3),
                      ),
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: sekil,
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('İstekleri gör', style: yazi),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: istekAc,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF4F46E5),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: sekil,
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('İstek aç', style: yazi),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Listenin sonu: ekrana girince sıradaki sayfayı kendisi ister. Kaydırmaya
/// bağlı kalsaydı, arama sonucu ekranı doldurmadığında gösterge hiç bitmezdi.
class _ListeSonu extends StatefulWidget {
  const _ListeSonu({required this.akis});
  final NotAkisi akis;

  @override
  State<_ListeSonu> createState() => _ListeSonuState();
}

class _ListeSonuState extends State<_ListeSonu> {
  @override
  void initState() {
    super.initState();
    _iste();
  }

  @override
  void didUpdateWidget(_ListeSonu eski) {
    super.didUpdateWidget(eski);
    _iste();
  }

  void _iste() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.akis.dahaFazla();
    });
  }

  @override
  Widget build(BuildContext context) {
    final akis = widget.akis;
    if (akis.hata != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: TextButton.icon(
            onPressed: akis.tekrarDene,
            style: TextButton.styleFrom(
              foregroundColor: context.kcVurgu,
              minimumSize: const Size(0, 44),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 19),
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

/// Yüklenirken not kartı biçiminde yer tutucu.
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
              SizedBox(height: 2),
              IskeletKutu(en: double.infinity, boy: 14),
              SizedBox(height: 8),
              IskeletKutu(en: 130, boy: 14),
              SizedBox(height: 10),
              IskeletKutu(en: 96, boy: 11),
              SizedBox(height: 18),
              IskeletKutu(en: 72, boy: 20, yaricap: 8),
              SizedBox(height: 9),
              IskeletKutu(en: 116, boy: 11),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Kimliği bilinen bir notu açar (bildirim, bağlantı, istek kartı).
Future<void> notuKimliktenAc(NavigatorState? nav, String notId) async {
  if (nav == null || notId.isEmpty) return;
  await nav.push(
    MaterialPageRoute(builder: (_) => NotDetayEkrani(notId: notId)),
  );
}
