import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import 'sohbet_modeli.dart';
import 'sohbet_renkleri.dart';

enum MesajIslemi { tepki, yanitla, kopyala, geriAl, bendenSil }

typedef MesajSecimi = ({MesajIslemi islem, String? tepki});

/// Mesaja uzun basınca açılan pencere: tepkiler ve yapılabilecekler.
Future<MesajSecimi?> mesajSecenekleri(
  BuildContext context,
  SohbetMesaji mesaj, {
  required bool yanitlanabilir,
}) => showModalBottomSheet<MesajSecimi>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _Secenekler(mesaj: mesaj, yanitlanabilir: yanitlanabilir),
);

class _Secenekler extends StatelessWidget {
  const _Secenekler({required this.mesaj, required this.yanitlanabilir});

  final SohbetMesaji mesaj;
  final bool yanitlanabilir;

  static const _tepkiler = ['❤️', '😂', '🔥', '👍', '😮', '😢'];

  @override
  Widget build(BuildContext context) {
    void sec(MesajIslemi islem, [String? tepki]) =>
        Navigator.pop(context, (islem: islem, tepki: tepki));
    final canli = !mesaj.geriAlindi;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.kcBord,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                if (canli && yanitlanabilir) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (final t in _tepkiler)
                          _Tepki(
                            tepki: t,
                            secili: mesaj.tepkim == t,
                            onTap: () => sec(MesajIslemi.tepki, t),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Divider(height: 1, color: context.kcBord),
                  const SizedBox(height: 4),
                  _Satir(
                    ikon: Icons.reply_rounded,
                    etiket: 'Yanıtla',
                    onTap: () => sec(MesajIslemi.yanitla),
                  ),
                ],
                if (canli && mesaj.metin.isNotEmpty)
                  _Satir(
                    ikon: Icons.copy_rounded,
                    etiket: 'Kopyala',
                    onTap: () => sec(MesajIslemi.kopyala),
                  ),
                if (canli && mesaj.benden)
                  _Satir(
                    ikon: Icons.undo_rounded,
                    etiket: 'Mesajı Geri Al',
                    aciklama: 'Karşı taraftan da silinir',
                    renk: context.kcHata,
                    onTap: () => sec(MesajIslemi.geriAl),
                  ),
                _Satir(
                  ikon: Icons.delete_outline_rounded,
                  etiket: 'Benim İçin Sil',
                  aciklama: 'Yalnızca senin ekranından kalkar',
                  renk: context.kcHata,
                  onTap: () => sec(MesajIslemi.bendenSil),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tepki extends StatelessWidget {
  const _Tepki({
    required this.tepki,
    required this.secili,
    required this.onTap,
  });

  final String tepki;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: secili,
    child: InkResponse(
      onTap: onTap,
      radius: 26,
      child: Container(
        width: 46,
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: secili ? context.sohbetVurguZemin : context.kcAlan,
          border: Border.all(
            color: secili ? context.sohbetVurgu : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Text(
          tepki,
          textScaler: TextScaler.noScaling,
          style: const TextStyle(fontSize: 22),
        ),
      ),
    ),
  );
}

class _Satir extends StatelessWidget {
  const _Satir({
    required this.ikon,
    required this.etiket,
    required this.onTap,
    this.aciklama,
    this.renk,
  });

  final IconData ikon;
  final String etiket;
  final String? aciklama;
  final Color? renk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = renk ?? context.kcText;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        child: Row(
          children: [
            Icon(ikon, color: c, size: 21),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etiket,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c,
                    ),
                  ),
                  if (aciklama != null)
                    Text(
                      aciklama!,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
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
