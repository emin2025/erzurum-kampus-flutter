import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

import '../not_yukleyici.dart';
import 'not_ortak.dart';

/// Not bilgilerinin alanları (paylaşırken ve düzenlerken aynı). Herhangi bir
/// alan değişince dinleyenlere haber verir (kaydedilmemiş değişiklik uyarısı).
class NotBilgileri extends ChangeNotifier {
  NotBilgileri({
    String baslik = '',
    String ders = '',
    String bolum = '',
    String universite = '',
    String aciklama = '',
    String donem = '',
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
       _donem = donem,
       _etiketler = [...etiketler] {
    for (final c in _alanlar) {
      c.addListener(notifyListeners);
    }
  }

  final TextEditingController baslik;
  final TextEditingController ders;
  final TextEditingController bolum;
  final TextEditingController universite;
  final TextEditingController aciklama;
  final TextEditingController fiyat;

  /// Henüz listeye eklenmemiş, yazılmakta olan etiket.
  final etiketYazisi = TextEditingController();

  String _donem;
  final List<String> _etiketler;

  List<TextEditingController> get _alanlar => [
    baslik,
    ders,
    bolum,
    universite,
    aciklama,
    fiyat,
  ];

  String get donem => _donem;
  set donem(String v) {
    if (v == _donem) return;
    _donem = v;
    notifyListeners();
  }

  List<String> get etiketler => List.unmodifiable(_etiketler);
  bool get etiketDolu => _etiketler.length >= NotKurallari.enFazlaEtiket;

  void etiketEkle(String ham) {
    final temiz = Turkce.sadelestir(
      ham.replaceAll('#', '').replaceAll(',', ' '),
    );
    etiketYazisi.clear();
    if (temiz.isEmpty || etiketDolu) return;
    final kisa = temiz.length > 24 ? temiz.substring(0, 24).trim() : temiz;
    final kucuk = Turkce.kucuk(kisa);
    if (_etiketler.any((e) => Turkce.kucuk(e) == kucuk)) return;
    _etiketler.add(kisa);
    notifyListeners();
  }

  void etiketSil(String etiket) {
    if (_etiketler.remove(etiket)) notifyListeners();
  }

  /// Kaydetmeden önce: yazılıp eklenmeyi unutulan etiket kaybolmasın.
  void etiketiTamamla() {
    if (etiketYazisi.text.trim().isNotEmpty) etiketEkle(etiketYazisi.text);
  }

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

  @override
  void dispose() {
    for (final c in [..._alanlar, etiketYazisi]) {
      c.dispose();
    }
    super.dispose();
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
  NotBilgileri get _b => widget.bilgi;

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
            DropdownMenuItem(
              value: '',
              child: Text(
                'Belirtmek istemiyorum',
                style: TextStyle(color: context.kcSub),
              ),
            ),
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
          ).copyWith(alignLabelWithHint: true),
        ),
        const SizedBox(height: 6),
        ListenableBuilder(
          listenable: _b,
          builder: (context, _) => _etiketAlani(context),
        ),
      ],
    );
  }

  Widget _etiketAlani(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _b.etiketYazisi,
        enabled: !_b.etiketDolu,
        textInputAction: TextInputAction.done,
        onSubmitted: _b.etiketEkle,
        onChanged: (v) {
          if (v.endsWith(',')) _b.etiketEkle(v);
        },
        decoration:
            notAlanSusu(
              context,
              etiket: 'Etiketler (isteğe bağlı)',
              ipucu: 'Örn. vize, formül',
              ikon: Icons.tag_rounded,
            ).copyWith(
              helperText: _b.etiketDolu
                  ? 'En fazla ${NotKurallari.enFazlaEtiket} etiket ekleyebilirsin.'
                  : 'Aramada bulunmanı kolaylaştırır. Yazıp + ile ekle.',
              helperMaxLines: 2,
              suffixIcon: IconButton(
                tooltip: 'Ekle',
                icon: Icon(Icons.add_circle_rounded, color: context.kcVurgu),
                onPressed: _b.etiketDolu
                    ? null
                    : () => _b.etiketEkle(_b.etiketYazisi.text),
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
                  color: context.kcVurgu,
                ),
                backgroundColor: context.kcVurguZemin,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                deleteIconColor: context.kcSub,
                deleteButtonTooltipMessage: 'Etiketi kaldır',
                onDeleted: () => _b.etiketSil(e),
              ),
          ],
        ),
      ],
    ],
  );
}

/// Fiyat alanı: "₺" son ekli, binlik ayraçlı.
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
      decoration: notAlanSusu(context, etiket: 'Fiyat', sonEk: '₺').copyWith(
        helperText:
            '${NotBicim.fiyat(NotKurallari.enAzFiyat)} – '
            '${NotBicim.fiyat(NotKurallari.enFazlaFiyat)} arası. Ödemeyi alıcıyla aranızda yaparsınız.',
        helperMaxLines: 2,
      ),
      validator: (_) => NotBilgileri.fiyatHatasi(bilgi.fiyatDegeri),
    );
  }
}
