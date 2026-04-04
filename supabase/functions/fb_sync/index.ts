// Supabase Edge Function: fb_sync (Option B - Firebase Auth + Supabase DB)
//
// Goals:
// - Verify Firebase ID token (Google login)
// - Check identity + warehouse access
// - PUSH: upsert client payloads into Postgres using service_role (server-only)
// - PULL: return changed payloads since cursor (ISO)
//
// IMPORTANT:
// - Deploy with verify_jwt=false (see supabase/config.toml)
// - Client uses Supabase anon key ONLY to reach the Functions gateway.
// - Firebase token must be passed via header: x-firebase-token (recommended) OR Authorization: Bearer <firebase_id_token>
//
// Request JSON (current Flutter app shape):
// {
//   warehouse_code: string,
//   device_id: string,
//   since_iso: string,           // cursor (ISO)
//   pull_master?: boolean,       // first sync
//   push?: {
//     documents?: Document[],
//     balances?: BalanceRow[],
//     ledger?: LedgerEntry[],
//     skus?: Sku[],
//     locations?: LocationNode[],
//     lots?: Lot[],
//     uoms?: SkuUom[],
//     saved_views?: SavedView[],
//     doc_templates?: DocumentTemplate[],
//     attachments?: any[],
//     audit_log?: any[],
//     pick_tasks?: any[],
//     putaway_tasks?: any[],
//     reservations?: any[]
//   }
// }
//
// Response:
// { ok:true, server_time_iso, pushed:{...}, skipped:{...}, pull:{...} }

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5.2.4";

// -------------------- config --------------------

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
const ATTACHMENTS_BUCKET = Deno.env.get("ATTACHMENTS_BUCKET") ?? "wms-attachments";

const supabase = createClient(URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false },
});

const JWKS = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);

const corsHeaders: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type, x-firebase-token",
  "access-control-allow-methods": "GET,POST,OPTIONS",
};

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "content-type": "application/json" },
  });
}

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

function safeStr(v: unknown, fallback = ""): string {
  const s = (v ?? "").toString();
  return s.length > 0 ? s : fallback;
}

