// Supabase Edge Function: fb_attach_finalize
// Marks attachment as READY after successful upload.
//
// Request JSON: { warehouse_code, attachment_id, size_bytes?, sha256? }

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
  const { payload } = await jwtVerify(idToken, JWKS, { issuer, audience: FIREBASE_PROJECT_ID });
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
  if (data) return;

  // Bootstrap rule (developer-friendly):
  // If this identity has NO warehouses at all, auto-grant requested warehouse.
  const { data: allWh, error: e2 } = await supabase
    .from("wms_identity_warehouses")
    .select("warehouse_code")
    .eq("identity_id", identity_id);
  if (e2) throw e2;

  if (!allWh || allWh.length === 0) {
    const { error: e3 } = await supabase.from("wms_identity_warehouses").upsert(
      { identity_id, warehouse_code, is_default: true },
      { onConflict: "identity_id,warehouse_code" },
    );
    if (e3) throw e3;
    return;
  }

  throw new Error("No warehouse access");
}

Deno.serve(async (req: Request) => {
  try {
    if (req.method !== "POST") return new Response(JSON.stringify({ ok: false, error: "Method not allowed" }), { status: 405 });

    const token = getFirebaseToken(req);
    if (!token) return new Response(JSON.stringify({ ok: false, error: "Missing Firebase token" }), { status: 401 });

    const fb = await verifyFirebaseIdToken(token);
    const identity_id = `fb:${fb.uid}`;

    const body = await req.json();
    const warehouse_code = (body.warehouse_code ?? "").toString();
    const attachment_id = (body.attachment_id ?? "").toString();
    if (!warehouse_code || !attachment_id) throw new Error("warehouse_code and attachment_id are required");

    await ensureWarehouseAccess(identity_id, warehouse_code);

    const { data: att, error: aErr } = await supabase
      .from("wms_attachments")
      .select("id, payload")
      .eq("id", attachment_id)
      .eq("warehouse_code", warehouse_code)
      .maybeSingle();
    if (aErr) throw aErr;
    if (!att) throw new Error("Attachment not found");

    const payload = (att.payload ?? {}) as Record<string, any>;
    payload.status = "READY";
    payload.updatedAtIso = new Date().toISOString();
    if (body.size_bytes != null) payload.sizeBytes = Number(body.size_bytes);
    if (body.sha256 != null) payload.sha256 = String(body.sha256);

    const { error } = await supabase
      .from("wms_attachments")
      .update({ payload })
      .eq("id", attachment_id)
      .eq("warehouse_code", warehouse_code);
    if (error) throw error;

    return new Response(JSON.stringify({ ok: true }), { headers: { "content-type": "application/json" } });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: String(e) }), { status: 400, headers: { "content-type": "application/json" } });
  }
});
