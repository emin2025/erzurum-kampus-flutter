import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

import '../bilesenler/not_karti.dart';
import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_servisi.dart';
import 'not_detay_ekrani.dart';
import 'not_paylas_ekrani.dart';

/// Kullanıcının kendi notları: paylaştıkları, satın aldıkları, talepleri.
class NotlarimEkrani extends StatefulWidget {
  const NotlarimEkrani({super.key, this.baslangic = 0});

  /// 0: Paylaştıklarım, 1: Aldıklarım, 2: Taleplerim
  final int baslangic;

  @override
  State<NotlarimEkrani> createState() => _NotlarimEkraniState();
}

class _NotlarimEkraniState extends State<NotlarimEkrani> {
  final _servis = NotServisi.instance;
  late final Stream<List<TalepOzeti>> _talepler = _servis.taleplerim();
  late final Stream<List<DersNotu>> _benimkiler = _servis.uid == null
      ? Stream.value(const [])
      : _servis.kullanicininNotlari(_servis.uid!, kaldirilanlarDahil: true);

  void _ac(String notId, [DersNotu? ilk]) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => NotDetayEkrani(notId: notId, ilk: ilk),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.baslangic.clamp(0, 2),
      child: Scaffold(
        backgroundColor: context.kcBg,
        appBar: AppBar(
          backgroundColor: context.kcSurf,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Notlarım',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          bottom: TabBar(
            labelColor: context.isDark
                ? const Color(0xFFA5B4FC)
                : AppColors.accent,
            unselectedLabelColor: context.kcSub,
            indicatorColor: AppColors.accent,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
            tabs: const [
              Tab(text: 'Paylaştıklarım'),
              Tab(text: 'Aldıklarım'),
              Tab(text: 'Taleplerim'),
            ],
          ),
        ),
        body: StreamBuilder<List<DersNotu>>(
          stream: _benimkiler,
          builder: (context, ns) => StreamBuilder<List<TalepOzeti>>(
            stream: _talepler,
            builder: (context, ts) {
              final talepler = ts.data;
              return TabBarView(
                children: [
                  _paylastiklarim(ns),
                  _talepListesi(
                    ts,
                    talepler
                        ?.where((t) => t.durum == TalepDurumu.onaylandi)
                        .toList(),
                    bos: const _Bos(
                      ikon: Icons.shopping_bag_outlined,
                      baslik: 'Henüz not almadın',
                      metin:
                          'Satın aldığın notlar burada durur; satıcı notu kaldırsa bile '
                          'erişimin sürer.',
                    ),
                  ),
                  _talepListesi(
                    ts,
                    talepler
                        ?.where((t) => t.durum != TalepDurumu.onaylandi)
                        .toList(),
                    bos: const _Bos(
                      ikon: Icons.hourglass_empty_rounded,
                      baslik: 'Bekleyen talebin yok',
                      metin:
                          'Satılık bir notu almak istediğinde talebin burada görünür.',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _paylastiklarim(AsyncSnapshot<List<DersNotu>> s) {
    if (s.hasError) {
      return _Bos(
        ikon: Icons.wifi_off_rounded,
        baslik: 'Notların yüklenemedi',
        metin: DostcaHata.metin(s.error!),
      );
    }
    if (!s.hasData) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }
    final notlar = s.data!;
    if (notlar.isEmpty) {
      return _Bos(
        ikon: Icons.upload_file_rounded,
        baslik: 'Henüz not paylaşmadın',
        metin: 'Elindeki notları paylaş; ücretsiz ya da satılık, sen seç.',
        dugme: 'Not paylaş',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NotPaylasEkrani()),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 10, bottom: 32),
      itemCount: notlar.length,
      itemBuilder: (_, i) => NotKarti(
        not: notlar[i],
        benimUid: _servis.uid,
        sahipGorunumu: true,
        onTap: () => _ac(notlar[i].id, notlar[i]),
      ),
    );
  }

  Widget _talepListesi(
    AsyncSnapshot<List<TalepOzeti>> s,
    List<TalepOzeti>? liste, {
    required Widget bos,
  }) {
    if (s.hasError) {
      return _Bos(
        ikon: Icons.wifi_off_rounded,
        baslik: 'Yüklenemedi',
        metin: DostcaHata.metin(s.error!),
      );
    }
    if (liste == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }
    if (liste.isEmpty) return bos;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      itemCount: liste.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) =>
          _TalepSatiri(ozet: liste[i], onTap: () => _ac(liste[i].notId)),
    );
  }
}

class _TalepSatiri extends StatelessWidget {
  const _TalepSatiri({required this.ozet, required this.onTap});
  final TalepOzeti ozet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = ozet;
    final kapak = UretilenKapak(
      anahtar: o.ders.isNotEmpty ? o.ders : o.baslik,
      tur: o.tur,
      kucuk: true,
    );
    final (rozet, renk, zemin) = switch (o.durum) {
      TalepDurumu.onaylandi => (
        'Erişimin açık',
        NotRenkleri.ucretsizYazi(context),
        NotRenkleri.ucretsizZemin(context),
      ),
      TalepDurumu.reddedildi => (
        'Onaylanmadı',
        AppColors.error,
        context.isDark ? const Color(0xFF3A1414) : AppColors.errorSoft,
      ),
      _ => (
        'Satıcı bekleniyor',
        const Color(0xFFB45309),
        context.isDark ? const Color(0xFF3A2A0A) : AppColors.warningSoft,
      ),
    };

    return Material(
      color: context.kcSurf,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: context.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                height: 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: o.kapak == null || o.kapak!.isEmpty
                      ? kapak
                      : CachedNetworkImage(
                          imageUrl: o.kapak!,
                          fit: BoxFit.cover,
                          memCacheWidth: 200,
                          placeholder: (_, _) => kapak,
                          errorWidget: (_, _, _) => kapak,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.baslik.isEmpty ? 'Ders notu' : o.baslik,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: context.kcText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        o.ders,
                        if (o.saticiAd.isNotEmpty) o.saticiAd,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        NotRozeti(metin: rozet, renk: renk, zemin: zemin),
                        const Spacer(),
                        if (o.fiyat != null)
                          Text(
                            NotBicim.fiyat(o.fiyat),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: context.kcSub,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: context.kcMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bos extends StatelessWidget {
  const _Bos({
    required this.ikon,
    required this.baslik,
    required this.metin,
    this.dugme,
    this.onTap,
  });

  final IconData ikon;
  final String baslik;
  final String metin;
  final String? dugme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(36, 24, 36, 60),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: context.isDark
                  ? const Color(0xFF1E1B4B)
                  : AppColors.accentSoft,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              ikon,
              size: 36,
              color: context.isDark
                  ? const Color(0xFFA5B4FC)
                  : AppColors.accent,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            baslik,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.kcText,
            ),
          ),
          if (metin.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              metin,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.5, color: context.kcSub),
            ),
          ],
          if (dugme != null && onTap != null) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: 200,
              child: NotButonu(etiket: dugme!, onPressed: onTap),
            ),
          ],
        ],
      ),
    ),
  );
}
