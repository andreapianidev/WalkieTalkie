// firma-offerta-app: firma le offerte promozionali StoreKit di Talky, OpenMaps, Sea Maps, Anchor Alarm, Peak, dTector, Refill, SOS Rescue ed Etere.AI.
// La chiave In-App Purchase (.p8) resta qui sul server: un'app distribuita non deve mai contenerla.
// Formato della firma: https://developer.apple.com/documentation/storekit/generating-a-signature-for-promotional-offers
// Pubblicazione: supabase functions deploy firma-offerta-app --no-verify-jwt --project-ref tmegnbbibjcipquzlxgc

// Solo le combinazioni previste: chiunque chiami puo' al massimo scontare un abbonamento a se stesso,
// e Apple accetta l'offerta solo da chi ha o ha avuto un abbonamento nel gruppo.
const OFFERTE: Record<string, Record<string, string[]>> = {
  "com.Andrea-Piani.WalkieTalkie": { "ProAnnualWT": ["talky_resta_50"] },
  "andreapiani.openmaps": { "Open_Maps_Pro_Yearly": ["openmaps_resta_50"] },
  "andreapiani.mappenauticheios": { "seamapasannual": ["seamaps_resta_50"] },
  "com.Andrea-Piani.Ancora-Sicura": { "securanchorannual": ["anchoralarm_resta_50"] },
  "Andrea-Piani.peakgps": { "peakannuale": ["peak_resta_50"] },
  "andreapiani.dtector": { "dTector_Pro_Yearly": ["dtector_resta_50"] },
  "com.Andrea-Piani.Fontanelle": { "fountainsannuale": ["refill_resta_50"] },
  "andreapiani.sosrescue": { "andreapiani.sosrescue.pro.yearly": ["sosrescue_resta_50"] },
  "com.andreapiani.etere": { "com.andreapiani.etere.plan.yearly": ["etere_resta_50"] },
};

const SEP = "⁣";
const KEY_ID = Deno.env.get("OFFERTE_APP_KEY_ID") ?? "";
const P8 = Deno.env.get("OFFERTE_APP_P8") ?? "";

let chiave: CryptoKey | null = null;
async function chiavePrivata(): Promise<CryptoKey> {
  if (chiave) return chiave;
  const b64 = P8.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  chiave = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  return chiave;
}

// WebCrypto restituisce r||s (64 byte), Apple vuole la firma ECDSA in DER.
function inDER(raw: Uint8Array): Uint8Array {
  const intero = (b: Uint8Array) => {
    let i = 0;
    while (i < b.length - 1 && b[i] === 0) i++;
    let v = b.slice(i);
    if (v[0] & 0x80) v = Uint8Array.of(0, ...v);
    return Uint8Array.of(0x02, v.length, ...v);
  };
  const r = intero(raw.slice(0, 32)), s = intero(raw.slice(32));
  return Uint8Array.of(0x30, r.length + s.length, ...r, ...s);
}

function risposta(stato: number, corpo: unknown) {
  return new Response(JSON.stringify(corpo), { status: stato, headers: { "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return risposta(405, { error: "solo POST" });
  let d: Record<string, unknown>;
  try { d = await req.json(); } catch { return risposta(400, { error: "corpo non valido" }); }
  const bundleId = String(d.bundleId ?? ""), productId = String(d.productId ?? ""), offerId = String(d.offerId ?? "");
  const utente = String(d.appAccountToken ?? "").toLowerCase();
  if (!OFFERTE[bundleId]?.[productId]?.includes(offerId)) return risposta(403, { error: "offerta non prevista" });
  if (utente && !/^[0-9a-f-]{36}$/.test(utente)) return risposta(400, { error: "appAccountToken non valido" });
  if (!KEY_ID || !P8) return risposta(500, { error: "chiave non configurata" });

  const nonce = crypto.randomUUID().toLowerCase();
  const timestamp = Date.now();
  const testo = [bundleId, KEY_ID, productId, offerId, utente, nonce, String(timestamp)].join(SEP);
  const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, await chiavePrivata(), new TextEncoder().encode(testo)));
  const signature = btoa(String.fromCharCode(...inDER(raw)));
  return risposta(200, { keyId: KEY_ID, nonce, timestamp, signature });
});
