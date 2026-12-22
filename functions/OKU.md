# Sunucu bildirimleri (Cloud Functions + OneSignal)

Bildirimleri artık uygulama değil sunucu gönderir. Uygulama Firestore'a
yazar, ilgili fonksiyon tetiklenir ve OneSignal'a gönderir. OneSignal
anahtarı yalnızca Google Secret Manager'da durur
(`ONESIGNAL_REST_API_KEY`); uygulamanın içinde yoktur.

OneSignal paneli aynen duruyor: toplu bildirimleri yine oradan atarsın.

| Fonksiyon | Ne zaman | Kime |
|---|---|---|
| `sohbetMesajiBildirimi` | `chats/{id}/messages` içine yeni mesaj | Mesajın alıcısı |
| `notTalebiBildirimi` | `noteRequests` talebi "karsilandi" oldu | Talebi açan kişi |
| `notTalebiDegisti` | `notes/{id}/talepler` yazıldı | Satıcı (yeni talep) / alıcı (onay, ret) |

Bölge: `europe-west1`, Firestore'un (eur3) yanında.

## Ders notları: sunucunun hesapladıkları

Uygulama yalnızca niyetini yazar (beğendim, talep ettim, onayladım,
değerlendirdim). Sayaçları, puanları ve erişimi sunucu hesaplar; kurallar
istemcinin bu alanlara dokunmasına izin vermez (`firestore.rules`).

| Fonksiyon | Ne zaman | Ne yapar |
|---|---|---|
| `notGuncellendi` | `notes/{id}` yazıldı / silindi | Arama anahtarlarını (`aramaAnahtarlari`) yazar. Silinen notun alt kayıtlarını, alıcı listelerini ve depodaki dosyalarını temizler (sahibi hesabını siliyorsa dokunmaz, arşiv kalır). |
| `notBegenisiDegisti` | `notes/{id}/likes` | `begeniSayisi` |
| `notTalebiDegisti` | `notes/{id}/talepler` | Onayda alıcıya erişim (`onaylananlar`, kilitli sayfalar, `users/{alici}/erisimNotlari`), `talepSayisi` (bekleyen), `satisSayisi`, alıcının "Taleplerim" listesi (`users/{alici}/notTaleplerim`), bildirim |
| `notDegerlendirildi` | `notes/{id}/degerlendirmeler` | Notun ve satıcının puan ortalaması |
| `uyusmazlikDegisti` | `uyusmazliklar` | Farklı alıcı/not çiftinden 3 sorun bildirimi gelen satıcıya uyarı |

Satılık içeriğin güvenliği:

- Satılık PDF ve fotoğraf notlarının kilitli sayfaları
  `notes/{uid}/{notId}/kilitli/` altında durur; depo kuralları yalnızca
  sahibine okuma izni verir.
- Bağlantılar herkese açık not kaydına yazılmaz; yalnızca
  `notes/{id}/private/dosya` belgesinde durur.
- Satıcı onaylayınca sunucu bağlantıları alıcının `onaylananlar` kaydına
  kopyalar.
- Onay geri alınamaz. Alıcısı olan not silinemez, yalnızca yayından
  kaldırılır; alıcıların erişimi sürer.

## E-posta ve telefon gizliliği

`users/{uid}` belgesini giriş yapan herkes okuyabilir. E-posta orada durmaz;
telefon ancak sahibi "Numaram tüm kullanıcılara görünsün" kutusunu
işaretlediyse (`telefonGorunur: true`) orada durur. İkisinin asıl yeri
yalnızca sahibinin okuyabildiği `users/{uid}/ozel/iletisim` belgesidir.

| Fonksiyon | Ne zaman | Ne yapar |
|---|---|---|
| `iletisimiAyir` | `users/{uid}` oluşturuldu | Güncellenmemiş uygulamadan açılan hesabın e-posta ve telefonunu özel belgeye taşır |

Daha önce açılmış hesaplar için bir kez: `node araclar/iletisim_tasi.mjs`
(sayar), ardından `--uygula` (taşır).

## Eski sürümlerle birlikte çalışma

