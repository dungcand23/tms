import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, billing_trip_id, contract_version_id, basis, unit_price_vnd, min_charge_vnd } = body as any;
  if (!warehouse_code || !billing_trip_id || !contract_version_id || !basis || unit_price_vnd == null)
    return bad(400, "bad_request", "missing required fields");

  try { await verifyFirebase(req); } catch (e) { return bad(401, "unauthorized", String(e)); }
  const db = supabaseService();

  const { data: trip, error: e1 } = await db
    .from("wms_billing_trip_fact")
    .select("id, actual_kg, actual_cbm")
    .eq("id", billing_trip_id)
    .eq("warehouse_code", warehouse_code)
    .maybeSingle();
  if (e1) return bad(500, "trip_read_failed", e1.message);
  if (!trip) return bad(404, "not_found", "billing_trip not found");

  const qty = (String(basis).toUpperCase() === "CBM") ? Number(trip.actual_cbm ?? 0) : Number(trip.actual_kg ?? 0);
  let computed = Number(unit_price_vnd) * qty;
  const minC = (min_charge_vnd != null) ? Number(min_charge_vnd) : null;
  if (minC != null && computed < minC) computed = minC;

  const { error: e2 } = await db
    .from("wms_billing_trip_fact")
    .update({ contract_version_id, rate_basis: String(basis).toUpperCase(), computed_cost_vnd: computed })
    .eq("id", billing_trip_id)
    .eq("warehouse_code", warehouse_code);
  if (e2) return bad(500, "update_failed", e2.message);

  return ok({ billing_trip_id, computed_cost_vnd: computed });
});
