import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Şikâyet penceresinin sonucu.
class SikayetVerisi {
  const SikayetVerisi(this.mainCategory, this.subCategory, this.detail);
  final String mainCategory;
  final String subCategory;
  final String detail;

  String get fullReason => detail.isNotEmpty
      ? '$mainCategory › $subCategory: $detail'
      : '$mainCategory › $subCategory';
}

typedef _Sebep = ({String label, IconData icon, List<String> subs});

/// Üç adımlı şikâyet penceresi: sebep → ayrıntı → not. İlan menüsü ile
/// profil ve sohbet (kullanıcı şikâyeti) aynı pencereyi kullanır.
class SikayetPenceresi extends StatefulWidget {
  const SikayetPenceresi({super.key, this.kullanici = false});

  /// Kullanıcı şikâyeti mi (taciz, dolandırıcılık…), ilan şikâyeti mi?
  final bool kullanici;

  static Future<SikayetVerisi?> ac(BuildContext context, {bool kullanici = false}) =>
      showDialog<SikayetVerisi>(
        context: context,
        builder: (_) => SikayetPenceresi(kullanici: kullanici),
      );

  @override
  State<SikayetPenceresi> createState() => _SikayetPenceresiState();
}

class _SikayetPenceresiState extends State<SikayetPenceresi> {
  int _adim = 0;
  _Sebep? _sebep;
  String? _ayrinti;
  final _not = TextEditingController();

  static const List<_Sebep> _kullaniciSebepleri = [
    (
      label: 'Taciz / Rahatsız Etme',
      icon: Icons.report_gmailerrorred_rounded,
      subs: ['Israrla mesaj atıyor', 'Tehdit ediyor', 'Cinsel içerikli mesaj'],
    ),
    (
      label: 'Dolandırıcılık',
      icon: Icons.gpp_bad_outlined,
      subs: ['Ön ödeme / kapora istedi', 'Para alıp iletişimi kesti', 'Sahte dekont / ödeme'],
    ),
    (
      label: 'Hakaret / Uygunsuz İçerik',
      icon: Icons.sentiment_very_dissatisfied_outlined,
      subs: ['Küfür veya hakaret', 'Nefret söylemi', 'Uygunsuz fotoğraf'],
    ),
    (
      label: 'Sahte Hesap',
      icon: Icons.person_off_outlined,
      subs: ['Başkası gibi davranıyor', 'Öğrenci değil', 'Bot / otomatik hesap'],
    ),
    (
      label: 'Spam / Reklam',
      icon: Icons.mark_email_unread_outlined,
      subs: ['İstenmeyen reklam', 'Aynı mesajı tekrar tekrar atıyor'],
    ),
    (
      label: 'Diğer',
      icon: Icons.more_horiz_rounded,
      subs: ['Yukarıdakilerden farklı bir sebep'],
    ),
  ];

  static const List<_Sebep> _ilanSebepleri = [
    (
      label: 'Spam / Reklam',
      icon: Icons.mark_email_unread_outlined,
      subs: ['Aynı ilan tekrarı', 'İzinsiz ticari reklam', 'Konu dışı içerik'],
    ),
    (
      label: 'Yanıltıcı Bilgi',
      icon: Icons.info_outline_rounded,
      subs: ['Yanlış ürün bilgisi', 'Sahte fotoğraf kullanımı', 'Fiyat yanıltması'],
    ),
    (
      label: 'Dolandırıcılık',
      icon: Icons.gpp_bad_outlined,
      subs: ['Ürün teslim edilmedi', 'Para alıp iletişim kesildi', 'Sahte / kötü ürün'],
    ),
    (
      label: 'Hakaret / Uygunsuz İçerik',
      icon: Icons.sentiment_very_dissatisfied_outlined,
      subs: ['Küfür veya hakaret', 'Nefret söylemi', 'Uygunsuz / cinsel içerik'],
    ),
    (
      label: 'Telif Hakkı İhlali',
      icon: Icons.copyright_outlined,
      subs: ['İzinsiz fotoğraf kullanımı', 'Marka ihlali', 'İçerik kopyalama'],
    ),
    (
      label: 'Diğer',
      icon: Icons.more_horiz_rounded,
      subs: ['Yukarıdakilerden farklı bir sebep'],
    ),
  ];

