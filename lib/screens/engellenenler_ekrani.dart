import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/engelleme_akisi.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Menüdeki "Engellenen Kullanıcılar": liste ve engeli kaldırma.
class EngellenenlerEkrani extends StatefulWidget {
  const EngellenenlerEkrani({
    super.key,
    @visibleForTesting this.db,
    @visibleForTesting this.benimUid,
  });

  final FirebaseFirestore? db;
  final String? benimUid;

  @override
  State<EngellenenlerEkrani> createState() => _EngellenenlerEkraniState();
}

class _EngellenenlerEkraniState extends State<EngellenenlerEkrani> {
  late final String _benim =
      widget.benimUid ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  StreamSubscription<List<EngelKaydi>>? _abonelik;
  List<EngelKaydi>? _kayitlar;
  Object? _hata;

  @override
  void initState() {
    super.initState();
    _dinle();
  }

  @override
  void dispose() {
    _abonelik?.cancel();
    super.dispose();
  }

  void _dinle() {
    _abonelik?.cancel();
    if (_hata != null) setState(() => _hata = null);
    if (_benim.isEmpty) {
      _kayitlar = const [];
      return;
    }
    _abonelik = EngellemeServisi.kayitlar(_benim, db: widget.db).listen(
      (kayitlar) {
        if (mounted) setState(() => _kayitlar = kayitlar);
      },
      onError: (Object e) {
        debugPrint('Engellenenler okunamadı: $e');
        if (mounted) setState(() => _hata = e);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final kayitlar = _kayitlar;
    return Scaffold(
      backgroundColor: context.kcBg,
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Engellenen Kullanıcılar',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
        ),
        leading: IconButton(
          tooltip: 'Geri',
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: _hata != null && kayitlar == null
          ? KampusDurumSayfasi(
              child: KampusDurum.hata(hata: _hata, tekrar: _dinle),
            )
          : kayitlar == null
          ? const IskeletListesi(satir: SatirIskeleti(avatar: 48), adet: 5)
          : kayitlar.isEmpty
          ? const KampusDurumSayfasi(
              child: KampusDurum(
                ikon: Icons.verified_user_outlined,
                baslik: 'Kimseyi engellemedin',
                mesaj:
                    'Engellediğin kişiler burada görünür; '
                    'istediğin zaman engeli kaldırabilirsin.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: kayitlar.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _EngelliSatiri(
                key: ValueKey(kayitlar[i].uid),
                benim: _benim,
                kayit: kayitlar[i],
                db: widget.db,
              ),
            ),
    );
  }
}

class _EngelliSatiri extends StatefulWidget {
  const _EngelliSatiri({
    super.key,
    required this.benim,
    required this.kayit,
    required this.db,
  });

  final String benim;
  final EngelKaydi kayit;
  final FirebaseFirestore? db;

  @override
  State<_EngelliSatiri> createState() => _EngelliSatiriState();
}

class _EngelliSatiriState extends State<_EngelliSatiri> {
  String? _ad;
  String? _foto;
  bool _bekliyor = false;

  @override
  void initState() {
    super.initState();
    unawaited(_kisiyiOku());
  }

  Future<void> _kisiyiOku() async {
    final cache = PostCacheService.instance;
    final ad = await cache.getKullaniciAdi(widget.kayit.uid);
    if (!mounted) return;
    setState(() => _ad = ad?.tamAd);
    final foto = await cache.getProfilUrl(widget.kayit.uid);
    if (mounted) setState(() => _foto = foto);
  }

  Future<void> _kaldir() async {
    if (_bekliyor) return;
    setState(() => _bekliyor = true);
    await EngellemeAkisi.kaldir(
      benim: widget.benim,
      hedef: widget.kayit.uid,
      kaynak: 'liste',
      db: widget.db,
    );
    if (mounted) setState(() => _bekliyor = false);
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad ?? '';
    // Büyük yazıda düğme isme yer bırakmaz; o zaman alt satıra iner.
    final altAlta = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    final dugme = _kaldirDugmesi(context);
    return Material(
      color: context.kcSurf,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.kcBord),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ProfileScreen(userId: widget.kayit.uid),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              KisiAvatari(url: _foto, ad: ad, boyut: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ad.isEmpty ? 'Kampüs öğrencisi' : ad,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: context.kcText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Engellendi: ${Zaman.once(widget.kayit.tarih)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.kcSub),
                    ),
                    if (altAlta) ...[const SizedBox(height: 8), dugme],
                  ],
                ),
              ),
              if (!altAlta) ...[const SizedBox(width: 8), dugme],
            ],
          ),
        ),
      ),
    );
  }

  Widget _kaldirDugmesi(BuildContext context) => TextButton(
    onPressed: _bekliyor ? null : _kaldir,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      foregroundColor: context.kcVurgu,
      backgroundColor: context.kcVurguZemin,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    ),
    child: _bekliyor
        ? SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.kcVurgu,
            ),
          )
        : const Text(
            'Engeli Kaldır',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
  );
}
