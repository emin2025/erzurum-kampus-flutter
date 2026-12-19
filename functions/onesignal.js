// OneSignal'a bildirim gönderir. Anahtar yalnızca sunucuda (Secret Manager)
// durur; uygulamanın içinde artık yoktur.

import { logger } from 'firebase-functions';

const VARSAYILAN_ADRES = 'https://api.onesignal.com/notifications?c=push';

/** Yeni anahtarlar (os_v2_…) "Key", eskiler "Basic" ister. */
export function yetkiBasligi(anahtar) {
  return anahtar.startsWith('os_v2_') ? `Key ${anahtar}` : `Basic ${anahtar}`;
}

/**
 * Gönderir; hata fırlatmaz (bildirim gitmese de mesaj gitmiştir).
 * Döner: { gonderildi, durum }.
 */
export async function gonder(govde, anahtar, {
  adres = process.env.ONESIGNAL_ADRESI || VARSAYILAN_ADRES,
  fetchImpl = fetch,
} = {}) {
  if (!anahtar) {
    logger.error('OneSignal anahtarı tanımlı değil (ONESIGNAL_REST_API_KEY).');
    return { gonderildi: false, durum: 0 };
  }
  try {
    const yanit = await fetchImpl(adres, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: yetkiBasligi(anahtar),
      },
      body: JSON.stringify(govde),
      signal: AbortSignal.timeout(10_000),
    });
    const metin = (await yanit.text()).slice(0, 300);
    if (!yanit.ok) {
      logger.error('OneSignal reddetti', { durum: yanit.status, yanit: metin, tur: govde.data?.type });
      return { gonderildi: false, durum: yanit.status };
    }
    // 200 ama alıcı abone değil (uygulamayı silmiş / bildirim izni kapalı).
    if (metin.includes('"errors"')) {
      logger.info('Bildirim alıcıya ulaşmadı', { yanit: metin, tur: govde.data?.type });
      return { gonderildi: false, durum: yanit.status };
    }
    return { gonderildi: true, durum: yanit.status };
  } catch (e) {
    logger.error('OneSignal isteği başarısız', { hata: String(e), tur: govde.data?.type });
    return { gonderildi: false, durum: 0 };
  }
}
