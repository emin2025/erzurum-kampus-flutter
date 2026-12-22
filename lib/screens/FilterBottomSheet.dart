import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Akıştaki "Filtrele" penceresi.
///
/// Seçimler bir taslakta tutulur; "İlanları Göster"e basılınca uygulanır,
/// pencere aşağı çekilip kapatılırsa hiçbir şey değişmez. Seçenekler açık
/// sekmenin türüne göre [AppCategories]'ten gelir.
class FilterBottomSheet extends StatefulWidget {
  const FilterBottomSheet({
    super.key,
    required this.paylasimTuru,
    required this.currentFilter,
    required this.onApply,
  });

  final String paylasimTuru;
  final FilterOptions currentFilter;
  final ValueChanged<FilterOptions> onApply;

  static Future<void> show({
    required BuildContext context,
    required String paylasimTuru,
    required FilterOptions currentFilter,
    required ValueChanged<FilterOptions> onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => FilterBottomSheet(
        paylasimTuru: paylasimTuru,
        currentFilter: currentFilter,
        onApply: onApply,
      ),
    );
  }

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late final FilterOptions _taslak = widget.currentFilter.clone();
  late final TextEditingController _kelime =
      TextEditingController(text: _taslak.etiket ?? '');

  @override
  void dispose() {
    _kelime.dispose();
    super.dispose();
  }

  Map<String, List<String>> get _kategoriler =>
      FilterData.kategorilerForTur(widget.paylasimTuru);

  /// Seçili kategorinin alt başlıkları ("Belirtilmedi" tek başına bir seçenek
  /// değildir).
  List<String> get _altKategoriler => [
        for (final alt in _kategoriler[_taslak.kategori] ?? const <String>[])
          if (alt != 'Belirtilmedi') alt,
      ];

  void _sec(VoidCallback degisiklik) {
    HapticFeedback.selectionClick();
    setState(degisiklik);
  }

  void _temizle() {
    _kelime.clear();
    _sec(_taslak.reset);
  }