function safeIso(v: unknown, fallbackIso: string): string {
  const s = safeStr(v, "");
  return s.length > 0 ? s : fallbackIso;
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

async function ensureIdentity(identity_id: string, fb: { uid: string; email?: string; name?: string }) {
  const nowIso = new Date().toISOString();
  const { error } = await supabase.from("wms_identities").upsert(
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
  if (error) throw error;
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

  // Bootstrap (dev-friendly): if identity has no warehouses yet, auto-grant requested warehouse.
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

function isServerImmutableDocStatus(status: string): boolean {
  // Server wins for these states.
  return ["SUBMITTED", "APPROVED", "POSTED", "CANCELLED", "REVERSED"].includes(status);
}

async function upsertBatch(
  table: string,
  rows: Record<string, unknown>[],
  onConflict: string,
): Promise<number> {
  if (!Array.isArray(rows) || rows.length === 0) return 0;

  const chunk = 200;
  let total = 0;
  for (let i = 0; i < rows.length; i += chunk) {
    const part = rows.slice(i, i + chunk);
    const { error } = await supabase.from(table).upsert(part, { onConflict });
    if (error) throw error;
    total += part.length;
  }
  return total;
}

// -------------------- PUSH helpers --------------------

async function pushDocuments(
  warehouse_code: string,
  identity_id: string,
  docs: any[],
): Promise<{ pushed: number; skipped: number }> {
  if (!Array.isArray(docs) || docs.length === 0) return { pushed: 0, skipped: 0 };

  const nowIso = new Date().toISOString();
  const ids = docs.map((d) => safeStr(d?.id)).filter((id) => id.length > 0);
  if (ids.length === 0) return { pushed: 0, skipped: 0 };

  const { data: existing, error } = await supabase
    .from("wms_documents")
    .select("id,status")
    .eq("warehouse_code", warehouse_code)
    .in("id", ids);
  if (error) throw error;

  const exMap = new Map<string, string>();
  for (const r of existing ?? []) {
    exMap.set((r as any).id as string, safeStr((r as any).status));
  }

  const rows: Record<string, unknown>[] = [];
  let skipped = 0;

  for (const j of docs) {
    const id = safeStr(j?.id);
    if (!id) continue;

    const serverStatus = exMap.get(id);
    if (serverStatus && isServerImmutableDocStatus(serverStatus)) {
      skipped++;
      continue;
    }

    const status = safeStr(j?.status, "DRAFT");
    const updated_at_iso = safeIso(j?.updatedAtIso, nowIso);

    rows.push({
      id,
      warehouse_code,
      doc_no: safeStr(j?.docNo, id),
      doc_type: safeStr(j?.docType, "DOC"),
      status,
      updated_at_iso,
      payload: j,
      // Optional columns from optionB_firebase_patch.sql (assumed applied for Option B)
      created_by_identity_id: identity_id,
      updated_by_identity_id: identity_id,
    });
  }

  const pushed = await upsertBatch("wms_documents", rows, "id");
  return { pushed, skipped };
}

async function pushBalances(warehouse_code: string, rowsIn: any[]): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;
  const nowIso = new Date().toISOString();

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const key = safeStr(j?.key);
    if (!key) continue;
    rows.push({
      key,
      warehouse_code,
      location_id: safeStr(j?.locationId),
      sku_id: safeStr(j?.skuId),
      lot_id: safeStr(j?.lotId),
      status: safeStr(j?.status, "AVAILABLE"),
      qty_base: Number(j?.qtyBase ?? 0),
      updated_at_iso: safeIso(j?.updatedAtIso, nowIso),
      payload: j,
    });
  }

  // wms_balances primary key is "key"
  return await upsertBatch("wms_balances", rows, "key");
}

async function pushLedger(warehouse_code: string, rowsIn: any[]): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;
  const nowIso = new Date().toISOString();

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = safeStr(j?.id);
    if (!id) continue;
    rows.push({
      id,
      warehouse_code,
      ts_iso: safeIso(j?.tsIso, nowIso),
      doc_id: safeStr(j?.docId),
      doc_no: safeStr(j?.docNo),
      doc_type: safeStr(j?.docType),
      line_id: safeStr(j?.lineId),
      location_id: safeStr(j?.locationId),
      sku_id: safeStr(j?.skuId),
      lot_id: safeStr(j?.lotId),
      status: safeStr(j?.status, "AVAILABLE"),
      delta_base: Number(j?.qtyDeltaBase ?? 0),
      payload: j,
    });
  }

  return await upsertBatch("wms_ledger", rows, "id");
}

async function pushSimplePayloadTable(
  table: string,
  warehouse_code: string,
  rowsIn: any[],
  idOf: (j: any) => string,
): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = idOf(j);
    if (!id) continue;
    rows.push({ id, warehouse_code, payload: j });
  }

  return await upsertBatch(table, rows, "id");
}

async function pushLocations(warehouse_code: string, rowsIn: any[]): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = safeStr(j?.id);
    if (!id) continue;
    rows.push({
      id,
      warehouse_code,
      code: safeStr(j?.code, id),
      payload: j,
    });
  }

  return await upsertBatch("wms_locations", rows, "id");
}

async function pushSavedViews(warehouse_code: string, identity_id: string, rowsIn: any[]): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = safeStr(j?.id);
    if (!id) continue;
    rows.push({
      id,
      warehouse_code,
      module: safeStr(j?.module, ""),
      name: safeStr(j?.name, id),
      is_default: Boolean(j?.isDefault ?? false),
      payload: j,
      // optional from optionB patch
      owner_identity_id: identity_id,
    });
  }

  return await upsertBatch("wms_saved_views", rows, "id");
}

async function pushDocTemplates(warehouse_code: string, rowsIn: any[]): Promise<number> {
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = safeStr(j?.id);
    if (!id) continue;
    rows.push({
      id,
      warehouse_code,
      doc_type: safeStr(j?.docType, "DOC"),
      name: safeStr(j?.name, id),
      payload: j,
    });
  }

  return await upsertBatch("wms_doc_templates", rows, "id");
}

