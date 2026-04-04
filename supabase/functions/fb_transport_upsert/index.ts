// Supabase Edge Function: fb_transport_upsert (MVP)
// Option B: Firebase token -> verify -> check warehouse access -> upsert transport + stops + optional route plan.
//
// Secrets: URL, SERVICE_ROLE_KEY, FIREBASE_PROJECT_ID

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
const supabase = createClient(URL, SERVICE_ROLE_KEY, { auth: { persistSession: false } });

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
  return { uid };
}

async function ensureWarehouseAccess(identity_id: string, warehouse_code: string) {
  const { data, error } = await supabase
    .from("wms_identity_warehouses")
    .select("warehouse_code")
    .eq("identity_id", identity_id)
    .eq("warehouse_code", warehouse_code)
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new Error("No warehouse access");
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

    const token = getFirebaseToken(req);
    if (!token) return new Response("Missing Bearer token", { status: 401 });

    const fb = await verifyFirebaseIdToken(token);
    const identity_id = `fb:${fb.uid}`;

    const body = await req.json();
    const warehouse_code = body.warehouse_code as string;
    if (!warehouse_code) throw new Error("warehouse_code is required");

    await ensureWarehouseAccess(identity_id, warehouse_code);

    const transport = body.transport;
    if (!transport?.id || !transport?.trip_no) throw new Error("transport.id and transport.trip_no required");

    const nowIso = new Date().toISOString();

    const { error: tErr } = await supabase.from("wms_transports").upsert(
      {
        id: transport.id,
        warehouse_code,
        trip_no: transport.trip_no,
        status: transport.status ?? "DRAFT",
        updated_at_iso: nowIso,
        payload: transport.payload ?? {},
        owner_identity_id: identity_id,
        created_by_identity_id: identity_id,
        updated_by_identity_id: identity_id,
      },
      { onConflict: "id" },
    );
    if (tErr) throw tErr;

    const stops = (body.stops ?? []) as any[];
    for (const s of stops) {
      if (!s?.id) continue;
      const { error: sErr } = await supabase.from("wms_transport_stops").upsert(
        {
          id: s.id,
          transport_id: transport.id,
          warehouse_code,
          seq: s.seq ?? 0,
          payload: s.payload ?? {},
          owner_identity_id: identity_id,
        },
        { onConflict: "id" },
      );
      if (sErr) throw sErr;
    }

    const rp = body.route_plan;
    if (rp?.id) {
      const { error: rpErr } = await supabase.from("wms_route_plans").upsert(
        {
          id: rp.id,
          warehouse_code,
          kind: rp.kind ?? "TRANSPORT",
          ref_id: rp.ref_id ?? transport.id,
          payload: rp.payload ?? {},
          owner_identity_id: identity_id,
        },
        { onConflict: "id" },
      );
      if (rpErr) throw rpErr;
    }

    return new Response(JSON.stringify({ ok: true }), { headers: { "content-type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: String(e) }), {
      status: 400,
      headers: { "content-type": "application/json" },
    });
  }
});
