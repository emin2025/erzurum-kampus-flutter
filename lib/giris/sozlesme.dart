import 'package:erzurum_kampus/services/legal_service.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:flutter/material.dart';

/// Kullanıcı sözleşmesi penceresi.
///
/// Kayıt olurken onay ister (`true` / `false` döner). Menüden yalnızca okumak
/// için açılır; orada [onayIste] kapalıdır ve tek düğme "Kapat"tır.
class ContractDialog extends StatelessWidget {
  const ContractDialog({super.key, this.onayIste = true});

  final bool onayIste;

  static const _contractText =
      'KULLANICI SÖZLEŞMESİ VE YASAL SORUMLULUK BEYANI\n\n'
      '1. Taraflar ve Amaç\n'
      'Bu uygulama, öğrencilerin iletişim kurmasını sağlayan bir platformdur. '
      'Uygulama yönetimi yalnızca yer sağlayıcı konumundadır.\n\n'
      '2. Kabul Edilemez İçerik ve Sıfır Tolerans\n'
      'Uygulamada aşağıdaki içeriklere ve davranışlara kesinlikle tolerans gösterilmez:\n'
      '• Hakaret, tehdit, taciz veya zorbalık içeren paylaşımlar\n'
      '• Müstehcen, şiddet veya nefret söylemi barındıran içerikler\n'
      '• Spam, yanıltıcı bilgi veya dolandırıcılık amaçlı ilanlar\n'
      '• Başkalarının kişisel bilgilerini izinsiz paylaşmak\n'
      '• Telif hakkı ihlali veya sahte kimlikle işlem yapmak\n\n'
      'Bu tür içerik bildirimleri 24 saat içinde değerlendirilir; '
      'ihlal tespit edildiğinde içerik kaldırılır ve hesap askıya alınır.\n\n'
      '3. İçerik Denetimi\n'
      'Uygulama, kullanıcılara içerikleri şikayet etme ve diğer kullanıcıları '
      'engelleme araçları sunar. Şikayet edilen içerikler ve kullanıcılar '
      'uygulama ekibi tarafından incelenir.\n\n'
      '4. Paylaşım Sorumluluğu\n'
      'Kullanıcı, uygulama içerisinde oluşturduğu profil, paylaştığı gönderi '
      've diğer tüm içeriklerin doğruluğundan bizzat sorumludur.\n\n'
      '5. Yasal Beyan\n'
      'Kullanıcı;\n'
      '• Yaptığı paylaşımların Türkiye Cumhuriyeti yasalarına aykırı olmayacağını,\n'
      '• Kişileri veya kurumları hedef alan, hakaret içeren veya suç teşkil eden '
      'içerikler paylaşmayacağını,\n'
      '• Bu tür bir paylaşım yapması durumunda doğacak tüm maddi, manevi, hukuki '
      've cezai sorumluluğun tamamen kendisine ait olduğunu,\n'
      '• Olası bir yasal süreçte, yetkili mercilerin talebi halinde uygulama '
      'yönetiminin kullanıcının kayıt bilgilerini ve uygulamada tutulan '
      'kayıtları bu mercilerle paylaşacağını\n'
      'peşinen kabul ve beyan eder.\n\n'
      '6. Yaptırım\n'
      'Kurallara uymayan kullanıcıların hesapları uyarı yapılmaksızın süresiz '
      'olarak kapatılıp yasal süreçlere tabi tutulacaktır.\n\n'
      '7. Kişisel Veriler\n'
      'Kişisel verileriniz, 6698 sayılı KVKK kapsamında hazırlanan '
      'Aydınlatma Metni\'nde belirtilen amaçlarla işlenir. Aydınlatma '
      'Metni\'ne aşağıdaki bağlantıdan ulaşabilirsiniz.';

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Başlık
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.kcVurguZemin,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.gavel_rounded,
                    size: 20,
                    color: context.kcVurgu,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Kullanıcı Sözleşmesi',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(color: context.kcBord),
            const SizedBox(height: 16),

            // İçerik
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  _contractText,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.65,
                    color: context.kcText,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const AydinlatmaMetniLink(),
            const SizedBox(height: 20),

            // Aksiyonlar
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Kapat',
                        style: Theme.of(
                          context,
                        ).textTheme.titleSmall?.copyWith(color: context.kcSub),
                      ),
                    ),
                  ),
                ),
                if (onayIste) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: PrimaryButton(
                      label: 'Kabul Ediyorum',
                      height: 48,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Kişisel verileriniz Aydınlatma Metni kapsamında işlenir." bilgilendirmesi.
/// KVKK gereği bir onay kutusu değildir; yalnızca bilgilendirir.
class AydinlatmaMetniLink extends StatelessWidget {
  const AydinlatmaMetniLink({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: openAydinlatmaMetni,
      child: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 13, color: context.kcSub, height: 1.4),
          children: [
            const TextSpan(text: 'Kişisel verileriniz '),
            TextSpan(
              text: 'Aydınlatma Metni',
              style: TextStyle(
                color: context.kcVurgu,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
                decorationColor: context.kcVurgu,
              ),
            ),
            const TextSpan(text: ' kapsamında işlenir.'),
          ],
        ),
      ),
    );
  }
}
