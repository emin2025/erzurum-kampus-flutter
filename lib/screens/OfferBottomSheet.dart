import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/ilan_kurallari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// "Teklif Ver" penceresi.
///
/// İlan fiyatından hesaplanan hazır tekliflerden biri seçilir ya da alana
/// istenen tutar yazılır. Teklif gönderilmez: sohbetin yazma alanına hazır bir
/// cümle olarak konur, kullanıcı isterse düzenleyip gönderir.
class OfferBottomSheet extends StatefulWidget {
  const OfferBottomSheet({
    super.key,
    required this.fiyat,
    required this.onOfferSelected,
  });

  /// İlanın fiyatı (tam TL); yoksa yalnızca tutar alanı gösterilir.
  final int? fiyat;
  final void Function(String mesaj) onOfferSelected;

  static Future<void> show({
    required BuildContext context,
    required String? fiyatStr,
    required void Function(String mesaj) onOfferSelected,
  }) {
    // Fiyat "1500", "1.500", "1.500 ₺" ya da "250.50" biçiminde kayıtlı
    // olabilir. (Eskiden "1.500" 1,5 ₺ sanılıyor, teklifler ona göre
    // hesaplanıyordu.)
    final fiyat = IlanKurallari.kayitliFiyatiOku(fiyatStr);
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OfferBottomSheet(
        fiyat: (fiyat ?? 0) > 0 ? fiyat : null,
        onOfferSelected: onOfferSelected,
      ),
    );
  }

  @override
  State<OfferBottomSheet> createState() => _OfferBottomSheetState();
}

/// Hazır tekliflerin ve cümlenin hesabı.
abstract final class TeklifHesabi {
  static const _oranlar = [5, 10, 15, 20, 25, 30];

  /// (indirim yüzdesi, tutar) — yuvarlak rakamlara çekilir; fiyatla ya da
  /// birbiriyle aynı çıkanlar atlanır (çok ucuz ilanlarda).
  static List<({int oran, int tutar})> hazirlar(int fiyat) {
    final sonuc = <({int oran, int tutar})>[];
    for (final oran in _oranlar) {
      final tutar = _yuvarla(fiyat * (100 - oran) / 100);
      if (tutar <= 0 || tutar >= fiyat) continue;
      if (sonuc.any((t) => t.tutar == tutar)) continue;
      sonuc.add((oran: oran, tutar: tutar));
    }
    return sonuc;
  }

  static int _yuvarla(double x) {
    final adim = switch (x) {
      < 100 => 1,
      < 1000 => 5,
      < 10000 => 10,
      < 100000 => 50,
      _ => 500,
    };
    return (x / adim).round() * adim;
  }

  static String yaz(int tutar) => '${BinlikAyiriciFormatter.bicimle('$tutar')} ₺';

  static String cumle(int tutar) =>
      'Merhaba, ilanın için ${yaz(tutar)} teklif ediyorum. Ne dersin?';
}

class _OfferBottomSheetState extends State<OfferBottomSheet> {
  final _tutar = TextEditingController();
  String? _hata;

  @override
  void dispose() {
    _tutar.dispose();
    super.dispose();
  }

  void _sec(int tutar) {
    HapticFeedback.selectionClick();
    Navigator.pop(context);
    widget.onOfferSelected(TeklifHesabi.cumle(tutar));
  }

  void _gonder() {
    final tutar = IlanKurallari.fiyatSayi(_tutar.text);
    if (tutar == null || tutar < IlanKurallari.fiyatEnAz) {
      setState(() => _hata = 'Teklif etmek istediğin tutarı yazar mısın?');
      return;
    }
    if (tutar > IlanKurallari.fiyatEnFazla) {
      setState(() => _hata = 'Tutar en fazla 1.000.000 ₺ olabilir.');
      return;
    }
    _sec(tutar);
  }

  @override
  Widget build(BuildContext context) {
    final fiyat = widget.fiyat;
    final hazirlar = fiyat == null
        ? const <({int oran, int tutar})>[]
        : TeklifHesabi.hazirlar(fiyat);

    return Container(
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.kcBord,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.kcVurguZemin,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.local_offer_outlined,
                        color: context.kcVurgu, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Teklif Ver',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: context.kcText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          fiyat == null
                              ? 'İlanda fiyat belirtilmemiş'
                              : 'İlan fiyatı ${TeklifHesabi.yaz(fiyat)}',
                          style: TextStyle(fontSize: 13, color: context.kcSub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (hazirlar.isNotEmpty) ...[
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (_, sinir) {
                    const bosluk = 10.0;
                    final en = (sinir.maxWidth - bosluk * 2) / 3;
                    return Wrap(
                      spacing: bosluk,
                      runSpacing: bosluk,
                      children: [
                        for (final t in hazirlar)
                          _HazirTeklif(
                            en: en,
                            oran: t.oran,
                            tutar: t.tutar,
                            onTap: () => _sec(t.tutar),
                          ),
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: 20),
              Text(
                hazirlar.isEmpty ? 'Teklifin' : 'Ya da kendi teklifini yaz',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: context.kcText,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tutar,
                      autofocus: hazirlar.isEmpty,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: const [BinlikAyiriciFormatter()],
                      onChanged: (_) {
                        if (_hata != null) setState(() => _hata = null);
                      },
                      onSubmitted: (_) => _gonder(),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: context.kcText,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Tutar',
                        hintStyle: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: context.kcMuted,
                        ),
                        suffixText: '₺',
                        suffixStyle: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: context.kcSub,
                        ),
                        errorText: _hata,
                        errorMaxLines: 2,
                        fillColor: context.kcAlan,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _gonder,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      backgroundColor: const Color(0xFF4F46E5),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Sohbete Yaz',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: context.kcMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Teklifin sohbete hazır bir mesaj olarak yazılır; '
                      'göndermeden önce değiştirebilirsin.',
                      style: TextStyle(fontSize: 12, height: 1.4, color: context.kcSub),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HazirTeklif extends StatelessWidget {
  const _HazirTeklif({
    required this.en,
    required this.oran,
    required this.tutar,
    required this.onTap,
  });

  final double en;
  final int oran;
  final int tutar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: en,
      child: Material(
        color: context.kcVurguZemin,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    TeklifHesabi.yaz(tutar),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: context.isDark ? Colors.white : const Color(0xFF3730A3),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '%$oran indirim',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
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
