import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { jwtVerify, createRemoteJWKSet } from "https://esm.sh/jose@5";

const jwksUrl = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com";
const JWKS = createRemoteJWKSet(new URL(jwksUrl));

export function supabaseService() {
  const url = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return createClient(url, key, { auth: { persistSession: false } });
}

export function json(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "access-control-allow-origin": "*",
      "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
      "access-control-allow-methods": "POST, OPTIONS",
    },
  });
}

export function ok(body: Record<string, unknown>) {
  return json(200, { ok: true, ...body });
}
export function bad(status: number, code: string, message: string, extra: Record<string, unknown> = {}) {
  return json(status, { ok: false, error_code: code, message, ...extra });
}
export async function readJson(req: Request) {
  if (req.method === "OPTIONS") return { _cors_preflight: true as const };
  return await req.json().catch(() => ({}));
}

/**
 * Verify Firebase ID token (Bearer) if FIREBASE_PROJECT_ID is provided.
 * Returns { uid, claims } or null if not configured.
 */
export async function verifyFirebase(req: Request) {
  const projectId = Deno.env.get("FIREBASE_PROJECT_ID");
  if (!projectId) return null;

  const auth = req.headers.get("authorization") || "";
  const m = auth.match(/^Bearer\s+(.+)$/i);
  if (!m) throw new Error("Missing Bearer token");

  const token = m[1];
  const { payload } = await jwtVerify(token, JWKS, {
    issuer: `https://securetoken.google.com/${projectId}`,
    audience: projectId,
  });
  return { uid: payload.sub as string, claims: payload };
}
