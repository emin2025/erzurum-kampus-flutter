import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_paylas_ekrani.dart';
import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/esit_yazi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:flutter/material.dart';

import 'NoteRequestCard.dart';
import 'NoteRequestModel.dart';
import 'NoteRequestScreen.dart';
import 'NoteRequestService.dart';

/// Not istekleri: hangi dersin notu aranıyor, hangileri karşılandı.
class NoteRequestFeedScreen extends StatefulWidget {
  const NoteRequestFeedScreen({super.key, this.baslangic = 0});

  /// 0: Bekleyen, 1: Karşılanan, 2: İsteklerim
  final int baslangic;

  @override
  State<NoteRequestFeedScreen> createState() => _NoteRequestFeedScreenState();
}

class _NoteRequestFeedScreenState extends State<NoteRequestFeedScreen> {
  static const _sekmeler = ['Bekleyen', 'Karşılanan', 'İsteklerim'];
  static const _sekmeYazisi = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
  );

  final _servis = NoteRequestService.instance;
  final _arama = TextEditingController();
  final _odak = FocusNode();
  Set<String> _engelli = const {};
  StreamSubscription<List<EngelKaydi>>? _engelSub;

  @override
  void initState() {
    super.initState();
    final u = _servis.uid;
    if (u != null) {
      _engelSub = EngellemeServisi.kayitlar(u, db: _servis.db).listen(
        (l) => setState(() => _engelli = {for (final k in l) k.uid}),
        onError: (Object e) => debugPrint('Engellenenler okunamadı: $e'),
      );
    }
  }

  @override
  void dispose() {
    _engelSub?.cancel();
    _arama.dispose();
    _odak.dispose();
    super.dispose();
  }

  // ── İşlemler ───────────────────────────────────────────────────────────────

  void _git(Widget sayfa) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => sayfa));

  void _istekAc() => _git(NoteRequestScreen(ders: _arama.text.trim()));

  void _mesaj(NoteRequest i) => _git(ChatScreen(
        hedefUserId: i.userId,
        teklifMesaj: 'Merhaba, "${i.dersAdi}" için not isteğini gördüm. ',
      ));

  Future<void> _sil(NoteRequest i) async {
    final evet = await kampusOnay(
      context,
      baslik: 'İsteği sil?',
      mesaj: i.isKarsilandi
          ? '"${i.dersAdi}" isteğin listeden kalkar. Paylaşılan not silinmez.'
          : '"${i.dersAdi}" isteğin listeden kalkar; artık kimse göremez.',
      onay: 'Sil',
      tehlikeli: true,
      ikon: Icons.delete_outline_rounded,
    );
    if (!evet) return;
    try {
      final ulasti = await _servis.sil(i.id);
      KampusToast.bilgi(
        'İsteğin silindi',
        mesaj: ulasti ? null : 'Bağlantın yavaş; internet gelince tamamlanacak.',
      );
    } catch (e) {
      KampusToast.hata('İstek silinemedi', mesaj: DostcaHata.metin(e));
    }
  }

  NoteRequestCard _kart(NoteRequest i) {
    final benim = i.userId == _servis.uid;
    final notId = i.karsilayanNoteId;
    return NoteRequestCard(
      key: ValueKey(i.id),
      request: i,
      benim: benim,
      onKarsila: () => _git(NotPaylasEkrani(istek: i)),
      onMesaj: () => _mesaj(i),
      onSil: () => _sil(i),
      onProfil: () => _git(ProfileScreen(userId: i.userId)),
      onNotuAc: notId == null ? null : () => _git(NotDetayEkrani(notId: notId)),
    );
  }

  // ── Ekran ──────────────────────────────────────────────────────────────────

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
            'Not İstekleri',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(106),
            child: Column(
              children: [
                _aramaAlani(),
                EsitYazi(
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
                  tabs: [
                    for (final s in _sekmeler)
                      Tab(height: 46, child: _SekmeAdi(s)),
                  ],
                ),
                ),
              ],
            ),
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _istekAc,
          backgroundColor: const Color(0xFF4F46E5),
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded, size: 21),
          label: const Text(
            'İstek aç',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
        body: TabBarView(
          children: [
            _IstekSekmesi(
              key: const PageStorageKey('bekleyen'),
              kaynak: (sinir) =>
                  _servis.istekler(karsilanan: false, sinir: sinir),
              aranan: _arama.text,
              engelli: _engelli,
              kart: _kart,
              ust: const Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: KampusIpucu(
                  baslik: 'Elinde bu notlardan biri var mı?',
                  mesaj:
                      '"Bende var"a dokunup notunu paylaş; isteyene biz haber verelim.',
                  ton: KampusTon.ipucu,
                  ikon: Icons.volunteer_activism_rounded,
                  hatirlaAnahtari: 'notlar.istekler.bende_var',
                  yogun: true,
                ),
              ),
              bosBaslik: 'Bekleyen istek yok',
              bosMesaj: 'Aradığın bir not varsa ilk isteği sen aç.',
              istekAc: _istekAc,
            ),
            _IstekSekmesi(
              key: const PageStorageKey('karsilanan'),
              kaynak: (sinir) =>
                  _servis.istekler(karsilanan: true, sinir: sinir),
              aranan: _arama.text,
              engelli: _engelli,
              kart: _kart,
              bosBaslik: 'Henüz karşılanan istek yok',
              bosMesaj:
                  'Bir isteğe not paylaşıldığında burada görünür, herkes yararlanır.',
            ),
            _IstekSekmesi(
              key: const PageStorageKey('isteklerim'),
              kaynak: (sinir) => _servis.isteklerim(sinir: sinir),
              aranan: _arama.text,
              engelli: const {},
              kart: _kart,
              bosBaslik: 'Henüz istek açmadın',
              bosMesaj:
                  'Aradığın dersi yaz; notu olan biri paylaşınca sana haber verelim.',
              istekAc: _istekAc,
            ),
          ],
        ),
      ),
    );
  }

  Widget _aramaAlani() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: SizedBox(
          height: 46,
          child: TextField(
            controller: _arama,
            focusNode: _odak,
            onChanged: (_) => setState(() {}),
            onTapOutside: (_) => _odak.unfocus(),
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: 15, color: context.kcText),
            decoration: InputDecoration(
              hintText: 'Ders ya da bölüm ara',
              hintStyle: TextStyle(color: context.kcMuted, fontSize: 14.5),
              prefixIcon:
                  Icon(Icons.search_rounded, color: context.kcSub, size: 21),
              suffixIcon: _arama.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Temizle',
                      icon: Icon(Icons.close_rounded,
                          size: 19, color: context.kcSub),
                      onPressed: () => setState(_arama.clear),
                    ),
              filled: true,
              fillColor: context.kcAlan,
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.accent, width: 1.4),
              ),
            ),
          ),
        ),
      );
}

