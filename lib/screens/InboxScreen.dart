import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/yonetici.dart';
import '../core/zaman.dart';
import '../services/kullanici_olaylari.dart';
import '../services/sohbet_kisileri.dart';
import '../services/sohbet_taslaklari.dart';
import '../theme/app_colors.dart';
import '../widgets/durum_gorunumleri.dart';
import '../widgets/kisi_avatari.dart';
import 'ChatScreen.dart';
import 'ProfileScreen.dart';
import 'sohbet/sohbet_renkleri.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Mesajlarım — sohbet listesi
//
//  users/{ben}/inbox/{karşı taraf}, en yeni konuşma üstte. Önce son sohbetler
//  dinlenir, aşağı indikçe pencere büyür.
// ─────────────────────────────────────────────────────────────────────────────

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key, this.db, this.benimUid});

  /// Yalnızca testlerde verilir.
  @visibleForTesting
  final FirebaseFirestore? db;
  @visibleForTesting
  final String? benimUid;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  static const _sayfa = 30;

  late final FirebaseFirestore _db = widget.db ?? FirebaseFirestore.instance;
  late final String _benim =
      widget.benimUid ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  final _kaydirma = ScrollController();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _abonelik;

  List<_Satir>? _satirlar;
  Object? _hata;
  bool _onbellekten = true;
  int _sinir = _sayfa;

  /// Silinmesi süren sohbetler: listeden hemen kalkar. O kişiden yeni mesaj
  /// gelirse (zamanı daha yeni) yeniden görünür.
  final Map<String, int> _silinenler = {};

  @override
  void initState() {
    super.initState();
    _kaydirma.addListener(_kaydirildi);
    _dinle();
  }

  @override
  void dispose() {
    _abonelik?.cancel();
    _kaydirma.dispose();
    super.dispose();
  }

  void _dinle() {
    if (_benim.isEmpty) return;
    _abonelik?.cancel();
    _abonelik = _db
        .collection('users')
        .doc(_benim)
        .collection('inbox')
        .orderBy('timestamp', descending: true)
        .limit(_sinir)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (s) {
            if (!mounted) return;
            setState(() {
              _hata = null;
              _onbellekten = s.metadata.isFromCache;
              _satirlar = [for (final d in s.docs) ?_Satir.belgeden(d, _benim)];
            });
          },
          onError: (Object e) {
            debugPrint('Mesaj listesi okunamadı: $e');
            if (mounted) setState(() => _hata = e);
          },
        );
  }

  void _tekrar() {
    setState(() {
      _hata = null;
      _satirlar = null;
    });
    _dinle();
  }

  void _kaydirildi() {
    if (_kaydirma.position.extentAfter > 400) return;
    // Pencere doluysa devamı olabilir.
    if ((_satirlar?.length ?? 0) < _sinir) return;
    _sinir += _sayfa;
    _dinle();
  }

  void _ac(_Satir s) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => ChatScreen(hedefUserId: s.kisi)),
  );

  Future<void> _secenekler(_Satir s) async {
    unawaited(HapticFeedback.mediumImpact());
    final kisi = SohbetKisileri.hazir(s.kisi);
    final secim = await showModalBottomSheet<_Islem>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => _SatirSecenekleri(
        ad: kisi?.ad ?? 'Kullanıcı',
        profilVar: !(kisi?.silinmis ?? false),
      ),
    );
    if (!mounted) return;
    switch (secim) {
      case _Islem.profil:
        unawaited(
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ProfileScreen(userId: s.kisi),
            ),
          ),
        );
      case _Islem.sil:
        if (!await sohbetSilmeOnayi(context, kisi?.ad ?? '') || !mounted) {
          return;
        }
        setState(() => _silinenler[s.kisi] = s.zaman);
        SohbetTaslaklari.koy(s.kisi, '');
        final silindi = await sohbetiSil(benim: _benim, diger: s.kisi, db: _db);
        if (!silindi && mounted) setState(() => _silinenler.remove(s.kisi));
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.kcSurf,
    appBar: AppBar(
      title: const Text(
        'Mesajlarım',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: context.kcSurf,
      leading: IconButton(
        tooltip: 'Geri',
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        onPressed: () => Navigator.maybePop(context),
      ),
    ),
    body: _govde(),
  );

  Widget _govde() {
    if (_benim.isEmpty) {
      return const KampusDurum(
        ikon: Icons.lock_outline_rounded,
        baslik: 'Önce giriş yapman gerekiyor',
        mesaj: 'Mesajlarını görmek için hesabına giriş yap.',
      );
    }
    final hepsi = _satirlar;
    if (_hata != null && (hepsi == null || hepsi.isEmpty)) {
      return KampusDurum.hata(
        hata: _hata,
        baslik: 'Mesajların yüklenemedi',
        tekrar: _tekrar,
      );
    }
    if (hepsi == null) {
      return const IskeletListesi(
        satir: SatirIskeleti(avatar: 54),
        adet: 9,
        dolgu: EdgeInsets.symmetric(vertical: 6),
      );
    }
    final satirlar = [
      for (final s in hepsi)
        if (s.zaman > (_silinenler[s.kisi] ?? -1)) s,
    ];
    if (satirlar.isEmpty) {
      return _onbellekten
          ? KampusDurum.hata(
              hata: TimeoutException('Mesaj listesi'),
              tekrar: _tekrar,
            )
          : KampusDurum(
              ikon: Icons.forum_rounded,
              baslik: 'Henüz mesajın yok',
              mesaj:
                  'Beğendiğin bir ilanın sahibine yaz; konuşmaların burada '
                  'toplanır.',
              aksiyonEtiketi: 'İlanlara Dön',
              aksiyon: () => Navigator.maybePop(context),
            );
    }
    return ListenableBuilder(
      listenable: SohbetTaslaklari.degisim,
      builder: (context, _) => ListView.builder(
        controller: _kaydirma,
        padding: EdgeInsets.only(
          top: 6,
          bottom: 12 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: satirlar.length,
        itemBuilder: (_, i) {
          final s = satirlar[i];
          // Anahtar şart: sıralama değişince (yeni mesaj gelen sohbet öne
          // çıkınca) satırlar başka kişinin adını göstermesin.
          return _SohbetSatiri(
            key: ValueKey(s.kisi),
            satir: s,
            taslak: SohbetTaslaklari.al(s.kisi),
            db: _db,
            onTap: () => _ac(s),
            onLongPress: () => _secenekler(s),
          );
        },
      ),
    );
  }
}