Yeni sürüm, mesaja ve karşılanan talebe `sunucuBildirimi: true` yazar.
Sunucu yalnızca bu işareti taşıyanlar için bildirim gönderir. Eski
sürümler bildirimi hâlâ kendileri gönderir, böylece kimseye çift bildirim
gitmez. Not erişim bildirimleri (talep geldi / onaylandı) yeni olduğu için
herkese sunucudan gider.

Çift gönderime karşı bir önlem daha var: her olay için sabit bir
`idempotency_key` kullanılır. Aynı olay iki kez işlenirse OneSignal ikinci
gönderimi yok sayar.

Bildirim gitmeyen durumlar şunlar:

- Alıcının bildirim kimliği (`pushToken`) yok.
- Alıcı o anda aynı sohbeti açmış ve çevrimiçi.
- Mesaj geri alınmış.
- Kişi kendine yazmış.

`kayipEsyaAdmin` kartı yalnızca destek hesabından geldiyse "Eşyan bulunmuş
olabilir" bildirimi olur. Başkasının bu türde yazdığı mesaj sıradan bir mesaj
gibi görünür, yani bu bildirim taklit edilemez.

## Komutlar

Hepsi `erzurum-kampus-flutter` klasöründen çalıştırılır.

```bash
cd functions && npm install && npm test     # 26 birim testi (internet gerekmez)
cd functions && npm run entegrasyon         # emülatörde uçtan uca not senaryoları (19 kontrol)
firebase deploy --only functions:bildirimler --project etucampusapp
firebase deploy --only firestore:rules,firestore:indexes,storage --project etucampusapp
firebase functions:log --project etucampusapp
firebase functions:list --project etucampusapp
```

Kayıtlarda "Bildirim alıcıya ulaşmadı" yazması normaldir: kişi bildirimleri
kapatmış ya da uygulamayı silmiştir. "OneSignal reddetti" yazıyorsa anahtar
geçersiz demektir; aşağıdaki "Anahtarı yenileme" adımlarına bak.

## Maliyet

Bu ölçekte maliyet ücretsiz kotanın içinde kalır:

- **Çağrı:** her mesaj 1 fonksiyon çağrısıdır. Aylık 2 milyon çağrı ücretsiz.
- **Okuma:** her mesaj Firestore'da 2 okuma yapar (gönderen ve alıcı).
  Eski sürümden gelen mesaj hiç okuma yapmadan çıkar.
- **Ölçek sınırı:** `maxInstances: 10` beklenmedik bir yükte bile ölçeklenmeyi
  sınırlar.
- **Kalıntı imajlar:** derlenen kapsayıcı imajları 1 günden eskiyse otomatik
  silinir (cleanup policy), birikip fatura çıkarmaz.

## Anahtarı yenileme (yapılacak, sırası önemli)

Şu anki anahtar eski uygulama sürümlerinin içinden okunabiliyor:

- Remote Config parametresi `onesignal_rest_api_key`
- Firestore belgesi `onesignal_rest_api_key/...`, kurallarda herkese açık

Yeni sürüm bunlara hiç bakmıyor. **Kullanıcıların çoğu yeni sürüme
geçtikten sonra** şunları yap:

1. OneSignal paneli → Settings → Keys & IDs → yeni bir REST API anahtarı oluştur.
2. Anahtarı sunucuya kaydet ve fonksiyonları yeniden yayınla:
   ```bash
   firebase functions:secrets:set ONESIGNAL_REST_API_KEY --project etucampusapp
   # (sorduğunda yeni anahtarı yapıştır)
   firebase deploy --only functions:bildirimler --project etucampusapp
   ```
3. OneSignal panelinde eski anahtarı sil (revoke).
4. Firebase Console'da Remote Config'ten `onesignal_rest_api_key`
   parametresini sil.
5. Firestore'da `onesignal_rest_api_key` koleksiyonunu sil. `firestore.rules`
   içindeki `onesignal_rest_api_key` bloğunu da kaldırıp kuralları yayınla.

Eski anahtar iptal edildikten sonra güncellemeyen eski sürümler kendi
bildirimlerini gönderemez. Bu yüzden 3. adımı acele etme. İstersen önce
zorunlu güncelleme çıkar.
