/// Profildeki telefon numarası: denetim ve görünüm.
///
/// Erzurum'da okuyan yabancı öğrenciler de var; başında ülke kodu (+) olan her
/// numara kabul edilir. Türkiye numaraları tek biçimde saklanır.
abstract final class Telefon {
  /// Türkiye cep (5…) ya da sabit (2…–4…) numarası.
  static final _turkiye = RegExp(r'^(?:\+?90|0)?([2-5]\d{9})$');
  static final _uluslararasi = RegExp(r'^(?:\+|00)[1-9]\d{7,14}$');

  static String _sade(String s) => s.replaceAll(RegExp(r'[^0-9+]'), '');

  /// Form denetimi: boş bırakılabilir.
  static String? denetle(String? s) {
    final sade = _sade(s ?? '');
    if (sade.isEmpty || _turkiye.hasMatch(sade) || _uluslararasi.hasMatch(sade)) {
      return null;
    }
    return 'Numarayı 05XX XXX XX XX biçiminde yaz. '
        'Yabancı numaraysa başına + ve ülke kodunu ekle.';
  }

  /// "5551234567", "+90 555 123 45 67" → "0555 123 45 67".
  /// Yabancı numara yazıldığı gibi kalır, yalnızca boşlukları sadeleşir.
  static String bicimle(String s) {
    final no = _turkiye.firstMatch(_sade(s))?.group(1);
    if (no == null) return s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return '0${no.substring(0, 3)} ${no.substring(3, 6)} '
        '${no.substring(6, 8)} ${no.substring(8)}';
  }
}