/// Listedeki bir konuşma.
@immutable
class _Satir {
  const _Satir({
    required this.kisi,
    required this.ozet,
    required this.zaman,
    required this.okundu,
    required this.benden,
  });

  static _Satir? belgeden(
    DocumentSnapshot<Map<String, dynamic>> belge,
    String benim,
  ) {
    final veri = belge.data();
    final kisi = veri?['otherUserId'];
    if (veri == null || kisi is! String || kisi.isEmpty) return null;
    final zaman = switch (veri['timestamp']) {
      final num n => n.toInt(),
      final Timestamp t => t.millisecondsSinceEpoch,
      _ => 0,
    };
    final son = veri['sonGonderen'];
    return _Satir(
      kisi: kisi,
      ozet: (veri['lastMessage'] ?? '').toString().trim(),
      zaman: zaman,
      okundu: veri['seen'] != false,
      // Eski sürümün yazdığı satırda bu bilgi önceki mesajdan kalmış olabilir.
      benden: son is Map && son['uid'] == benim && son['ts'] == zaman,
    );
  }

  final String kisi;
  final String ozet;
  final int zaman;
  final bool okundu;
  final bool benden;
}

class _SohbetSatiri extends StatefulWidget {
  const _SohbetSatiri({
    super.key,
    required this.satir,
    required this.taslak,
    required this.db,
    required this.onTap,
    required this.onLongPress,
  });

  final _Satir satir;
  final String? taslak;
  final FirebaseFirestore db;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_SohbetSatiri> createState() => _SohbetSatiriState();
}

class _SohbetSatiriState extends State<_SohbetSatiri> {
  KisiBilgisi? _kisi;
  StreamSubscription<String>? _degisim;

  @override
  void initState() {
    super.initState();
    _kisi = SohbetKisileri.hazir(widget.satir.kisi);
    if (_kisi == null) unawaited(_getir());
    _degisim = KullaniciOlaylari.akis.listen((uid) {
      if (uid == widget.satir.kisi) unawaited(_getir());
    });
  }

  @override
  void didUpdateWidget(_SohbetSatiri eski) {
    super.didUpdateWidget(eski);
    // Sohbet ekranı kişinin güncel adını ve fotoğrafını buraya işler.
    _kisi = SohbetKisileri.hazir(widget.satir.kisi) ?? _kisi;
    if (_kisi == null) unawaited(_getir());
  }

  @override
  void dispose() {
    _degisim?.cancel();
    super.dispose();
  }

