import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// KVKK Aydınlatma Metni'nin yayınlandığı adres.
const kAydinlatmaMetniUrl =
    'https://emin2025.github.io/#kvkk';

/// Aydınlatma Metni'ni uygulama içi tarayıcıda açar.
Future<void> openAydinlatmaMetni() async {
  final uri = Uri.parse(kAydinlatmaMetniUrl);
  for (final mod in const [
    LaunchMode.inAppBrowserView,
    LaunchMode.externalApplication,
  ]) {
    try {
      if (await launchUrl(uri, mode: mod)) return;
    } catch (e) {
      debugPrint('Aydınlatma Metni açılamadı ($mod): $e');
    }
  }
  KampusToast.uyari(
    'Sayfa açılamadı',
    mesaj: 'İnternetini kontrol edip yeniden dener misin?',
  );
}

/// Kişiselleştirilmiş reklam için KVKK açık rızasını yönetir.
///
/// Rıza verilmedikçe (veya henüz sorulmadıysa) reklamlar
/// kişiselleştirilmemiş olarak istenir.
class AdConsentService {
  AdConsentService._();
  static final instance = AdConsentService._();

  static const _key = 'kisisellestirilmis_reklam_rizasi';

  /// null: henüz sorulmadı, true: rıza verildi, false: reddedildi.
  bool? _consent;

  bool get hasAsked => _consent != null;
  bool get personalizedAllowed => _consent == true;

  /// main() içinde await ile çağrılmalı.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _consent = prefs.getBool(_key);
  }

  Future<void> setConsent(bool value) async {
    _consent = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }

  /// Tüm reklam istekleri bunu kullanmalı.
  AdRequest buildRequest() =>
      AdRequest(nonPersonalizedAds: !personalizedAllowed);

  /// Daha önce sorulmadıysa rıza penceresini bir kez gösterir.
  Future<void> askOnceIfNeeded(BuildContext context) async {
    if (hasAsked) return;
    await showConsentDialog(context);
  }

  /// Rıza penceresini gösterir. İlk soruda pencere seçim yapılmadan
  /// kapatılırsa rıza verilmemiş sayılır; menüden açılıp seçim yapılmadan
  /// kapatılırsa önceki tercih aynen kalır.
  Future<void> showConsentDialog(BuildContext context) async {
    final onceki = _consent;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reklam Tercihleri'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Erzurum Kampüs ücretsizdir ve reklamlarla desteklenir.\n\n'
                'İzin verirseniz, reklam kimliğiniz ve cihaz bilgileriniz '
                'Google AdMob tarafından (yurt dışında) size ilgi alanlarınıza '
                'göre reklam göstermek amacıyla işlenir.\n\n'
                'İzin vermezseniz de uygulamayı aynı şekilde kullanabilirsiniz; '
                'yalnızca kişiselleştirilmemiş reklamlar görürsünüz. '
                'Tercihinizi dilediğiniz zaman menüdeki "Reklam Tercihleri" '
                'bölümünden değiştirebilirsiniz.',
              ),
              if (onceki != null) ...[
                const SizedBox(height: 12),
                Text(
                  onceki
                      ? 'Şu anki tercihiniz: izin verdiniz.'
                      : 'Şu anki tercihiniz: izin vermediniz.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
              const SizedBox(height: 12),
              GestureDetector(
                onTap: openAydinlatmaMetni,
                child: Text(
                  'Aydınlatma Metni',
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.primary,
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İzin Vermiyorum'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('İzin Veriyorum'),
          ),
        ],
      ),
    );
    if (result == null && onceki != null) return;
    await setConsent(result == true);
    if (onceki != null && result != onceki) {
      KampusToast.basari(
        'Tercihin kaydedildi',
        mesaj: result == true
            ? 'İlgi alanlarına göre reklam görebilirsin.'
            : 'Artık yalnızca genel reklamlar görürsün.',
      );
    }
  }
}
