import 'package:cloud_functions/cloud_functions.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  KodServisi — 6 haneli e-posta kodları (sunucu: functions/dogrulama_kodu.js)
//
//  Kodu sunucu üretir ve erzurumkampus@gmail.com adresinden gönderir. Uygulama
//  yalnızca kodu ister, kullanıcının yazdığını kontrol ettirir ve şifre
//  yenilemede yeni şifreyi iletir.
// ─────────────────────────────────────────────────────────────────────────────

/// Kodun ne için istendiği.
enum KodAmaci {
  /// Kayıttan sonra e-posta adresinin doğrulanması.
  dogrulama,

  /// "Şifremi unuttum": kod → yeni şifre.
  sifre,
}

enum KodHatasiTuru {
  /// Kısa süre içinde çok istek; [KodHatasi.bekle] saniye sonra tekrar.
  bekle,

  /// Kodun süresi doldu; yeni kod istenmeli.
  sureDoldu,

  /// Çok fazla yanlış deneme; yeni kod istenmeli.
  kilit,

  /// Bekleyen kod yok (kullanılmış ya da hiç istenmemiş).
  yok,

  /// Sunucuya ulaşılamadı ya da e-posta gönderilemedi. Kod akışı henüz
  /// yayında değilse de bu döner; giriş ekranı eski bağlantı yöntemine düşer.
  ulasilamiyor,

  /// Kod (şifre yenilemede) doğru değil.
  yanlis,

  /// Geçersiz istek (bozuk adres, kısa şifre).
  gecersiz,

  /// Bu e-postayla kayıtlı hesap yok; kod gönderilmez.
  hesapYok,
}

class KodHatasi implements Exception {
  const KodHatasi(this.tur, {this.bekle});

  final KodHatasiTuru tur;

  /// [KodHatasiTuru.bekle] için kalan saniye.
  final int? bekle;

  /// Kullanıcıya gösterilecek kısa açıklama.
  String get mesaj => switch (tur) {
    KodHatasiTuru.bekle =>
      bekle != null && bekle! > 90
          ? 'Çok fazla kod istendi. Biraz sonra tekrar dene.'
          : 'Yeni kod için ${bekle ?? 30} sn bekle.',
    KodHatasiTuru.sureDoldu => 'Kodun süresi doldu. Yeni kod iste.',
    KodHatasiTuru.kilit => 'Çok fazla yanlış deneme. Yeni kod iste.',
    KodHatasiTuru.yok => 'Bu kod artık geçerli değil. Yeni kod iste.',
    KodHatasiTuru.ulasilamiyor =>
      'Şu an kod gönderemiyoruz. Bağlantını kontrol edip tekrar dene.',
    KodHatasiTuru.yanlis => 'Bu kod doğru değil.',
    KodHatasiTuru.gecersiz => 'Bilgileri kontrol edip tekrar dene.',
    KodHatasiTuru.hesapYok =>
      'Bu e-postayla kayıtlı bir hesap yok. Adresi kontrol et ya da kayıt ol.',
  };

  /// Yeni kod istemek gerekiyor mu?
  bool get yeniKodGerekli =>
      tur == KodHatasiTuru.sureDoldu ||
      tur == KodHatasiTuru.kilit ||
      tur == KodHatasiTuru.yok;

  @override
  String toString() => mesaj;
}

/// Kontrolün sonucu: doğru ya da yanlış (kalan hak ile).
class KodKontrolu {
  const KodKontrolu({required this.dogru, this.kalan});
  final bool dogru;
  final int? kalan;
}

class KodServisi {
  KodServisi({FirebaseFunctions? fonksiyonlar}) : _fonksiyonlar = fonksiyonlar;

  static final instance = KodServisi();

  final FirebaseFunctions? _fonksiyonlar;

  /// Fonksiyonlar Firestore'un yanında, Avrupa'da çalışıyor.
  FirebaseFunctions get _f =>
      _fonksiyonlar ?? FirebaseFunctions.instanceFor(region: 'europe-west1');

  static const _zamanAsimi = Duration(seconds: 20);

  Future<Map<String, dynamic>> _cagir(
    String ad,
    Map<String, Object?> veri,
  ) async {
    try {
      final sonuc = await _f
          .httpsCallable(
            ad,
            options: HttpsCallableOptions(timeout: _zamanAsimi),
          )
          .call<Object?>(veri);
      final d = sonuc.data;
      return d is Map ? Map<String, dynamic>.from(d) : const {};
    } on FirebaseFunctionsException catch (e) {
      throw cevir(e.code, e.details);
    } catch (_) {
      throw const KodHatasi(KodHatasiTuru.ulasilamiyor);
    }
  }

  /// Sunucu hata kodunu uygulamanın hata türüne çevirir.
  static KodHatasi cevir(String kod, Object? ayrinti) {
    int? bekle;
    if (ayrinti is Map && ayrinti['bekle'] is num) {
      bekle = (ayrinti['bekle'] as num).ceil();
    }
    return switch (kod) {
      'resource-exhausted' =>
        bekle != null
            ? KodHatasi(KodHatasiTuru.bekle, bekle: bekle)
            : const KodHatasi(KodHatasiTuru.kilit),
      // Yavaş bağlantıda istek zaman aşımına uğrayınca Firebase de aynı kodu
      // üretir; kodun süresinin dolduğunu yalnızca sunucunun notu gösterir.
      'deadline-exceeded'
          when ayrinti is Map && ayrinti['neden'] == 'sure' =>
        const KodHatasi(KodHatasiTuru.sureDoldu),
      'not-found' => const KodHatasi(KodHatasiTuru.yok),
      'permission-denied' => const KodHatasi(KodHatasiTuru.yanlis),
      'invalid-argument' => const KodHatasi(KodHatasiTuru.gecersiz),
      'failed-precondition'
          when ayrinti is Map && ayrinti['neden'] == 'hesapYok' =>
        const KodHatasi(KodHatasiTuru.hesapYok),
      _ => const KodHatasi(KodHatasiTuru.ulasilamiyor),
    };
  }

  /// Kodu gönderir; yeniden göndermek için beklenecek saniyeyi döner.
  ///
  /// Fonksiyon henüz yayında değilse sunucu "not-found" döner; gönderimde
  /// bu, "kod yok" değil "ulaşılamıyor" demektir.
  Future<int> gonder(String eposta, KodAmaci amac) async {
    try {
      final d = await _cagir('dogrulamaKoduGonder', {
        'eposta': eposta.trim(),
        'amac': amac.name,
      });
      return (d['bekle'] as num?)?.toInt() ?? 30;
    } on KodHatasi catch (e) {
      if (e.tur == KodHatasiTuru.yok) {
        throw const KodHatasi(KodHatasiTuru.ulasilamiyor);
      }
      rethrow;
    }
  }

  Future<KodKontrolu> kontrolEt(
    String eposta,
    KodAmaci amac,
    String kod,
  ) async {
    final d = await _cagir('dogrulamaKoduKontrol', {
      'eposta': eposta.trim(),
      'amac': amac.name,
      'kod': kod,
    });
    return KodKontrolu(
      dogru: d['dogru'] == true,
      kalan: (d['kalan'] as num?)?.toInt(),
    );
  }

  /// Kod doğrulandıktan sonra yeni şifreyi kaydeder.
  Future<void> sifreyiYenile(
    String eposta,
    String kod,
    String yeniSifre,
  ) async {
    await _cagir('sifreyiYenile', {
      'eposta': eposta.trim(),
      'kod': kod,
      'yeniSifre': yeniSifre,
    });
  }
}
