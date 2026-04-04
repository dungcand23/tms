// Supabase Edge Function: fb_me
// Option B: Firebase Google Login -> verify Firebase ID token -> upsert identity in Postgres.
//
// Secrets (Supabase Dashboard -> Edge Functions -> Secrets):
//   URL=<your supabase project url>
//   SERVICE_ROLE_KEY=<service role key>
//   FIREBASE_PROJECT_ID=<firebase project id>
//
// IMPORTANT
// - This function uses service_role key server-side (never ship it to the app)
// - Function must be deployed with verify_jwt=false (see supabase/config.toml)

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.2.4";

function getEnv(keys: string[], required = true): string {
  for (const k of keys) {
    const v = Deno.env.get(k);
    if (v && v.trim().length > 0) return v;
  }
  if (required) throw new Error(`Missing required secret: one of [${keys.join(", ")}]`);
  return "";
}

const URL = getEnv(["URL", "SUPABASE_URL"]);
const SERVICE_ROLE_KEY = getEnv(["SERVICE_ROLE_KEY", "SUPABASE_SERVICE_ROLE_KEY"]);
const FIREBASE_PROJECT_ID = getEnv(["FIREBASE_PROJECT_ID"]);
if (!URL || !SERVICE_ROLE_KEY || !FIREBASE_PROJECT_ID) {
  console.error("Missing secrets: URL / SERVICE_ROLE_KEY / FIREBASE_PROJECT_ID");
}

const supabase = createClient(URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false },
});

const JWKS = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);

function getBearer(req: Request): string | null {
  const h = req.headers.get("authorization") ?? req.headers.get("Authorization");
  if (!h) return null;
  const m = h.match(/^Bearer\s+(.+)$/i);
  return m ? m[1] : null;
}

function getFirebaseToken(req: Request): string | null {
  const x = req.headers.get("x-firebase-token") ?? req.headers.get("X-Firebase-Token");
  if (x && x.trim().length > 0) return x.trim();
  return getBearer(req);
}

async function verifyFirebaseIdToken(idToken: string) {
  const issuer = `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`;
  const { payload } = await jwtVerify(idToken, JWKS, {
    issuer,
    audience: FIREBASE_PROJECT_ID,
  });

  const uid = (payload.user_id as string | undefined) ?? (payload.sub as string | undefined);
  if (!uid) throw new Error("Missing firebase uid in token.");

  return {
    uid,
    email: payload.email as string | undefined,
    name: payload.name as string | undefined,
  };
}

// NOTE (Option B): We DO NOT auto-assign a default warehouse here.
// Reason:
// - The app may use a different warehouse code (e.g. VN_HCM01).
// - fb_sync already has a safe bootstrap rule: if the user has *zero* warehouses,
//   the first sync request will auto-grant the requested warehouse.
// This avoids "locked out" situations.

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "GET" && req.method !== "POST") {
      return new Response(JSON.stringify({ ok: false, error: "Method not allowed" }), {
        status: 405,
        headers: { "content-type": "application/json" },
      });
    }

    const token = getFirebaseToken(req);
    if (!token) {
      return new Response(JSON.stringify({ ok: false, error: "Missing Firebase token" }), {
        status: 401,
        headers: { "content-type": "application/json" },
      });
    }

    const fb = await verifyFirebaseIdToken(token);
    const identity_id = `fb:${fb.uid}`;

    // Upsert identity
    const nowIso = new Date().toISOString();
    const { error: upErr } = await supabase.from("wms_identities").upsert(
      {
        identity_id,
        provider: "firebase",
        external_uid: fb.uid,
        email: fb.email ?? null,
        full_name: fb.name ?? null,
        last_seen_at: nowIso,
      },
      { onConflict: "identity_id" },
    );
    if (upErr) throw upErr;

    const { data: profile } = await supabase
      .from("wms_identities")
      .select("*")
      .eq("identity_id", identity_id)
      .maybeSingle();

    const { data: whs } = await supabase
      .from("wms_identity_warehouses")
      .select("*")
      .eq("identity_id", identity_id);

    return new Response(JSON.stringify({ ok: true, identity: profile, warehouses: whs }), {
      status: 200,
      headers: { "content-type": "application/json" },
    });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: String(e) }), {
      status: 400,
      headers: { "content-type": "application/json" },
    });
  }
});