  Future<void> _getir() async {
    final k = await SohbetKisileri.getir(widget.satir.kisi, db: widget.db);
    if (!mounted) return;
    // Okunamadıysa satır boş kalmasın; liste yenilenince yeniden denenir.
    setState(() => _kisi = k ?? _kisi ?? const KisiBilgisi(ad: 'Kullanıcı'));
    if (k == null) return;
    final tam = await SohbetKisileri.fotografiTamamla(widget.satir.kisi, k);
    if (mounted && tam != _kisi) setState(() => _kisi = tam);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.satir;
    final kisi = _kisi;
    final yeni = !s.okundu;
    return InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            if (kisi?.silinmis ?? false)
              CircleAvatar(
                radius: 27,
                backgroundColor: context.kcAlan,
                child: Icon(
                  Icons.person_off_outlined,
                  color: context.kcSub,
                  size: 25,
                ),
              )
            else
              KisiAvatari(url: kisi?.foto, ad: kisi?.ad, boyut: 54),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: kisi == null
                            ? const Align(
                                alignment: Alignment.centerLeft,
                                child: IskeletNabzi(
                                  child: IskeletKutu(en: 130, boy: 15),
                                ),
                              )
                            : _ad(kisi, yeni),
                      ),
                      const SizedBox(width: 8),
                      if (s.zaman > 0)
                        Text(
                          Zaman.kisa(
                            DateTime.fromMillisecondsSinceEpoch(s.zaman),
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: yeni ? context.sohbetVurgu : context.kcSub,
                            fontWeight: yeni
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: _onizleme(s, yeni)),
                      if (yeni)
                        Semantics(
                          label: 'Okunmamış mesaj',
                          child: Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(left: 10),
                            decoration: BoxDecoration(
                              color: context.sohbetVurgu,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ad(KisiBilgisi kisi, bool yeni) => Row(
    children: [
      Flexible(
        child: Text(
          kisi.ad,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            color: context.kcText,
            fontWeight: yeni ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
      if (Yonetici.mi(widget.satir.kisi))
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Icon(
            Icons.verified_rounded,
            semanticLabel: 'Resmî hesap',
            color: Color(0xFF1D9BF0),
            size: 16,
          ),
        ),
    ],
  );

  /// Mesajın başındaki işaret (📷, 📢) yerine uygulamanın kendi ikonu.
  static (IconData?, String) _ayir(String ozet) {
    if (ozet.startsWith('📷')) {
      return (Icons.photo_camera_rounded, 'Fotoğraf');
    }
    if (ozet.startsWith('📢')) {
      return (Icons.campaign_rounded, ozet.substring('📢'.length).trim());
    }
    return (null, ozet);
  }

  Widget _onizleme(_Satir s, bool yeni) {
    final stil = TextStyle(
      fontSize: 14,
      height: 1.35,
      color: yeni ? context.kcText : context.kcSub,
      fontWeight: yeni ? FontWeight.w600 : FontWeight.w400,
    );
    final taslak = widget.taslak;
    if (taslak != null && !yeni) {
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Taslak: ',
              style: TextStyle(
                color: context.kcHata,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: taslak.replaceAll('\n', ' ')),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: stil,
      );
    }
    final (ikon, metin) = _ayir(s.ozet);
    return Row(
      children: [
        if (s.benden) Text('Sen: ', style: stil),
        if (ikon != null) ...[
          Icon(ikon, size: 16, color: stil.color),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            metin.isEmpty ? 'Mesaj yok' : metin.replaceAll('\n', ' '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: stil,
          ),
        ),
      ],
    );
  }
}

enum _Islem { profil, sil }

class _SatirSecenekleri extends StatelessWidget {
  const _SatirSecenekleri({required this.ad, required this.profilVar});

  final String ad;
  final bool profilVar;

  @override
  Widget build(BuildContext context) {
    Widget satir(IconData ikon, String etiket, _Islem islem, {Color? renk}) {
      final c = renk ?? context.kcText;
      return ListTile(
        onTap: () => Navigator.pop(context, islem),
        contentPadding: const EdgeInsets.symmetric(horizontal: 22),
        leading: Icon(ikon, color: c, size: 22),
        title: Text(
          etiket,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c),
        ),
      );
    }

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                child: Text(
                  ad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.kcText,
                  ),
                ),
              ),
              if (profilVar)
                satir(
                  Icons.person_outline_rounded,
                  'Profili Gör',
                  _Islem.profil,
                ),
              satir(
                Icons.delete_outline_rounded,
                'Sohbeti Sil',
                _Islem.sil,
                renk: context.kcHata,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
