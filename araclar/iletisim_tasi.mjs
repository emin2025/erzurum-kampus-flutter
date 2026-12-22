// Mevcut hesapların e-posta ve gizli telefonunu users/{uid} belgesinden
// users/{uid}/ozel/iletisim belgesine taşır.
//
//   node araclar/iletisim_tasi.mjs             → yalnızca sayar, hiçbir şey yazmaz
//   node araclar/iletisim_tasi.mjs --uygula    → taşır
//   … --emulator                               → canlı yerine yerel emülatör
//
// Sıra: önce firestore.rules ve functions yayınlanır, sonra bu çalıştırılır.
//
// Her hesap tek seferde (atomik) yazılır; belge okunduktan sonra değiştiyse
// (updateTime) o hesap atlanır ve betik yeniden çalıştırılınca taşınır.
// Kişisel bilgi ekrana yazılmaz, yalnızca sayılar.
import { createRequire } from 'node:module';
import { tasinacaklar } from '../functions/iletisim.js';

const require = createRequire(import.meta.url);
const ft = `${process.env.APPDATA}/npm/node_modules/firebase-tools/lib/`; // firebase login oturumu
const auth = require(ft + 'auth.js');
const scopes = require(ft + 'scopes.js');
const uygula = process.argv.includes('--uygula');

const deneme = process.argv.includes('--emulator');
const DB = `projects/${deneme ? 'demo-kampus' : 'etucampusapp'}/databases/(default)/documents`;
const URL_ = `${deneme ? 'http://127.0.0.1:8080' : 'https://firestore.googleapis.com'}/v1/${DB}`;
const hesap = deneme ? null : auth.getGlobalDefaultAccount();
const at = deneme ? 'owner'
  : (await auth.getAccessToken(hesap.tokens.refresh_token, [scopes.CLOUD_PLATFORM])).access_token;
const basliklar = { Authorization: 'Bearer ' + at, 'Content-Type': 'application/json' };

async function iste(url, govde) {
  const r = await fetch(url, { method: 'POST', headers: basliklar, body: JSON.stringify(govde) });
  if (!r.ok) throw Object.assign(new Error(`${r.status} ${(await r.text()).slice(0, 160)}`), { durum: r.status });
  return r.json();
}

// ── Oku (yalnızca gereken alanlar) ──────────────────────────────────────────
const deger = (v) => (v === undefined ? undefined : v.stringValue ?? v.booleanValue ?? v.integerValue ?? null);
const belgeler = [];
let son = null;
for (;;) {
  const sorgu = {
    from: [{ collectionId: 'users' }],
    select: { fields: ['email', 'telefon', 'telefonGorunur'].map((fieldPath) => ({ fieldPath })) },
    orderBy: [{ field: { fieldPath: '__name__' } }],
    limit: 300,
    ...(son ? { startAt: { values: [{ referenceValue: son }], before: false } } : {}),
  };
  const sayfa = (await iste(`${URL_}:runQuery`, { structuredQuery: sorgu })).filter((s) => s.document);
  belgeler.push(...sayfa.map((s) => s.document));
  if (sayfa.length < 300) break;
  son = sayfa.at(-1).document.name;
}

const isler = [];
let epostali = 0, telefonlu = 0;
for (const b of belgeler) {
  const profil = Object.fromEntries(Object.entries(b.fields ?? {}).map(([k, v]) => [k, deger(v)]));
  const t = tasinacaklar(profil);
  if (!t) continue;
  if (t.ozel.email) epostali++;
  if (t.ozel.telefon) telefonlu++;
  isler.push({ b, t });
}
console.log(`hesap: ${belgeler.length} | herkese açık e-posta: ${epostali} | sorulmadan açık telefon: ${telefonlu} | taşınacak hesap: ${isler.length}`);
if (!uygula) { console.log('KURU ÇALIŞMA: hiçbir şey yazılmadı.'); process.exit(0); }

// ── Taşı ────────────────────────────────────────────────────────────────────
let tamam = 0, atlanan = 0, hata = 0;
for (let i = 0; i < isler.length; i += 10) {
  await Promise.all(isler.slice(i, i + 10).map(async ({ b, t }) => {
    const ozelAlanlar = Object.fromEntries(Object.entries(t.ozel).map(([k, v]) => [k, { stringValue: v }]));
    try {
      await iste(`${URL_}:commit`, {
        writes: [
          ...(Object.keys(ozelAlanlar).length ? [{
            update: { name: `${b.name}/ozel/iletisim`, fields: ozelAlanlar },
            updateMask: { fieldPaths: Object.keys(ozelAlanlar) },
          }] : []),
          {
            update: { name: b.name, fields: {} },
            updateMask: { fieldPaths: t.silinecek },
            currentDocument: { updateTime: b.updateTime },
          },
        ],
      });
      tamam++;
    } catch (e) {
      if (e.durum === 400 || e.durum === 409) atlanan++; else hata++;
      console.log('yazılamadı', e.durum, e.message.slice(0, 100).replace(/users\/[^/\s"]+/g, 'users/…'));
    }
  }));
}
console.log(`TAŞIMA BİTTİ: tamam=${tamam} atlanan=${atlanan} hata=${hata}`);
