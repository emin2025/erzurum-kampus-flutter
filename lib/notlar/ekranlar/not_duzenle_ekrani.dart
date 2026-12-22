import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/form_denetimi.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:flutter/material.dart';

import '../bilesenler/not_bilgi_formu.dart';
import '../bilesenler/not_ortak.dart';
import '../ders_notu.dart';
import '../not_servisi.dart';

/// Notun bilgilerini ve (satılıksa) fiyatını düzenler. Dosyalar ve paylaşım
/// türü değişmez: alıcıların erişimi bozulmasın.
class NotDuzenleEkrani extends StatefulWidget {
  const NotDuzenleEkrani({super.key, required this.not});
  final DersNotu not;

  @override
  State<NotDuzenleEkrani> createState() => _NotDuzenleEkraniState();
}

class _NotDuzenleEkraniState extends State<NotDuzenleEkrani> {
  final _form = GlobalKey<FormState>();
  late final NotBilgileri _b = NotBilgileri(
    baslik: widget.not.baslik,
    ders: widget.not.ders,
    bolum: widget.not.bolum,
    universite: widget.not.universite,
    aciklama: widget.not.aciklama,
    donem: widget.not.donem,
    etiketler: widget.not.etiketler,
    fiyat: widget.not.fiyat,
  );
  bool _kaydediliyor = false;

  @override
  void dispose() {
    _b.dispose();
    super.dispose();
  }

  Map<String, dynamic> _degisenler() {
    final n = widget.not;
    final yeni = <String, dynamic>{
      'baslik': _b.baslik.text.trim(),
      'ders': _b.ders.text.trim(),
      'bolum': _b.bolum.text.trim(),
      'universite': _b.universite.text.trim(),
      'aciklama': _b.aciklama.text.trim(),
      'donem': _b.donem,
      'etiketler': _b.etiketler,
      if (n.satilik) 'fiyat': _b.fiyatDegeri,
      // Eski sürüm fotoğraf notunun metnini "icerik"ten okur.
      if (n.fotografli) 'icerik': _b.aciklama.text.trim(),
    };
    final eski = <String, dynamic>{
      'baslik': n.baslik,
      'ders': n.ders,
      'bolum': n.bolum,
      'universite': n.universite,
      'aciklama': n.aciklama,
      'donem': n.donem,
      'etiketler': n.etiketler,
      if (n.satilik) 'fiyat': n.fiyat,
      if (n.fotografli) 'icerik': n.icerik ?? '',
    };
    yeni.removeWhere((k, v) {
      final e = eski[k];
      if (v is List && e is List) {
        return v.length == e.length && v.indexed.every((p) => e[p.$1] == p.$2);
      }
      return v == e;
    });
    return yeni;
  }

  Future<void> _kaydet() async {
    FocusScope.of(context).unfocus();
    _b.etiketiTamamla();
    if (!formuDenetle(_form)) {
      KampusToast.uyari('Eksik ya da hatalı alan var', context: context);
      return;
    }
    final alanlar = _degisenler();
    if (alanlar.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      final ulasti = await NotServisi.instance.guncelle(widget.not.id, alanlar);
      KampusToast.basari(
        'Değişiklikler kaydedildi',
        mesaj: ulasti
            ? null
            : 'Bağlantın yavaş; internet gelince tamamlanacak.',
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _kaydediliyor = false);
      KampusToast.hata(
        'Kaydedilemedi',
        mesaj: DostcaHata.metin(e),
        context: context,
      );
    }
  }

  /// Kaydedilmemiş değişiklik varken geri basılırsa önce sorulur.
  Future<void> _geri() async {
    if (_kaydediliyor) return;
    final cik = await notOnayi(
      context,
      baslik: 'Değişiklikler kaydedilmedi',
      mesaj: 'Şimdi çıkarsan yaptığın değişiklikler kaybolur.',
      onay: 'Kaydetmeden çık',
      vazgec: 'Düzenlemeye dön',
      tehlikeli: true,
      ikon: Icons.edit_off_rounded,
    );
    if (cik && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _b,
      builder: (context, child) => PopScope(
        canPop: !_kaydediliyor && _degisenler().isEmpty,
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
            'Notu düzenle',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.not.satilik) ...[
                  NotFiyatAlani(bilgi: _b),
                  const SizedBox(height: 20),
                ],
                NotBilgiFormu(bilgi: _b),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: context.kcSub,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Dosyalar ve paylaşım türü değiştirilemez; notu alanların erişimi '
                        'bozulmasın diye. Farklı bir dosya paylaşmak için yeni not oluştur.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: context.kcSub,
                        ),
                      ),
                    ),
                  ],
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
              child: NotButonu(
                etiket: 'Kaydet',
                ikon: Icons.check_rounded,
                yukleniyor: _kaydediliyor,
                onPressed: _kaydet,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