class _SekmeAdi extends StatelessWidget {
  const _SekmeAdi(this.ad);
  final String ad;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(ad, maxLines: 1));
}

/// Bir sekmenin canlı listesi. Kaynağını ilk açıldığında kurar ve sekmeler
/// arasında gezerken korur; sorun olursa yeniden bağlanabilir.
class _IstekSekmesi extends StatefulWidget {
  const _IstekSekmesi({
    super.key,
    required this.kaynak,
    required this.aranan,
    required this.engelli,
    required this.kart,
    required this.bosBaslik,
    required this.bosMesaj,
    this.istekAc,
    this.ust,
  });

  final Stream<List<NoteRequest>> Function(int sinir) kaynak;
  final String aranan;
  final Set<String> engelli;
  final Widget Function(NoteRequest) kart;
  final String bosBaslik;
  final String bosMesaj;
  final VoidCallback? istekAc;
  final Widget? ust;

  @override
  State<_IstekSekmesi> createState() => _IstekSekmesiState();
}

class _IstekSekmesiState extends State<_IstekSekmesi>
    with AutomaticKeepAliveClientMixin {
  static const _adim = 60;

  int _sinir = _adim;
  late Stream<List<NoteRequest>> _akis = widget.kaynak(_sinir);

  @override
  bool get wantKeepAlive => true;

  void _bagla() => setState(() => _akis = widget.kaynak(_sinir));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return StreamBuilder<List<NoteRequest>>(
      stream: _akis,
      builder: (context, s) {
        final hepsi = s.data;
        if (hepsi == null) {
          if (s.hasError) {
            return KampusDurumSayfasi(
              child: KampusDurum.hata(
                hata: s.error,
                baslik: 'İstekler yüklenemedi',
                tekrar: _bagla,
              ),
            );
          }
          return const IskeletListesi(
            satir: _IstekIskeleti(),
            adet: 4,
            dolgu: EdgeInsets.only(top: 8),
          );
        }

        final aranan = widget.aranan.trim();
        final liste = [
          for (final i in hepsi)
            if (!widget.engelli.contains(i.userId) && i.eslesir(aranan)) i,
        ];
        final dahaVar = hepsi.length >= _sinir;

        if (liste.isEmpty && !dahaVar) {
          return KampusDurumSayfasi(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 56),
              child: KampusDurum(
                ikon: aranan.isEmpty
                    ? Icons.campaign_rounded
                    : Icons.manage_search_rounded,
                baslik: aranan.isEmpty
                    ? widget.bosBaslik
                    : '"$aranan" için istek yok',
                mesaj: aranan.isEmpty ? widget.bosMesaj : null,
                aksiyonEtiketi: widget.istekAc == null ? null : 'İstek aç',
                aksiyonIkonu: Icons.add_rounded,
                aksiyon: widget.istekAc,
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.only(top: 6, bottom: 100),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (widget.ust != null && aranan.isEmpty) widget.ust!,
            for (final i in liste) widget.kart(i),
            if (dahaVar)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () {
                      _sinir += _adim;
                      _bagla();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: context.kcVurgu,
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.expand_more_rounded),
                    label: const Text('Daha eskileri göster'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _IstekIskeleti extends StatelessWidget {
  const _IstekIskeleti();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.kcBord.withValues(alpha: 0.6)),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IskeletKutu(en: 170, boy: 16),
                Spacer(),
                IskeletKutu(en: 52, boy: 24, yaricap: 8),
              ],
            ),
            SizedBox(height: 12),
            IskeletKutu(en: 130, boy: 22, yaricap: 9),
            SizedBox(height: 12),
            IskeletKutu(en: double.infinity, boy: 12),
            SizedBox(height: 18),
            Row(
              children: [
                IskeletKutu(boy: 32, daire: true),
                SizedBox(width: 9),
                IskeletKutu(en: 100, boy: 13),
                Spacer(),
                IskeletKutu(en: 96, boy: 38, yaricap: 12),
              ],
            ),
          ],
        ),
      );
}
