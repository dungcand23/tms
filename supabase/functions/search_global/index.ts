import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, query, limit } = body as any;
  if (!warehouse_code || !query) return bad(400, "bad_request", "warehouse_code and query are required");

  // optional auth check
  try { await verifyFirebase(req); } catch (e) { return bad(401, "unauthorized", String(e)); }

  const db = supabaseService();
  const q = String(query).trim();
  const lim = Math.min(Number(limit ?? 50), 200);

  // exact-first for common IDs
  const exact = q.replace(/\s+/g, "");
  const { data: saleExact } = await db
    .from("wms_sale_do_fact")
    .select("id, do_no, ship_to_name, plate_no, do_date")
    .eq("warehouse_code", warehouse_code)
    .or(`do_no.eq.${exact},so_no.eq.${exact},shipment_no.eq.${exact},plate_no.eq.${exact}`)
    .limit(20);

  const { data: billExact } = await db
    .from("wms_billing_trip_fact")
    .select("id, invoice_no, plate_no, route_code, departure_date, total_fee_vnd")
    .eq("warehouse_code", warehouse_code)
    .or(`invoice_no.eq.${exact},plate_no.eq.${exact}`)
    .limit(20);

  // fuzzy on view
  const { data: fuzzy, error } = await db
    .from("wms_search_index")
    .select("entity_type, entity_id")
    .eq("warehouse_code", warehouse_code)
    .ilike("searchable", `%${q}%`)
    .limit(lim);

  if (error) return bad(500, "search_failed", error.message);

  return ok({
    exact: { sale: saleExact ?? [], billing: billExact ?? [] },
    fuzzy: fuzzy ?? [],
  });
});
