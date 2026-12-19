// ─────────────────────────────────────────────────────────────────────────────
//  ilan_kurallari.dart — İlan verme kuralları (tek kaynak)
//
//  Ekran (NewPostScreen) ve servis (PostUploadService) aynı sınırları buradan
//  okur. Hata metinleri kullanıcıya doğrudan gösterilir: kısa, nazik ve
//  ne yapması gerektiğini söyleyen cümleler.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:erzurum_kampus/core/turkce.dart';

abstract final class IlanKurallari {
  // ── Medya ────────────────────────────────────────────────────────────────
  static const int enFazlaFotograf  = 10;
  static const int enFazlaVideo     = 2;
  static const int enBuyukVideoMb   = 100;
  static const int fotografGenislik = 1920; // seçimde yeniden boyutlandırma
  static const int fotografKalite   = 82;

  // ── Metin alanları ───────────────────────────────────────────────────────
  static const int konumEnAz       = 3;
  static const int konumEnFazla    = 80;
  static const int aciklamaEnAz    = 10;
  static const int aciklamaEnFazla = 350;
  static const int sahipAdiEnFazla = 50;

  // ── Fiyat (tam TL) ───────────────────────────────────────────────────────
  static const int fiyatEnAz    = 1;
  static const int fiyatEnFazla = 1000000;

  // ── Etiketler ────────────────────────────────────────────────────────────
  static const int etiketEnFazla        = 10;
  static const int etiketUzunlukEnFazla = 24;

  static final RegExp _isimKarakterleri =
      RegExp(r"^[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû' \-]+$");
  static final RegExp _harf = RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşüÂÎÛâîû]');

  // ══════════════════════════════════════════════════════════════════════════
  //  Alan doğrulamaları — geçerliyse null, değilse kullanıcıya gösterilecek metin
  // ══════════════════════════════════════════════════════════════════════════

  static String? konumHatasi(String konum) {
    final k = Turkce.sadelestir(konum);
    if (k.isEmpty) return 'Konumu yazar mısın? Ör: ETÜ Kütüphane';
    if (k.length < konumEnAz) return 'Konum biraz kısa kaldı, biraz daha açar mısın?';
    if (k.length > konumEnFazla) return 'Konum en fazla $konumEnFazla karakter olabilir.';
    return null;
  }

  static String? aciklamaHatasi(String aciklama) {
    final a = aciklama.trim();
    if (a.isEmpty) return 'Kısa bir açıklama ekler misin?';
    if (a.length < aciklamaEnAz) {
      return 'Biraz daha detay ekler misin? (en az $aciklamaEnAz karakter)';
    }
    if (a.length > aciklamaEnFazla) {
      return 'Açıklama en fazla $aciklamaEnFazla karakter olabilir.';
    }
    return null;
  }

  /// [girdi] kullanıcının yazdığı biçimli metin olabilir ("1.500").
  static String? fiyatHatasi(String girdi) {
    final fiyat = fiyatSayi(girdi);
    if (fiyat == null) return 'Fiyatı yazar mısın?';
    if (fiyat < fiyatEnAz || fiyat > fiyatEnFazla) {
      return 'Geçerli bir fiyat girer misin? (1 ₺ – 1.000.000 ₺)';
    }
    return null;
  }

  /// Kayıp eşyanın üzerindeki isim — boş bırakılabilir.
  static String? sahipAdiHatasi(String ad) {
    final a = Turkce.sadelestir(ad);
    if (a.isEmpty) return null;
    if (!_isimKarakterleri.hasMatch(a)) return 'İsimde yalnızca harf kullanabilirsin.';
    if (_harf.allMatches(a).length < 2) return 'İsim en az 2 harf olmalı.';
    if (a.length > sahipAdiEnFazla) return 'İsim en fazla $sahipAdiEnFazla karakter olabilir.';
    return null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  Dönüştürücüler
  // ══════════════════════════════════════════════════════════════════════════

  /// "1.500" / "1500" / "1 500 ₺" → 1500. Rakam yoksa null.
  static int? fiyatSayi(String girdi) {
    final rakamlar = girdi.replaceAll(RegExp(r'[^0-9]'), '');
    if (rakamlar.isEmpty) return null;
    if (rakamlar.length > 9) return null; // taşmayı önle
    return int.parse(rakamlar);
  }

  /// Firestore'daki eski fiyat metnini tam TL'ye çevirir:
  /// "1500" → 1500, "250.50" → 251, "1.500" (binlik) → 1500, "-" → null.
  static int? kayitliFiyatiOku(String? kayit) {
    final v = kayit?.replaceAll('₺', '').replaceAll('TL', '').trim() ?? '';
    if (v.isEmpty || v == '-') return null;
    // Nokta + tam 3 hane → binlik ayıracı ("1.500", "12.000.000")
    if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(v)) return fiyatSayi(v);
    final ondalik = double.tryParse(v.replaceAll(',', '.'));
    return ondalik?.round();
  }

  /// Kullanıcının yazdığı etiket metnini temizler:
  /// "#Samsung, laptop , ,Oyun   Konsolu, samsung" → [samsung, laptop, oyun konsolu]
  static List<String> etiketleriAyikla(String ham) {
    final sonuc = <String>[];
    for (final parca in ham.split(RegExp(r'[,#\n]'))) {
      var etiket = Turkce.sadelestir(Turkce.kucuk(parca));
      if (etiket.isEmpty) continue;
      if (etiket.length > etiketUzunlukEnFazla) {
        etiket = etiket.substring(0, etiketUzunlukEnFazla).trim();
      }
      if (!sonuc.contains(etiket)) sonuc.add(etiket);
      if (sonuc.length == etiketEnFazla) break;
    }
    return sonuc;
  }
}