async function pushReservations(warehouse_code: string, rowsIn: any[]): Promise<number> {
  // NOTE: wms_reservations (in the original schema) does NOT have payload.
  // We store the typed columns and later reconstruct a JSON payload for sync pull.
  if (!Array.isArray(rowsIn) || rowsIn.length === 0) return 0;

  const rows: Record<string, unknown>[] = [];
  for (const j of rowsIn) {
    const id = safeStr(j?.id);
    if (!id) continue;
    rows.push({
      id,
      warehouse_code,
      location_id: safeStr(j?.locationId),
      sku_id: safeStr(j?.skuId),
      lot_id: safeStr(j?.lotId),
      status: safeStr(j?.status, "OPEN"),
      qty_base: Number(j?.qtyBase ?? 0),
      ref_type: safeStr(j?.refType, "DOC"),
      ref_id: safeStr(j?.refId, ""),
    });
  }

  return await upsertBatch("wms_reservations", rows, "id");
}

async function pushAuditLog(warehouse_code: string, identity_id: string, rows: any[]): Promise<number> {
  if (!Array.isArray(rows) || rows.length === 0) return 0;

  let n = 0;
  for (const j of rows) {
    const id = safeStr(j?.id);
    if (!id) continue;

    const ts_iso = safeIso(j?.tsIso, new Date().toISOString());
    const entity_type = safeStr(j?.entityType);
    const entity_id = safeStr(j?.entityId);
    const action = safeStr(j?.action);

    const { error } = await supabase.from("wms_audit_log").upsert(
      {
        id,
        warehouse_code,
        ts_iso,
        actor: safeStr(j?.actor, identity_id),
        entity_type,
        entity_id,
        action,
        note: (j?.reason ?? j?.note ?? null) as string | null,
        before: (j?.beforeJson ?? null) as any,
        after: (j?.afterJson ?? null) as any,
      },
      { onConflict: "id" },
    );
    if (error) throw error;
    n++;

    // Special case: ATTACH_DELETE -> server-side cleanup (hard delete)
    if (action === "ATTACH_DELETE" && entity_id) {
      await cleanupAttachmentById(warehouse_code, entity_id);
    }
  }
  return n;
}

async function cleanupAttachmentById(warehouse_code: string, attachment_id: string) {
  const { data, error } = await supabase
    .from("wms_attachments")
    .select("id, warehouse_code, file_path")
    .eq("id", attachment_id)
    .eq("warehouse_code", warehouse_code)
    .maybeSingle();
  if (error) throw error;
  if (!data) return;

  const filePath = safeStr((data as any).file_path);
  if (filePath) {
    await supabase.storage.from(ATTACHMENTS_BUCKET).remove([filePath]);
  }

  await supabase.from("wms_attachments").delete().eq("id", attachment_id).eq("warehouse_code", warehouse_code);
}

function buildAttachmentPath(warehouse_code: string, entity_id: string, attachment_id: string, file_name: string) {
  const safeName = (file_name ?? "file").replace(/[^a-zA-Z0-9._-]+/g, "_");
  return `wh=${warehouse_code}/doc=${entity_id}/${attachment_id}_${safeName}`;
}

async function pushAttachmentsMetaOnly(warehouse_code: string, identity_id: string, rows: any[]): Promise<number> {
  if (!Array.isArray(rows) || rows.length === 0) return 0;

  let n = 0;
  for (const j of rows) {
    const id = safeStr(j?.id);
    const entityType = safeStr(j?.entityType, "DOC");
    const entityId = safeStr(j?.entityId ?? j?.docId);
    const fileName = safeStr(j?.fileName, "file");
    const mime = safeStr(j?.mime, "application/octet-stream");
    const note = (j?.note ?? null) as string | null;

    if (!id || !entityId) continue;

    const filePath = safeStr(j?.filePath, buildAttachmentPath(warehouse_code, entityId, id, fileName));

    // Ensure we never store raw base64 in DB.
    const payload = { ...j, filePath, bucket: ATTACHMENTS_BUCKET };
    delete (payload as any).contentBase64;

    const { error } = await supabase.from("wms_attachments").upsert(
      {
        id,
        warehouse_code,
        entity_type: entityType,
        entity_id: entityId,
        file_path: filePath,
        mime,
        note,
        payload,
      },
      { onConflict: "id" },
    );
    if (error) throw error;
    n++;
  }

  return n;
}

