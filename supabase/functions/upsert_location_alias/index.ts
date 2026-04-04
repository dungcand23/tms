import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, alias_text, source_system, location_id, confidence, status } = body as any;
  if (!warehouse_code || !alias_text) return bad(400, "bad_request", "warehouse_code and alias_text are required");

  try { await verifyFirebase(req); } catch (e) { return bad(401, "unauthorized", String(e)); }
  const db = supabaseService();

  const normalized = String(alias_text).trim().toLowerCase();
  const payload: any = {
    warehouse_code,
    source_system: source_system ?? "manual",
    alias_text,
    normalized_alias: normalized,
    location_id: location_id ?? null,
    confidence: confidence ?? 0,
    status: status ?? "pending",
  };

  const { data, error } = await db
    .from("wms_location_aliases")
    .upsert(payload, { onConflict: "warehouse_code,source_system,normalized_alias" })
    .select("id, status, confidence, location_id")
    .maybeSingle();
  if (error) return bad(500, "upsert_failed", error.message);

  return ok({ alias: data });
});