  void _uygula() {
    FocusScope.of(context).unfocus();
    widget.onApply(_taslak);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Klavye açılınca pencere onun üstünde kalsın; kelime alanı ve buton
      // eskiden klavyenin altında kayboluyordu.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.86,
        minChildSize: 0.5,
        maxChildSize: 0.96,
        expand: false,
        builder: (_, kaydirma) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: context.kcBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.kcBord,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              _baslik(),
              Expanded(
                child: ListView(
                  controller: kaydirma,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  children: [
                    _Bolum(
                      baslik: 'Kelime Ara',
                      ikon: Icons.search_rounded,
                      renk: const Color(0xFF8B5CF6),
                      child: _kelimeAlani(),
                    ),
                    _Bolum(
                      baslik: 'Kategori',
                      ikon: Icons.category_rounded,
                      renk: const Color(0xFFF59E0B),
                      child: _KategoriCipleri(
                        secenekler: _kategoriler.keys.toList(),
                        secili: _taslak.kategori,
                        onSec: (v) => _sec(() {
                          _taslak
                            ..kategori = v
                            ..altKategori = null;
                        }),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: const Cubic(0.25, 1, 0.5, 1),
                      alignment: Alignment.topCenter,
                      child: _altKategoriler.isEmpty
                          ? const SizedBox(width: double.infinity)
                          : _Bolum(
                              baslik: 'Alt Kategori',
                              ikon: Icons.subdirectory_arrow_right_rounded,
                              renk: const Color(0xFF10B981),
                              child: _SadeCipler(
                                secenekler: _altKategoriler,
                                secili: _taslak.altKategori,
                                onSec: (v) => _sec(() => _taslak.altKategori = v),
                              ),
                            ),
                    ),
                    if (widget.paylasimTuru == PostType.ikinciEl)
                      _Bolum(
                        baslik: 'Eşya Durumu',
                        ikon: Icons.verified_outlined,
                        renk: const Color(0xFFEC4899),
                        child: _DurumSecici(
                          secili: _taslak.esyaDurumu,
                          onSec: (v) => _sec(() => _taslak.esyaDurumu = v),
                        ),
                      ),
                    _Bolum(
                      baslik: 'Üniversite',
                      ikon: Icons.school_rounded,
                      renk: const Color(0xFF6366F1),
                      child: _IkiliSecici(
                        secenekler: FilterData.universiteler,
                        secili: _taslak.universite,
                        etiket: (u) => u.contains('Teknik') ? 'ETÜ' : 'Atatürk Üni.',
                        onSec: (v) => _sec(() => _taslak.universite = v),
                      ),
                    ),
                    _Bolum(
                      baslik: 'Hedef Kitle',
                      ikon: Icons.group_rounded,
                      renk: const Color(0xFF14B8A6),
                      child: _IkiliSecici(
                        secenekler: FilterData.hedefKitleler,
                        secili: _taslak.hedefKitle,
                        onSec: (v) => _sec(() => _taslak.hedefKitle = v),
                      ),
                    ),
                  ],
                ),
              ),
              _altButon(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _baslik() {
    final sayi = _taslak.activeCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.tune_rounded, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filtrele',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: context.kcText,
                  ),
                ),
                Text(
                  sayi == 0 ? 'Tüm ilanlar gösteriliyor' : '$sayi filtre seçili',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: sayi > 0 ? FontWeight.w700 : FontWeight.w500,
                    color: sayi > 0 ? context.kcVurgu : context.kcSub,
                  ),
                ),
              ],
            ),
          ),
          if (sayi > 0)
            TextButton(
              onPressed: _temizle,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: context.kcVurgu,
              ),
              child: const Text(
                'Temizle',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kelimeAlani() {
    return TextField(
      controller: _kelime,
      onChanged: (v) => setState(() => _taslak.etiket = v.trim()),
      onSubmitted: (_) => _uygula(),
      textInputAction: TextInputAction.search,
      inputFormatters: [LengthLimitingTextInputFormatter(40)],
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: context.kcText,
      ),
      decoration: InputDecoration(
        hintText: 'Örn. samsung, laptop, mont',
        hintStyle: TextStyle(fontSize: 14, color: context.kcMuted),
        fillColor: context.kcAlan,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        suffixIcon: _kelime.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Sil',
                icon: Icon(Icons.close_rounded, size: 18, color: context.kcSub),
                onPressed: () {
                  _kelime.clear();
                  setState(() => _taslak.etiket = null);
                },
              ),
      ),
    );
  }

  Widget _altButon() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: context.kcSurf,
        border: Border(top: BorderSide(color: context.kcBord)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _uygula,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text(
              'İlanları Göster',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
    );
  }
}

/// Filtrede aranan kelime ilanda geçiyor mu? Etiketlere, açıklamaya ve
/// kategorilere bakılır; büyük/küçük harf ve Türkçe karakter fark etmez
/// ("MONT", "mont"; "kulaklik", "kulaklık"). Birden çok kelime yazılırsa
/// hepsi aranır.
bool ilandaKelimeGeciyor(
  String aranan, {
  required Iterable<String> etiketler,
  String? aciklama,
  String? kategori,
  String? altKategori,
}) {
  final kelimeler = Turkce.aramaAnahtari(aranan)
      .split(' ')
      .where((k) => k.isNotEmpty)
      .toList();
  if (kelimeler.isEmpty) return true;
  final metin = Turkce.aramaAnahtari(
    [...etiketler, aciklama ?? '', kategori ?? '', altKategori ?? ''].join(' '),
  );
  return kelimeler.every(metin.contains);
}

// ═════════════════════════════════════════════════════════════════════════════
//  Parçalar
// ═════════════════════════════════════════════════════════════════════════════

class _Bolum extends StatelessWidget {
  const _Bolum({
    required this.baslik,
    required this.ikon,
    required this.renk,
    required this.child,
  });

