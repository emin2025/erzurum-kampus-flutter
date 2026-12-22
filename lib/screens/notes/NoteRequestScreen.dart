import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_bilgi_formu.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_ortak.dart';
import 'package:erzurum_kampus/notlar/ders_notu.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/not_akisi.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:erzurum_kampus/widgets/form_denetimi.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'NoteRequestCard.dart' show sinavRengi;
import 'NoteRequestFeedScreen.dart';
import 'NoteRequestModel.dart';
import 'NoteRequestService.dart';

/// Not isteği formu. Ders yazılırken o ders için paylaşılmış notlar varsa
/// gösterilir: aranan not belki zaten vardır.
class NoteRequestScreen extends StatefulWidget {
  const NoteRequestScreen({super.key, this.ders = ''});

  /// Aramadan gelindiyse aranan metin ders alanına hazır gelir.
  final String ders;

  @override
  State<NoteRequestScreen> createState() => _NoteRequestScreenState();
}

class _NoteRequestScreenState extends State<NoteRequestScreen> {
  final _form = GlobalKey<FormState>();
  late final _ders = TextEditingController(text: widget.ders);
  final _bolum = TextEditingController();
  final _aciklama = TextEditingController();

  String _donem = '';
  String _sinav = NoteRequest.sinavTipleri.first;
  bool _gonderiliyor = false;

  /// Yazılan ders için paylaşılmış notlar.
  final _benzerler = NotAkisi(sayfaBoyu: 4, olaylariDinle: false);
  Timer? _gecikme;

  @override
  void initState() {
    super.initState();
    _bolumuDoldur();
    if (widget.ders.trim().length >= 3) _benzerler.ara(widget.ders);
  }

  @override
  void dispose() {
    _gecikme?.cancel();
    _benzerler.dispose();
    _ders.dispose();
    _bolum.dispose();
    _aciklama.dispose();
    super.dispose();
  }

  Future<void> _bolumuDoldur() async {
    try {
      final p = await NotServisi.instance.profilim();
      if (mounted && _bolum.text.isEmpty) _bolum.text = p.bolum;
    } catch (_) {
      // Okunamazsa alan boş kalır; kullanıcı doldurur.
    }
  }

  void _dersDegisti(String metin) {
    _gecikme?.cancel();
    if (metin.trim().length < 3) return;
    _gecikme = Timer(
      const Duration(milliseconds: 500),
      () => _benzerler.ara(metin, sessiz: true),
    );
  }

  bool get _doluMu =>
      (_ders.text.trim().isNotEmpty && _ders.text != widget.ders) ||
      _aciklama.text.trim().isNotEmpty;

  Future<void> _geri() async {
    if (_gonderiliyor) return;
    final cik = await kampusOnay(
      context,
      baslik: 'İstekten vazgeç?',
      mesaj: 'Yazdıkların kaydedilmeyecek.',
      onay: 'Vazgeç',
      vazgec: 'Devam et',
      tehlikeli: true,
    );
    if (cik && mounted) Navigator.pop(context);
  }

