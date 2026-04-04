import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, billing_trip_id } = body as any;
  if (!warehouse_code || !billing_trip_id) return bad(400, "bad_request", "warehouse_code, billing_trip_id are required");
  try { await verifyFirebase(req); } catch (e) { return bad(401, "unauthorized", String(e)); }

  const db = supabaseService();
  const { data: trip, error: e1 } = await db
    .from("wms_billing_trip_fact")
    .select("id, vendor_code, route_code, departure_date, truck_type, actual_kg, actual_cbm, vnd_per_kg, vnd_per_cbm")
    .eq("id", billing_trip_id)
    .eq("warehouse_code", warehouse_code)
    .maybeSingle();
  if (e1) return bad(500, "trip_read_failed", e1.message);
  if (!trip) return bad(404, "not_found", "billing_trip not found");

  const basis = (trip.vnd_per_kg != null) ? "KG" : ((trip.vnd_per_cbm != null) ? "CBM" : "KG");
  const tripDate = trip.departure_date;

  // Find latest eligible contract version with rate for route_code
  const { data: versions, error: e2 } = await db
    .from("wms_contract_versions")
    .select("id, contract_id, version_no, effective_from, effective_to")
    .order("effective_from", { ascending: false })
    .limit(200);
  if (e2) return bad(500, "contract_versions_failed", e2.message);

  const eligible = (versions ?? []).filter((cv:any) => {
    const from = cv.effective_from;
    const to = cv.effective_to;
    return (from <= tripDate) && (!to || tripDate <= to);
  });

  for (const cv of eligible) {
    const { data: rates, error: e3 } = await db
      .from("wms_rate_cards")
      .select("id, contract_version_id, route_code, truck_type, basis, unit_price_vnd, min_charge_vnd, rules")
      .eq("contract_version_id", cv.id)
      .eq("route_code", trip.route_code)
      .eq("basis", basis)
      .limit(10);
    if (e3) return bad(500, "rate_lookup_failed", e3.message);
    if (rates && rates.length) return ok({ match: { contract_version: cv, rate_card: rates[0] }, basis, trip });
  }

  return ok({ match: null, reason: "no_rate_found", basis, trip });
});
