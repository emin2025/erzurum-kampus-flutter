import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/kampus_ipucu.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_servisi.dart';

/// Satıcının satın alma talepleri: bekleyenleri onayla ya da reddet.
class NotTalepleriEkrani extends StatefulWidget {
  const NotTalepleriEkrani({super.key, required this.notId, this.ilk});
  final String notId;
  final DersNotu? ilk;

  @override
  State<NotTalepleriEkrani> createState() => _NotTalepleriEkraniState();
}

class _NotTalepleriEkraniState extends State<NotTalepleriEkrani> {
  final _servis = NotServisi.instance;
  late Stream<List<NotTalebi>> _akis = _servis.talepleriDinle(widget.notId);
  late final Stream<DersNotu?> _notAkisi = _servis.notuDinle(widget.notId);
  TalepDurumu _filtre = TalepDurumu.bekliyor;
  final _islenen = <String>{};

  Future<void> _yanitla(NotTalebi t, {required bool onay}) async {
    final ad = t.userAd.isEmpty ? 'Bu öğrenci' : t.userAd;
    final evet = await notOnayi(
      context,
      baslik: onay ? 'Ödemeyi aldın mı?' : 'Talebi reddet?',
      mesaj: onay
          ? 'Onaylarsan not $ad için hemen açılır ve bu onay geri alınamaz. '
                'Ödemeyi almadıysan önce mesajlaşın.'
          : '$ad bilgilendirilir. İsterse daha sonra yeniden talep edebilir.',
      onay: onay ? 'Aldım, onayla' : 'Reddet',
      tehlikeli: !onay,
      ikon: onay ? Icons.verified_rounded : null,
    );
    if (!evet || !mounted) return;
    setState(() => _islenen.add(t.aliciUid));
    try {
      final ulasti = await _servis.talebiYanitla(
        widget.notId,
        t.aliciUid,
        onay: onay,
      );
      HapticFeedback.mediumImpact();
      final yavas = ulasti
          ? null
          : 'Bağlantın yavaş; internet gelince tamamlanacak.';
      onay
          ? KampusToast.basari(
              'Onaylandı',
              mesaj: yavas ?? 'Not artık $ad için açık.',
            )
          : KampusToast.bilgi('Talep reddedildi', mesaj: yavas);
    } catch (e) {
      if (mounted) {
        KampusToast.hata(
          'İşlem yapılamadı',
          mesaj: DostcaHata.metin(e),
          context: context,
        );
      }
    } finally {
      if (mounted) setState(() => _islenen.remove(t.aliciUid));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        backgroundColor: context.kcSurf,
        surfaceTintColor: Colors.transparent,
        title: StreamBuilder<DersNotu?>(
          stream: _notAkisi,
          initialData: widget.ilk,
          builder: (context, s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Satın alma talepleri',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              if (s.data case final n?)
                Text(
                  n.baslik,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: context.kcSub),
                ),
            ],
          ),
        ),
      ),
      body: StreamBuilder<List<NotTalebi>>(
        stream: _akis,
        builder: (context, s) {
          if (!s.hasData && s.hasError) {
            return KampusDurumSayfasi(
              child: KampusDurum.hata(
                hata: s.error,
                baslik: 'Talepler açılamadı',
                tekrar: () => setState(
                  () => _akis = _servis.talepleriDinle(widget.notId),
                ),
              ),
            );
          }
          if (!s.hasData) {
            return const IskeletListesi(
              satir: SatirIskeleti(avatar: 42),
              adet: 4,
              dolgu: EdgeInsets.only(top: 12),
            );
          }
          final hepsi = s.data!;
          int say(TalepDurumu d) => hepsi.where((t) => t.durum == d).length;
          final liste = hepsi.where((t) => t.durum == _filtre).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const KampusIpucu(
                baslik: 'Ödemeyi aldıktan sonra onayla',
                mesaj:
                    'Onayladığın kişiye not hemen açılır ve onay geri alınamaz. '
                    'Ödeme konuşmalarını uygulama içinden yaparsan bir sorun olduğunda kayıt elinde olur.',
                ton: KampusTon.ipucu,
                ikon: Icons.lightbulb_rounded,
                hatirlaAnahtari: 'notlar.talepler.odeme_once',
                yogun: true,
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (d, etiket) in const [
                      (TalepDurumu.bekliyor, 'Bekleyen'),
                      (TalepDurumu.onaylandi, 'Onaylanan'),
                      (TalepDurumu.reddedildi, 'Reddedilen'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('$etiket (${say(d)})'),
                          selected: _filtre == d,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filtre = d),
                          selectedColor: const Color(0xFF4F46E5),
                          backgroundColor: context.kcSurf,
                          side: BorderSide(
                            color: _filtre == d
                                ? Colors.transparent
                                : context.kcBord,
                          ),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: _filtre == d ? Colors.white : context.kcSub,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (liste.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: KampusDurum(
                    ikon: Icons.inbox_rounded,
                    baslik: switch (_filtre) {
                      TalepDurumu.bekliyor => 'Bekleyen talep yok',
                      TalepDurumu.onaylandi => 'Henüz onayladığın talep yok',
                      _ => 'Reddedilen talep yok',
                    },
                    mesaj: _filtre == TalepDurumu.bekliyor
                        ? 'Yeni bir talep geldiğinde sana bildirim göndereceğiz.'
                        : null,
                  ),
                )
              else
                for (final t in liste)
                  _TalepKarti(
                    talep: t,
                    isleniyor: _islenen.contains(t.aliciUid),
                    onayla: () => _yanitla(t, onay: true),
                    reddet: () => _yanitla(t, onay: false),
                    yaz: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(hedefUserId: t.aliciUid),
                      ),
                    ),
                    profil: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(userId: t.aliciUid),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _TalepKarti extends StatelessWidget {
  const _TalepKarti({
    required this.talep,
    required this.isleniyor,
    required this.onayla,
    required this.reddet,
    required this.yaz,
    required this.profil,
  });

  final NotTalebi talep;
  final bool isleniyor;
  final VoidCallback onayla;
  final VoidCallback reddet;
  final VoidCallback yaz;
  final VoidCallback profil;

  @override
  Widget build(BuildContext context) {
    final t = talep;
    final ad = t.userAd.isEmpty ? 'Kampüs öğrencisi' : t.userAd;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: profil,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                KisiAvatari(ad: ad, url: t.userPhotoUrl, boyut: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.kcText,
                        ),
                      ),
                      Text(
                        NotBicim.zaman(t.zaman),
                        style: TextStyle(fontSize: 12, color: context.kcMuted),
                      ),
                    ],
                  ),
                ),
                if (t.durum == TalepDurumu.onaylandi)
                  NotRozeti(
                    metin: 'Erişimi açık',
                    ikon: Icons.lock_open_rounded,
                    renk: NotRenkleri.ucretsizYazi(context),
                    zemin: NotRenkleri.ucretsizZemin(context),
                  )
                else if (t.durum == TalepDurumu.reddedildi)
                  NotRozeti(
                    metin: 'Reddedildi',
                    renk: context.kcSub,
                    zemin: context.kcAlan,
                  ),
              ],
            ),
          ),
          if (t.mesaj.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.kcAlan,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                t.mesaj,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: context.kcText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton.outlined(
                tooltip: 'Mesaj gönder',
                onPressed: yaz,
                style: IconButton.styleFrom(
                  side: BorderSide(color: context.kcBord),
                  minimumSize: const Size(46, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 20,
                  color: context.kcSub,
                ),
              ),
              const SizedBox(width: 10),
              if (t.durum == TalepDurumu.bekliyor) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: isleniyor ? null : reddet,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: context.kcHata,
                      side: BorderSide(
                        color: context.kcHata.withValues(alpha: 0.4),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Reddet',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              if (t.durum != TalepDurumu.onaylandi)
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: isleniyor ? null : onayla,
                    icon: isleniyor
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 19),
                    label: const Text(
                      'Onayla',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    'Bu öğrenci notuna erişebiliyor.',
                    style: TextStyle(fontSize: 13, color: context.kcSub),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
