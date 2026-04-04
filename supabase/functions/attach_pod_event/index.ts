import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, entity_type, entity_id, event_type, event_time, location_text, proof_bucket, proof_path, source_row_id } = body as any;
  if (!warehouse_code || !entity_type || !entity_id || !event_type)
    return bad(400, "bad_request", "missing required fields");

  try { await verifyFirebase(req); } catch (e) { return bad(401, "unauthorized", String(e)); }
  const db = supabaseService();

  const { data, error } = await db
    .from("wms_pod_events")
    .insert({
      warehouse_code,
      entity_type,
      entity_id,
      event_type,
      event_time: event_time ?? null,
      location_text: location_text ?? null,
      proof_bucket: proof_bucket ?? null,
      proof_path: proof_path ?? null,
      source_row_id: source_row_id ?? null,
    })
    .select("id")
    .maybeSingle();
  if (error) return bad(500, "insert_failed", error.message);

  return ok({ pod_event_id: data?.id });
});
