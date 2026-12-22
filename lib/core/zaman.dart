/// Geçen süreyi okunur biçimde yazar. Akış, ilan detayı ve notlar aynı dili
/// kullanır.
abstract final class Zaman {
  static const _aylar = [
    'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
    'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
  ];

  /// "az önce", "12 dk önce", "3 sa önce", "dün", "4 gün önce",
  /// "2 hafta önce", "12 Nis", "12 Nis 2025".
  ///
  /// Tarih yoksa (kayıt henüz sunucuya ulaşmadı) ya da saat farkı yüzünden
  /// biraz ilerideyse "az önce".
  static String once(DateTime? t, {DateTime? simdi}) {
    if (t == null) return 'az önce';
    final an = simdi ?? DateTime.now();
    final fark = an.difference(t);
    if (fark.inMinutes < 1) return 'az önce';
    if (fark.inMinutes < 60) return '${fark.inMinutes} dk önce';
    if (fark.inHours < 24) return '${fark.inHours} sa önce';
    // Gün farkı takvime göre: önceki günün akşamı "dün"dür.
    final gun = DateTime(an.year, an.month, an.day)
        .difference(DateTime(t.year, t.month, t.day))
        .inDays;
    if (gun <= 1) return 'dün';
    if (gun < 7) return '$gun gün önce';
    if (gun < 30) return '${gun ~/ 7} hafta önce';
    return tarih(t, simdi: an);
  }

  /// "12 Nis"; başka bir yılsa "12 Nis 2025".
  static String tarih(DateTime t, {DateTime? simdi}) {
    final yil = t.year == (simdi ?? DateTime.now()).year ? '' : ' ${t.year}';
    return '${t.day} ${_aylar[t.month - 1]}$yil';
  }

  static const _uzunAylar = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  /// "Mart 2026'dan beri üye"
  static String uyelik(DateTime t) =>
      "${_uzunAylar[t.month - 1]} ${t.year}'${_ayrilmaEki(t.year)} beri üye";

  /// Yılın okunuşuna uyan ek: 2024'ten, 2026'dan, 2027'den, 2030'dan.
  static String _ayrilmaEki(int yil) => switch (yil % 10) {
        3 || 4 || 5 => 'ten',
        6 || 9 => 'dan',
        0 => switch (yil % 100) {
            10 || 30 || 90 => 'dan',
            40 || 60 => 'tan',
            70 => 'ten',
            _ => 'den', // 20, 50, 80, 2000
          },
        _ => 'den', // 1, 2, 7, 8
      };

  static int _gunFarki(DateTime t, DateTime an) => DateTime.utc(
    an.year, an.month, an.day,
  ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;

  /// Sohbetteki gün başlığı: "Bugün", "Dün", "12 Nisan", "12 Nisan 2025".
  static String gun(DateTime t, {DateTime? simdi}) {
    final an = simdi ?? DateTime.now();
    final fark = _gunFarki(t, an);
    if (fark == 0) return 'Bugün';
    if (fark == 1) return 'Dün';
    final yil = t.year == an.year ? '' : ' ${t.year}';
    return '${t.day} ${_uzunAylar[t.month - 1]}$yil';
  }

  static const _gunler = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar',
  ];

  /// Mesaj listesindeki satır: "14:05", "Dün", "Salı", "12 Nis", "12 Nis 2025".
  static String kisa(DateTime t, {DateTime? simdi}) {
    final an = simdi ?? DateTime.now();
    final fark = _gunFarki(t, an);
    if (fark <= 0) {
      return '${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}';
    }
    if (fark == 1) return 'Dün';
    if (fark < 7) return _gunler[t.weekday - 1];
    return tarih(t, simdi: an);
  }

  /// "12 Nis 2026, 14:05"
  static String tam(DateTime t) =>
      '${t.day} ${_aylar[t.month - 1]} ${t.year}, '
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
