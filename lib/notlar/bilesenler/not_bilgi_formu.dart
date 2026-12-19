import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

import '../not_yukleyici.dart';
import 'not_ortak.dart';

/// Not bilgilerinin alanları (paylaşırken ve düzenlerken aynı).
class NotBilgileri {
  NotBilgileri({
    String baslik = '',
    String ders = '',
    String bolum = '',
    String universite = '',
    String aciklama = '',
    this.donem = '',
    List<String> etiketler = const [],
    double? fiyat,
  }) : baslik = TextEditingController(text: baslik),
       ders = TextEditingController(text: ders),
       bolum = TextEditingController(text: bolum),
       universite = TextEditingController(text: universite),
       aciklama = TextEditingController(text: aciklama),
       fiyat = TextEditingController(
         text: fiyat == null
             ? ''
             : BinlikAyiriciFormatter.bicimle('${fiyat.round()}'),
       ),
       etiketler = [...etiketler];

  final TextEditingController baslik;
  final TextEditingController ders;
  final TextEditingController bolum;
  final TextEditingController universite;
  final TextEditingController aciklama;
  final TextEditingController fiyat;
  String donem;
  final List<String> etiketler;

  static const donemler = [
    'Hazırlık',
    '1. Dönem',
    '2. Dönem',
    '3. Dönem',
    '4. Dönem',
    '5. Dönem',
    '6. Dönem',
    '7. Dönem',
    '8. Dönem',
    'Yüksek Lisans',
    'Doktora',
  ];

  double? get fiyatDegeri {
    final rakam = fiyat.text.replaceAll(RegExp(r'[^0-9]'), '');
    return rakam.isEmpty ? null : double.tryParse(rakam);
  }

  static String? fiyatHatasi(double? f) {
    if (f == null) return 'Fiyat gir';
    if (f < NotKurallari.enAzFiyat || f > NotKurallari.enFazlaFiyat) {
      return '${NotBicim.fiyat(NotKurallari.enAzFiyat)} ile '
          '${NotBicim.fiyat(NotKurallari.enFazlaFiyat)} arasında olmalı';
    }
    return null;
  }

  void dispose() {
    for (final c in [baslik, ders, bolum, universite, aciklama, fiyat]) {
      c.dispose();
    }
  }
}

/// Başlık, ders, bölüm, üniversite, dönem, açıklama, etiketler.
class NotBilgiFormu extends StatefulWidget {
  const NotBilgiFormu({super.key, required this.bilgi});
  final NotBilgileri bilgi;

  @override
  State<NotBilgiFormu> createState() => _NotBilgiFormuState();
}

class _NotBilgiFormuState extends State<NotBilgiFormu> {
  final _etiket = TextEditingController();

  NotBilgileri get _b => widget.bilgi;

  @override
  void dispose() {
    _etiket.dispose();
    super.dispose();
  }

  void _etiketEkle(String ham) {
    final temiz = ham.replaceAll('#', '').replaceAll(',', ' ').trim();
    if (temiz.isEmpty) return;
    final kisa = temiz.length > 24 ? temiz.substring(0, 24).trim() : temiz;
    final var_ = _b.etiketler.any((e) => e.toLowerCase() == kisa.toLowerCase());
    setState(() {
      if (!var_ && _b.etiketler.length < NotKurallari.enFazlaEtiket) {
        _b.etiketler.add(kisa);
      }
      _etiket.clear();
    });
  }

