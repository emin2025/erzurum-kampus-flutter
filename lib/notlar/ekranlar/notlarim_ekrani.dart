import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/esit_yazi.dart';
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
  static const _sekmeler = ['Paylaştıklarım', 'Aldıklarım', 'Taleplerim'];
  static const _sekmeYazisi = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
  );

  final _servis = NotServisi.instance;
  late Stream<List<TalepOzeti>> _talepler;
  late Stream<List<DersNotu>> _benimkiler;

  @override
  void initState() {
    super.initState();
    _bagla();
  }

  void _bagla() {
    final u = _servis.uid;
    _talepler = _servis.taleplerim();
    _benimkiler = u == null
        ? Stream.value(const [])
        : _servis.kullanicininNotlari(u, kaldirilanlarDahil: true);
  }

  void _tekrarDene() => setState(_bagla);

  void _ac(String notId, [DersNotu? ilk]) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => NotDetayEkrani(notId: notId, ilk: ilk),
    ),
  );

  void _paylas() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const NotPaylasEkrani()),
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
          actions: [
            IconButton(
              tooltip: 'Not paylaş',
              onPressed: _paylas,
              icon: Icon(Icons.add_rounded, color: context.kcVurgu, size: 26),
            ),
            const SizedBox(width: 4),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(kTextTabBarHeight),
            child: EsitYazi(
              etiketler: _sekmeler,
              stil: _sekmeYazisi,
              bosluk: 8,
              child: TabBar(
                labelColor: context.kcVurgu,
                unselectedLabelColor: context.kcSub,
                indicatorColor: AppColors.accent,
                indicatorWeight: 2.5,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                labelStyle: _sekmeYazisi,
                tabs: [for (final s in _sekmeler) _Sekme(s)],
              ),
            ),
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
                    bos: const KampusDurum(
                      ikon: Icons.shopping_bag_outlined,
                      baslik: 'Henüz not almadın',
                      mesaj:
                          'Satın aldığın notlar burada durur; satıcı notu kaldırsa bile '
                          'erişimin sürer.',
                    ),
                  ),
                  _talepListesi(
                    ts,
                    talepler
                        ?.where((t) => t.durum != TalepDurumu.onaylandi)
                        .toList(),
                    bos: const KampusDurum(
                      ikon: Icons.hourglass_empty_rounded,
                      baslik: 'Bekleyen talebin yok',
                      mesaj:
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
    final notlar = s.data;
    if (notlar == null) return _bekleyen(s, 'Notların yüklenemedi');
    if (notlar.isEmpty) {
      return KampusDurumSayfasi(
        child: KampusDurum(
          ikon: Icons.upload_file_rounded,
          baslik: 'Henüz not paylaşmadın',
          mesaj: 'Elindeki notları paylaş; ücretsiz ya da satılık, sen seç.',
          aksiyonEtiketi: 'Not paylaş',
          aksiyonIkonu: Icons.add_rounded,
          aksiyon: _paylas,
        ),
      );
    }
    return ListView.builder(
      key: const PageStorageKey('paylastiklarim'),
      padding: const EdgeInsets.only(top: 10, bottom: 32),
      itemCount: notlar.length,
      itemBuilder: (_, i) => NotKarti(
        key: ValueKey(notlar[i].id),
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
    if (liste == null) return _bekleyen(s, 'Taleplerin yüklenemedi');
    if (liste.isEmpty) return KampusDurumSayfasi(child: bos);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      itemCount: liste.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) =>
          _TalepSatiri(ozet: liste[i], onTap: () => _ac(liste[i].notId)),
    );
  }

  /// Veri gelmeden önce: yer tutucular, sorun varsa sebebi ve tekrar dene.
  Widget _bekleyen(AsyncSnapshot<Object?> s, String hataBasligi) {
    if (s.hasError) {
      return KampusDurumSayfasi(
        child: KampusDurum.hata(
          hata: s.error,
          baslik: hataBasligi,
          tekrar: _tekrarDene,
        ),
      );
    }
    return const IskeletListesi(
      satir: _SatirIskeleti(),
      dolgu: EdgeInsets.only(top: 9),
    );
  }
}

/// Dar ekranda ve büyük yazıda sekme adı kesilmek yerine küçülür.
class _Sekme extends StatelessWidget {
  const _Sekme(this.ad);
  final String ad;

  @override
  Widget build(BuildContext context) => Tab(
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(ad, maxLines: 1)),
  );
}

class _SatirIskeleti extends StatelessWidget {
  const _SatirIskeleti();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.kcSurf,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: context.kcBord.withValues(alpha: 0.6)),
    ),
    child: const Row(
      children: [
        IskeletKutu(en: 54, boy: 72, yaricap: 10),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IskeletKutu(en: 170, boy: 13),
              SizedBox(height: 9),
              IskeletKutu(en: 110, boy: 11),
              SizedBox(height: 12),
              IskeletKutu(en: 84, boy: 18, yaricap: 8),
            ],
          ),
        ),
      ],
    ),
  );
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
        context.kcHata,
        context.kcHataZemin,
      ),
      _ => (
        'Satıcı bekleniyor',
        context.isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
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
                        if (o.ders.isNotEmpty) o.ders,
                        if (o.saticiAd.isNotEmpty) o.saticiAd,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: NotRozeti(
                                metin: rozet,
                                renk: renk,
                                zemin: zemin,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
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