// -------------------- PULL helpers --------------------

async function pullPayloadTable(table: string, warehouse_code: string): Promise<any[]> {
  const { data, error } = await supabase.from(table).select("payload").eq("warehouse_code", warehouse_code);
  if (error) throw error;
  return (data ?? []).map((r: any) => r.payload);
}

async function pullReservations(warehouse_code: string): Promise<any[]> {
  const { data, error } = await supabase
    .from("wms_reservations")
    .select("id, location_id, sku_id, lot_id, status, qty_base, ref_type, ref_id, created_at")
    .eq("warehouse_code", warehouse_code);
  if (error) throw error;

  return (data ?? []).map((r: any) => ({
    id: r.id,
    locationId: r.location_id,
    skuId: r.sku_id,
    lotId: r.lot_id,
    status: r.status,
    qtyBase: r.qty_base,
    refType: r.ref_type,
    refId: r.ref_id,
    createdAtIso: r.created_at,
  }));
}

// -------------------- handler --------------------

Deno.serve(async (req: Request) => {
  try {
    if (req.method === "OPTIONS") {
      return new Response(null, { headers: corsHeaders });
    }

    if (req.method !== "POST") {
      return json({ ok: false, error: "Method not allowed" }, 405);
    }

    const token = getFirebaseToken(req);
    if (!token) {
      return json({ ok: false, error: "Missing Firebase token" }, 401);
    }

    const fb = await verifyFirebaseIdToken(token);
    const identity_id = `fb:${fb.uid}`;

    await ensureIdentity(identity_id, fb);

    const body = await req.json();
    const warehouse_code = safeStr(body?.warehouse_code);
    const device_id = safeStr(body?.device_id);
    const since_iso = safeIso(body?.since_iso, "1970-01-01T00:00:00.000Z");
    const pull_master = Boolean(body?.pull_master ?? false);

    if (!warehouse_code) throw new Error("warehouse_code is required");
    if (!device_id) throw new Error("device_id is required");

    await ensureWarehouseAccess(identity_id, warehouse_code);

    const push = (body?.push ?? {}) as Record<string, any>;

    // -------- PUSH --------
    const pushed: Record<string, number> = {};
    const skipped: Record<string, number> = {};

    {
      const r = await pushDocuments(warehouse_code, identity_id, push.documents ?? []);
      pushed.documents = r.pushed;
      skipped.documents = r.skipped;
    }

    pushed.balances = await pushBalances(warehouse_code, push.balances ?? []);
    pushed.ledger = await pushLedger(warehouse_code, push.ledger ?? []);

    // Master
    pushed.skus = await pushSimplePayloadTable("wms_skus", warehouse_code, push.skus ?? [], (j) => safeStr(j?.id));
    pushed.uoms = await pushSimplePayloadTable(
      "wms_uoms",
      warehouse_code,
      push.uoms ?? [],
      (j) => {
        const skuId = safeStr(j?.skuId);
        const uom = safeStr(j?.uom);
        return skuId && uom ? `${skuId}|${uom}` : "";
      },
    );
    pushed.lots = await pushSimplePayloadTable("wms_lots", warehouse_code, push.lots ?? [], (j) => safeStr(j?.id));
    pushed.locations = await pushLocations(warehouse_code, push.locations ?? []);

    // Views/templates
    pushed.saved_views = await pushSavedViews(warehouse_code, identity_id, push.saved_views ?? []);
    pushed.doc_templates = await pushDocTemplates(warehouse_code, push.doc_templates ?? []);

    // Optional entities
    pushed.attachments = await pushAttachmentsMetaOnly(warehouse_code, identity_id, push.attachments ?? []);
    pushed.audit_log = await pushAuditLog(warehouse_code, identity_id, push.audit_log ?? []);

    // Tasks and reservations (forward compatible)
    pushed.pick_tasks = await pushSimplePayloadTable("wms_pick_tasks", warehouse_code, push.pick_tasks ?? [], (j) => safeStr(j?.id));
    pushed.putaway_tasks = await pushSimplePayloadTable("wms_putaway_tasks", warehouse_code, push.putaway_tasks ?? [], (j) => safeStr(j?.id));
    pushed.reservations = await pushReservations(warehouse_code, push.reservations ?? []);

    // -------- PULL --------
    const pull: Record<string, any> = {};

    // Incremental
    {
      const { data, error } = await supabase
        .from("wms_documents")
        .select("payload")
        .eq("warehouse_code", warehouse_code)
        .gt("updated_at_iso", since_iso);
      if (error) throw error;
      pull.documents = (data ?? []).map((r: any) => r.payload);
    }

    {
      const { data, error } = await supabase
        .from("wms_balances")
        .select("payload")
        .eq("warehouse_code", warehouse_code)
        .gt("updated_at_iso", since_iso);
      if (error) throw error;
      pull.balances = (data ?? []).map((r: any) => r.payload);
    }

    {
      const { data, error } = await supabase
        .from("wms_ledger")
        .select("payload")
        .eq("warehouse_code", warehouse_code)
        .gt("ts_iso", since_iso);
      if (error) throw error;
      pull.ledger = (data ?? []).map((r: any) => r.payload);
    }

    // Master on demand
    if (pull_master) {
      pull.skus = await pullPayloadTable("wms_skus", warehouse_code);
      pull.uoms = await pullPayloadTable("wms_uoms", warehouse_code);
      pull.lots = await pullPayloadTable("wms_lots", warehouse_code);
      pull.locations = await pullPayloadTable("wms_locations", warehouse_code);
      pull.saved_views = await pullPayloadTable("wms_saved_views", warehouse_code);
      pull.doc_templates = await pullPayloadTable("wms_doc_templates", warehouse_code);
    }

    // Optional tables: pull ALL (safe default when tables lack updated_at fields)
    pull.attachments = await pullPayloadTable("wms_attachments", warehouse_code);
    pull.pick_tasks = await pullPayloadTable("wms_pick_tasks", warehouse_code);
    pull.putaway_tasks = await pullPayloadTable("wms_putaway_tasks", warehouse_code);
    pull.reservations = await pullReservations(warehouse_code);

    {
      const { data, error } = await supabase
        .from("wms_audit_log")
        .select("id, ts_iso, actor, entity_type, entity_id, action, note, before, after")
        .eq("warehouse_code", warehouse_code)
        .gt("ts_iso", since_iso);
      if (error) throw error;
      pull.audit_log = (data ?? []).map((r: any) => ({
        id: r.id,
        tsIso: r.ts_iso,
        actor: r.actor,
        entityType: r.entity_type,
        entityId: r.entity_id,
        action: r.action,
        reason: r.note,
        beforeJson: r.before,
        afterJson: r.after,
      }));
    }

    // Sync state
    const nowIso = new Date().toISOString();

    await supabase.from("wms_devices").upsert(
      {
        id: device_id,
        warehouse_code,
        last_seen_at: nowIso,
        payload: { identity_id },
      },
      { onConflict: "id" },
    );

    await supabase.from("wms_sync_state").upsert(
      {
        id: `${warehouse_code}-${device_id}`,
        warehouse_code,
        device_id,
        last_sync_at_iso: nowIso,
        payload: {},
      },
      { onConflict: "id" },
    );

    return json({ ok: true, server_time_iso: nowIso, pushed, skipped, pull });
  } catch (e) {
    return json({ ok: false, error: String(e) }, 400);
  }
});
