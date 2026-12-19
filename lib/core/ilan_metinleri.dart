// ─────────────────────────────────────────────────────────────────────────────
//  ilan_metinleri.dart — Bir ilan her ekranda aynı dille konuşsun
//
//  Akış kartı (PostCard), ilan detayı ve sohbetteki ilan kartı fiyatı,
//  kayıp eşyanın yönünü ve sohbetin ilk cümlesini buradan okur. Bir metni
//  değiştirmek istediğinde tek yeri değiştirmen yeter.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/ilan_kurallari.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/Post.dart';

abstract final class IlanMetinleri {
  static final RegExp _rakam = RegExp(r'\d');

  /// Kayıtlı fiyatı okunur hâle getirir: "1500" → "1.500 ₺".
  ///
  /// Fiyat yoksa (boş ya da '-') null döner. Sayıya çevrilemeyen eski
  /// kayıtlar olduğu gibi gösterilir; rakam içeriyorsa sonuna ₺ eklenir
  /// ("1500-2000" → "1500-2000 ₺", "Pazarlıklı" → "Pazarlıklı").
  static String? fiyat(String? kayitli) {
    final ham = kayitli?.trim() ?? '';
    if (ham.isEmpty || ham == '-') return null;
    final tl = IlanKurallari.kayitliFiyatiOku(ham);
    if (tl == null) {
      final tlVar = ham.startsWith('₺') || ham.endsWith('₺');
      return (tlVar || !_rakam.hasMatch(ham)) ? ham : '$ham ₺';
    }
    return '${BinlikAyiriciFormatter.bicimle('$tl')} ₺';
  }

  /// Sohbetteki ilan kartında görünecek fiyat. Kayıp eşyanın fiyatı olmaz.
  static String? sohbetFiyati(Post post) {
    if (post.isBagis) return 'Ücretsiz';
    if (post.isKayipEsya) return null;
    return fiyat(post.fiyat);
  }

  /// İlanın kapak görseli (yoksa null) — sohbetteki ilan kartı için.
  static String? kapakResmi(Post post) {
    final resimler = post.gosterilecekResimler;
    return (resimler != null && resimler.isNotEmpty) ? resimler.first : null;
  }

  /// "Nihat Doğan" / "NİHAT DOĞAN" → "Nihat D."
  ///
  /// Kayıp eşyanın üzerindeki tam isim herkese açık gösterilmez: sahibi
  /// kendini tanır, yabancılar tam adı öğrenemez.
  static String maskeliIsim(String? isim) {
    final ham = isim ?? '';
    // Türkçe harf yoksa (ör. kart: "NIHAT DOGAN") büyük I, noktalı i okunur.
    final duzgun = Turkce.isimFormatla(ham, asciiKaynak: !Turkce.turkceHarfVar(ham));
    final kelimeler = duzgun.split(' ')..removeWhere((k) => k.isEmpty);
    if (kelimeler.isEmpty) return '';
    if (kelimeler.length == 1) return kelimeler.first;
    final soyad = kelimeler.removeLast();
    return '${kelimeler.join(' ')} ${Turkce.buyuk(soyad[0])}.';
  }

  // ── Yaşam döngüsü ─────────────────────────────────────────────────────────

  /// Amacına ulaşan ilanın rozeti: "Satıldı", "Teslim Edildi"…
  static String tamamlandiEtiketi(String? paylasimTuru, String? kayipTuru) =>
      switch ((paylasimTuru, kayipTuru)) {
        ('Kayıp Eşya', 'kaybettim') => 'Bulundu',
        ('Kayıp Eşya', _) => 'Sahibine Ulaştı',
        ('Bağış', _) => 'Teslim Edildi',
        _ => 'Satıldı',
      };

  /// İlan sahibinin menüsündeki eylem: "Satıldı olarak işaretle".
  static String tamamlaEylemi(String? paylasimTuru, String? kayipTuru) =>
      switch ((paylasimTuru, kayipTuru)) {
        ('Kayıp Eşya', 'kaybettim') => 'Bulundu olarak işaretle',
        ('Kayıp Eşya', _) => 'Sahibine ulaştı olarak işaretle',
        ('Bağış', _) => 'Teslim edildi olarak işaretle',
        _ => 'Satıldı olarak işaretle',
      };

  /// Tamamlanan ilanın detayında ziyaretçiye gösterilen başlık.
  static String tamamlandiBasligi(String? paylasimTuru, String? kayipTuru) =>
      switch ((paylasimTuru, kayipTuru)) {
        ('Kayıp Eşya', 'kaybettim') => 'Bu eşya bulundu',
        ('Kayıp Eşya', _) => 'Bu eşya sahibine ulaştı',
        ('Bağış', _) => 'Bu bağış teslim edildi',
        _ => 'Bu ürün satıldı',
      };

  /// İlan tamamlandı yapılınca gösterilen tebrik.
  static ({String baslik, String mesaj}) tamamlandiTebrigi(
    String? paylasimTuru,
    String? kayipTuru,
  ) =>
      switch ((paylasimTuru, kayipTuru)) {
        ('Kayıp Eşya', 'kaybettim') => (
            baslik: 'Çok sevindik! 🎉',
            mesaj: 'Eşyanın bulunduğunu işaretledin. İlan akıştan kalktı; '
                'yardım eden herkese teşekkürler.',
          ),
        ('Kayıp Eşya', _) => (
            baslik: 'Harikasın! 🙌',
            mesaj: 'Eşya sahibine ulaştı olarak işaretlendi. İyiliğin için '
                'çok teşekkürler.',
          ),
        ('Bağış', _) => (
            baslik: 'Ellerine sağlık 💚',
            mesaj: 'Bağışın "Teslim Edildi" olarak işaretlendi. Akıştan kalktı, '
                'profilinde görünmeye devam edecek.',
          ),
        _ => (
            baslik: 'Hayırlı olsun! 🎉',
            mesaj: 'İlanın "Satıldı" olarak işaretlendi. Akıştan kalktı, '
                'profilinde görünmeye devam edecek.',
          ),
      };

  /// Sohbeti ilanın türüne uygun, sıcak bir ilk cümleyle başlatır.
  ///
  /// Mesaj gönderilmez, yalnızca yazma alanına konur; kullanıcı dilediği
  /// gibi değiştirebilir. İkinci el ilanlarda (teklif akışı var) ve yönü
  /// bilinmeyen eski kayıp ilanlarında null döner.
  static String? ilkMesaj(Post post) {
    if (post.bulunanEsya) {
      return 'Merhaba 👋 Sanırım bu eşya benim. Tarif edeyim: ';
    }
    if (post.kaybolanEsya) {
      return 'Merhaba 👋 Sanırım eşyanı gördüm. ';
    }
    if (post.isBagis) {
      return 'Merhaba 👋 İlanındaki eşya hâlâ duruyor mu? Almak isterim. ';
    }
    return null;
  }
}