  String? _zorunlu(
    String? v, {
    required int enAz,
    required int enFazla,
    required String ad,
  }) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return '$ad gerekli';
    if (t.length < enAz) return 'En az $enAz karakter olmalı';
    if (t.length > enFazla) return 'En fazla $enFazla karakter olabilir';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const bosluk = SizedBox(height: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _b.baslik,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: notAlanSusu(
            context,
            etiket: 'Başlık',
            ipucu: 'Örn. Fizik I vize konu özeti',
            ikon: Icons.title_rounded,
            sayac: '',
          ),
          validator: (v) => _zorunlu(v, enAz: 5, enFazla: 80, ad: 'Başlık'),
        ),
        bosluk,
        TextFormField(
          controller: _b.ders,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: notAlanSusu(
            context,
            etiket: 'Ders',
            ipucu: 'Örn. Fizik I',
            ikon: Icons.class_rounded,
            sayac: '',
          ),
          validator: (v) => _zorunlu(v, enAz: 2, enFazla: 60, ad: 'Ders adı'),
        ),
        bosluk,
        TextFormField(
          controller: _b.bolum,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: notAlanSusu(
            context,
            etiket: 'Bölüm (isteğe bağlı)',
            ikon: Icons.school_rounded,
            sayac: '',
          ),
        ),
        bosluk,
        TextFormField(
          controller: _b.universite,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: notAlanSusu(
            context,
            etiket: 'Üniversite (isteğe bağlı)',
            ikon: Icons.account_balance_rounded,
            sayac: '',
          ),
        ),
        bosluk,
        DropdownButtonFormField<String>(
          initialValue: NotBilgileri.donemler.contains(_b.donem)
              ? _b.donem
              : null,
          isExpanded: true,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: context.kcSurf,
          decoration: notAlanSusu(
            context,
            etiket: 'Dönem (isteğe bağlı)',
            ikon: Icons.event_note_rounded,
          ),
          items: [
            for (final d in NotBilgileri.donemler)
              DropdownMenuItem(value: d, child: Text(d)),
          ],
          onChanged: (v) => _b.donem = v ?? '',
        ),
        bosluk,
        TextFormField(
          controller: _b.aciklama,
          maxLength: 1000,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: notAlanSusu(
            context,
            etiket: 'Açıklama (isteğe bağlı)',
            ipucu:
                'Hangi konuları kapsıyor, hangi hocanın dersi, neye göre hazırlandı…',
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _etiket,
          enabled: _b.etiketler.length < NotKurallari.enFazlaEtiket,
          textInputAction: TextInputAction.done,
          onSubmitted: _etiketEkle,
          onChanged: (v) {
            if (v.endsWith(',')) _etiketEkle(v);
          },
          decoration:
              notAlanSusu(
                context,
                etiket: 'Etiketler (isteğe bağlı)',
                ipucu: 'Örn. vize, formül — yazıp Enter\'a bas',
                ikon: Icons.tag_rounded,
              ).copyWith(
                helperText:
                    'En fazla ${NotKurallari.enFazlaEtiket} etiket. Aramada bulunmanı kolaylaştırır.',
                suffixIcon: IconButton(
                  tooltip: 'Ekle',
                  icon: const Icon(
                    Icons.add_circle_rounded,
                    color: AppColors.accent,
                  ),
                  onPressed: () => _etiketEkle(_etiket.text),
                ),
              ),
        ),
        if (_b.etiketler.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _b.etiketler)
                InputChip(
                  label: Text('#$e'),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: context.isDark
                        ? const Color(0xFFA5B4FC)
                        : AppColors.accent,
                  ),
                  backgroundColor: context.isDark
                      ? const Color(0xFF1E1B4B)
                      : AppColors.accentSoft,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  deleteIconColor: context.kcSub,
                  onDeleted: () => setState(() => _b.etiketler.remove(e)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Fiyat alanı: "₺" ön ekli, binlik ayraçlı.
class NotFiyatAlani extends StatelessWidget {
  const NotFiyatAlani({super.key, required this.bilgi, this.onChanged});
  final NotBilgileri bilgi;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: bilgi.fiyat,
      keyboardType: TextInputType.number,
      inputFormatters: const [BinlikAyiriciFormatter(enFazlaHane: 4)],
      onChanged: (_) => onChanged?.call(),
      style: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: context.kcText,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      decoration: notAlanSusu(context, etiket: 'Fiyat', onEk: '₺ ').copyWith(
        helperText:
            '${NotBicim.fiyat(NotKurallari.enAzFiyat)} – '
            '${NotBicim.fiyat(NotKurallari.enFazlaFiyat)} arası. Ödeme satıcıyla aranızda yapılır.',
      ),
      validator: (_) => NotBilgileri.fiyatHatasi(bilgi.fiyatDegeri),
    );
  }
}
