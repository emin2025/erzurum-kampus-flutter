# Firebase kuralları

Canlıdaki kurallar projenin kökündedir:

- `firestore.rules`: Firestore
- `storage.rules`: Storage

İkisi de 2026-12-19'da yayınlandı. Önceki kurallarda giriş yapmadan herkes her şeyi okuyabiliyor, giriş yapan herkes her şeyi değiştirebiliyordu.

## Yayınlamak

```
firebase deploy --only firestore:rules,storage
```

## Geri dönmek

Firebase Console → Firestore Database (ya da Storage) → **Kurallar** sekmesi → sağdaki geçmiş listesinden önceki sürümü seçip **Geri yükle**.

Eski kuralların kopyası da burada:

- `eski_canli_firestore.rules`
- `eski_canli_storage.rules`

## Değiştirmeden önce test

Test, Java ve Firebase CLI gerektirir. `test/test.mjs` uygulamanın gerçek akışlarını (ilan, sohbet, not satışı, kayıp eşya duyurusu, hesap silme…) ve saldırı denemelerini emülatörde dener. Gerçek veriye dokunmaz.

```
cd firebase_kurallari/test
npm install
npm test
```

Sonunda `SORUNLU: 0` görmelisin.

Windows'ta test bitince Firestore emülatörü (java.exe, 8080 portu) bazen açık kalır. Bir sonraki çalıştırmada "port taken" hatası alırsan Görev Yöneticisi'nden o java.exe'yi kapat.

## Yönetici işleri

- **Silinen hesap kaydını bekletmek:** Console → Firestore → `silinenHesaplar/{uid}` belgesine `bekletme: true` ekle. Kayıt 30 gün dolsa da silinmez.
- **Bildirimler ve OneSignal anahtarını yenileme:** `functions/OKU.md`.
- **Şikâyetler:** `Reports` (ilan) ve `UserReports` (kullanıcı; sohbetten gelenlerde `chatId` var) koleksiyonlarında durur. Yönetici hesabı sohbetleri uygulama içinden de okuyabilir.