  @override
  void dispose() {
    _not.dispose();
    super.dispose();
  }

  void _sebepSec(_Sebep sebep) => setState(() {
        _sebep = sebep;
        // Tek ayrıntısı olan sebepte ("Diğer") boş yere bir adım daha sorma.
        if (sebep.subs.length == 1) {
          _ayrinti = sebep.subs.single;
          _adim = 2;
        } else {
          _ayrinti = null;
          _adim = 1;
        }
      });

  void _ayrintiSec(String ayrinti) => setState(() {
        _ayrinti = ayrinti;
        _adim = 2;
      });

  void _geri() => setState(() {
        _adim = _adim == 2 && _sebep!.subs.length == 1 ? 0 : _adim - 1;
      });

  void _gonder() => Navigator.pop(
        context,
        SikayetVerisi(_sebep!.label, _ayrinti!, _not.text.trim()),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Geri tuşu önce bir önceki adıma döner.
      canPop: _adim == 0,
      onPopInvokedWithResult: (kapandi, _) {
        if (!kapandi) _geri();
      },
      child: Dialog(
        backgroundColor: context.kcSurf,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _baslik(),
                const SizedBox(height: 12),
                _adimCizgisi(),
                const SizedBox(height: 16),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: const Cubic(0.25, 1, 0.5, 1),
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: KeyedSubtree(
                      key: ValueKey(_adim),
                      child: switch (_adim) {
                        0 => _sebepler(),
                        1 => _ayrintilar(),
                        _ => _sonAdim(),
                      },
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

  Widget _baslik() {
    final (String baslik, String alt) = switch (_adim) {
      0 => (
          'Sorun nedir?',
          widget.kullanici ? 'Bu kullanıcıyla ilgili' : 'Bu ilanla ilgili',
        ),
      1 => ('Biraz daha açar mısın?', _sebep!.label),
      _ => ('Eklemek istediğin var mı?', _ayrinti!),
    };
    return Row(
      children: [
        if (_adim == 0)
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.kcHataZemin,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(Icons.flag_rounded, color: context.kcHata, size: 22),
          )
        else
          IconButton(
            tooltip: 'Geri',
            onPressed: _geri,
            icon: Icon(Icons.arrow_back_rounded, color: context.kcText, size: 22),
            style: IconButton.styleFrom(
              backgroundColor: context.kcAlan,
              fixedSize: const Size(44, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                baslik,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  color: context.kcText,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                alt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: context.kcSub),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _adimCizgisi() => Row(
        children: [
          for (var i = 0; i < 3; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.only(right: 6),
              width: _adim == i ? 22 : 7,
              height: 6,
              decoration: BoxDecoration(
                color: i <= _adim ? context.kcHata : context.kcBord,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      );

  Widget _satir(String metin, {IconData? ikon, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: context.kcAlan,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(13),
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  if (ikon != null) ...[
                    Icon(ikon, size: 19, color: context.kcSub),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      metin,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.kcText,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: context.kcMuted),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _vazgec() => OutlinedButton(
        onPressed: () => Navigator.pop(context),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: context.kcText,
          side: BorderSide(color: context.kcBord),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Vazgeç', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      );

  Widget _sebepler() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final sebep in widget.kullanici ? _kullaniciSebepleri : _ilanSebepleri)
            _satir(sebep.label, ikon: sebep.icon, onTap: () => _sebepSec(sebep)),
          const SizedBox(height: 4),
          _vazgec(),
        ],
      );

  Widget _ayrintilar() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final ayrinti in _sebep!.subs)
            _satir(ayrinti, onTap: () => _ayrintiSec(ayrinti)),
        ],
      );

  Widget _sonAdim() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _not,
            minLines: 3,
            maxLines: 5,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 14, height: 1.4, color: context.kcText),
            decoration: InputDecoration(
              hintText: 'Ne olduğunu kısaca anlatabilirsin (isteğe bağlı)',
              hintStyle: TextStyle(fontSize: 13.5, color: context.kcMuted),
              fillColor: context.kcAlan,
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _vazgec()),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _gonder,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Şikâyet Et',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
}