  Future<void> _gonder() async {
    FocusScope.of(context).unfocus();
    if (!formuDenetle(_form)) {
      KampusToast.uyari('Eksik bilgi var',
          mesaj: 'İşaretli alanlara bir bak.', context: context);
      return;
    }
    setState(() => _gonderiliyor = true);
    final nav = Navigator.of(context);
    void isteklerimiAc() => nav.push(MaterialPageRoute<void>(
          builder: (_) => const NoteRequestFeedScreen(baslangic: 2),
        ));
    try {
      final sonuc = await NoteRequestService.instance.istekAc(
        ders: _ders.text,
        bolum: _bolum.text,
        donem: _donem,
        sinavTipi: _sinav,
        aciklama: _aciklama.text,
      );
      switch (sonuc) {
        case IstekSonucu.acildi || IstekSonucu.sirada:
          KampusToast.basari(
            sonuc == IstekSonucu.acildi
                ? 'İsteğin paylaşıldı'
                : 'İsteğin sırada',
            mesaj: sonuc == IstekSonucu.acildi
                ? 'Notu olan biri paylaşınca sana haber vereceğiz.'
                : 'Bağlantın yavaş; isteğin internet gelince paylaşılacak.',
            aksiyonEtiketi: 'İsteklerim',
            aksiyon: isteklerimiAc,
          );
          if (mounted) nav.pop();
          return;
        case IstekSonucu.zatenVar:
          KampusToast.bilgi(
            'Bu ders için zaten isteğin var',
            mesaj: 'Hâlâ bekliyor; notu olan biri paylaşınca haber vereceğiz.',
            aksiyonEtiketi: 'İsteklerim',
            aksiyon: isteklerimiAc,
          );
        case IstekSonucu.sinirDoldu:
          KampusToast.uyari(
            'Çok fazla bekleyen isteğin var',
            mesaj:
                'Aynı anda en fazla ${NoteRequestService.enFazlaBekleyen} istek '
                'açabilirsin. Artık gerekmeyenleri silebilirsin.',
            aksiyonEtiketi: 'İsteklerim',
            aksiyon: isteklerimiAc,
          );
      }
    } catch (e) {
      debugPrint('Not isteği açılamadı: $e');
      KampusToast.hata('İstek paylaşılamadı', mesaj: DostcaHata.metin(e));
    }
    if (mounted) setState(() => _gonderiliyor = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_ders, _aciklama]),
      builder: (context, child) => PopScope(
        canPop: !_gonderiliyor && !_doluMu,
        onPopInvokedWithResult: (cikti, _) {
          if (!cikti) _geri();
        },
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: context.kcBg,
        appBar: AppBar(
          backgroundColor: context.kcSurf,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Not iste',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        body: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Aradığın dersi yaz. Notu olan biri paylaşınca sana haber verelim.',
                  style: TextStyle(
                      fontSize: 14, height: 1.5, color: context.kcSub),
                ),
                const SizedBox(height: 18),
                AppTextField(
                  controller: _ders,
                  label: 'Ders adı',
                  hint: 'Örn. Veri Yapıları',
                  prefixIcon: Icons.menu_book_rounded,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  maxLength: 60,
                  onChanged: _dersDegisti,
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Hangi dersin notunu aradığını yaz'
                      : null,
                ),
                _BenzerNotlar(akis: _benzerler, ders: _ders),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _bolum,
                  label: 'Bölüm',
                  hint: 'Örn. Bilgisayar Mühendisliği',
                  prefixIcon: Icons.school_rounded,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  maxLength: 60,
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Aynı adlı dersler karışmasın diye gerekli'
                      : null,
                ),
                const SizedBox(height: 22),
                const FormBasligi('Hangi sınav için?'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tip in NoteRequest.sinavTipleri)
                      _SinavCipi(
                        tip: tip,
                        secili: tip == _sinav,
                        onTap: () => setState(() => _sinav = tip),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                const FormBasligi('Ayrıntılar (isteğe bağlı)'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _donem.isEmpty ? null : _donem,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  dropdownColor: context.kcSurf,
                  style: TextStyle(fontSize: 15, color: context.kcText),
                  decoration: notAlanSusu(
                    context,
                    etiket: 'Dönem',
                    ikon: Icons.event_note_rounded,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text('Fark etmez',
                          style: TextStyle(color: context.kcSub)),
                    ),
                    for (final d in NotBilgileri.donemler)
                      DropdownMenuItem(value: d, child: Text(d)),
                  ],
                  onChanged: (v) => _donem = v ?? '',
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _aciklama,
                  label: 'Açıklama',
                  hint: 'Hangi konular, hangi hoca, kaçıncı hafta…',
                  prefixIcon: Icons.notes_rounded,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 500,
                  showCounter: true,
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: context.kcSurf,
            border: Border(
              top: BorderSide(color: context.kcBord.withValues(alpha: 0.5)),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: PrimaryButton(
                label: 'İsteği paylaş',
                icon: Icons.campaign_rounded,
                height: 52,
                isLoading: _gonderiliyor,
                onPressed: _gonder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SinavCipi extends StatelessWidget {
  const _SinavCipi({
    required this.tip,
    required this.secili,
    required this.onTap,
  });
  final String tip;
  final bool secili;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final renk = sinavRengi(tip);
    return Semantics(
      button: true,
      selected: secili,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: secili ? renk : context.kcSurf,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: secili ? renk : context.kcBord),
          ),
          child: Text(
            tip,
            style: TextStyle(
              fontSize: 14,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: secili ? Colors.white : context.kcSub,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Bu ders için paylaşılmış notlar var" — istek açmadan önce bakılabilir.
class _BenzerNotlar extends StatelessWidget {
  const _BenzerNotlar({required this.akis, required this.ders});
  final NotAkisi akis;
  final TextEditingController ders;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([akis, ders]),
        builder: (context, _) {
          final notlar = akis.aramaVar && ders.text.trim().length >= 3
              ? akis.notlar.take(3).toList()
              : const <DersNotu>[];
          return AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: notlar.isEmpty
                ? const SizedBox(width: double.infinity)
                : _kutu(context, notlar),
          );
        },
      );

  Widget _kutu(BuildContext context, List<DersNotu> notlar) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 4),
        decoration: BoxDecoration(
          color: context.kcVurguZemin,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bu notlar işine yarayabilir',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: context.kcVurgu,
              ),
            ),
            const SizedBox(height: 4),
            for (final n in notlar)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => NotDetayEkrani(notId: n.id, ilk: n),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.baslik,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.kcText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        n.satilik ? NotBicim.fiyat(n.fiyat) : 'Ücretsiz',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: n.satilik
                              ? context.kcVurgu
                              : NotRenkleri.ucretsizYazi(context),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 20, color: context.kcMuted),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}