  final String baslik;
  final IconData ikon;
  final Color renk;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.kcBord.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: renk.withValues(alpha: context.isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(ikon, size: 16, color: renk),
              ),
              const SizedBox(width: 10),
              Text(
                baslik,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.kcText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Yan yana iki seçenek; seçiliye tekrar dokununca seçim kalkar.
class _IkiliSecici extends StatelessWidget {
  const _IkiliSecici({
    required this.secenekler,
    required this.secili,
    required this.onSec,
    this.etiket,
  });

  final List<String> secenekler;
  final String? secili;
  final ValueChanged<String?> onSec;
  final String Function(String)? etiket;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, secenek) in secenekler.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _Cip(
              etiket: etiket?.call(secenek) ?? secenek,
              secili: secenek == secili,
              renk: AppColors.accent,
              ortala: true,
              onTap: () => onSec(secenek == secili ? null : secenek),
            ),
          ),
        ],
      ],
    );
  }
}

class _KategoriCipleri extends StatelessWidget {
  const _KategoriCipleri({
    required this.secenekler,
    required this.secili,
    required this.onSec,
  });

  final List<String> secenekler;
  final String? secili;
  final ValueChanged<String?> onSec;

  static const _gorunum = <String, (IconData, Color)>{
    'Elektronik': (Icons.devices_rounded, Color(0xFF6366F1)),
    'Kitap / Kırtasiye': (Icons.menu_book_rounded, Color(0xFFD97706)),
    'Giyim / Aksesuar': (Icons.checkroom_rounded, Color(0xFFDB2777)),
    'Kimlik / Kart': (Icons.credit_card_rounded, Color(0xFF0D9488)),
    'Spor / Outdoor': (Icons.sports_basketball_rounded, Color(0xFF16A34A)),
    'Ev / Yaşam': (Icons.home_rounded, Color(0xFF7C3AED)),
    'Araç / Gereç': (Icons.build_rounded, Color(0xFF64748B)),
    'Anahtar / Kilit': (Icons.key_rounded, Color(0xFFDC2626)),
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final secenek in secenekler)
          _Cip(
            etiket: secenek,
            ikon: _gorunum[secenek]?.$1 ?? Icons.more_horiz_rounded,
            renk: _gorunum[secenek]?.$2 ?? const Color(0xFF64748B),
            secili: secenek == secili,
            onTap: () => onSec(secenek == secili ? null : secenek),
          ),
      ],
    );
  }
}

class _SadeCipler extends StatelessWidget {
  const _SadeCipler({
    required this.secenekler,
    required this.secili,
    required this.onSec,
  });

  final List<String> secenekler;
  final String? secili;
  final ValueChanged<String?> onSec;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final secenek in secenekler)
          _Cip(
            etiket: secenek,
            renk: const Color(0xFF059669),
            secili: secenek == secili,
            onTap: () => onSec(secenek == secili ? null : secenek),
          ),
      ],
    );
  }
}

class _DurumSecici extends StatelessWidget {
  const _DurumSecici({required this.secili, required this.onSec});

  final String? secili;
  final ValueChanged<String?> onSec;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, durum) in EsyaDurumu.values.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _DurumKutusu(
              durum: durum,
              secili: secili == durum.deger,
              onTap: () => onSec(secili == durum.deger ? null : durum.deger),
            ),
          ),
        ],
      ],
    );
  }
}

class _DurumKutusu extends StatelessWidget {
  const _DurumKutusu({
    required this.durum,
    required this.secili,
    required this.onTap,
  });

  final EsyaDurumu durum;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: secili,
      child: Material(
        color: secili ? durum.renk : context.kcAlan,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Column(
              children: [
                Icon(durum.ikon, size: 21, color: secili ? Colors.white : durum.renk),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    durum.deger,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secili ? Colors.white : context.kcSub,
                    ),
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

class _Cip extends StatelessWidget {
  const _Cip({
    required this.etiket,
    required this.secili,
    required this.renk,
    required this.onTap,
    this.ikon,
    this.ortala = false,
  });

  final String etiket;
  final bool secili;
  final Color renk;
  final VoidCallback onTap;
  final IconData? ikon;
  final bool ortala;

  @override
  Widget build(BuildContext context) {
    final yazi = secili ? Colors.white : context.kcText;
    return Semantics(
      button: true,
      selected: secili,
      child: Material(
        color: secili ? renk : context.kcAlan,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Row(
              mainAxisSize: ortala ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (ikon != null) ...[
                  Icon(ikon, size: 16, color: secili ? Colors.white : renk),
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Text(
                    etiket,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: yazi,
                    ),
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
