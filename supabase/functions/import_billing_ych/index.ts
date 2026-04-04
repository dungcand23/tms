import { supabaseService, ok, bad, readJson, verifyFirebase } from "../_shared/shared.ts";
import * as XLSX from "https://esm.sh/xlsx@0.18.5";

function sha256Hex(buf: ArrayBuffer): Promise<string> {
  return crypto.subtle.digest("SHA-256", buf).then((h) =>
    Array.from(new Uint8Array(h)).map((b) => b.toString(16).padStart(2, "0")).join("")
  );
}
function normText(v: unknown): string {
  if (v == null) return "";
  return String(v).trim();
}
function parseDate(v: any): string | null {
  if (!v) return null;
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  const s = String(v).trim();
  const m1 = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);
  if (m1) return `${m1[3]}-${m1[2].padStart(2,"0")}-${m1[1].padStart(2,"0")}`;
  const m2 = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
  if (m2) return `${m2[1]}-${m2[2].padStart(2,"0")}-${m2[3].padStart(2,"0")}`;
  return null;
}

function extractInvoiceNo(wb: XLSX.WorkBook): string | null {
  const ws = wb.Sheets["DEBIT"];
  if (!ws) return null;
  const rows: any[][] = XLSX.utils.sheet_to_json(ws, { header: 1, defval: null });
  // Expect "DEBIT NOTE - MAR 2022" around row 4 col 2
  for (let r = 0; r < Math.min(rows.length, 15); r++) {
    const v = rows[r]?.[1];
    if (typeof v === "string" && v.toUpperCase().includes("DEBIT NOTE")) return v.trim();
  }
  return null;
}

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, bucket, path, vendor_code, file_name } = body as any;
  if (!warehouse_code || !bucket || !path || !vendor_code) return bad(400, "bad_request", "warehouse_code, bucket, path, vendor_code are required");

  const auth = await verifyFirebase(req).catch(() => null);

  const db = supabaseService();

  const { data: dl, error: eDl } = await db.storage.from(bucket).download(path);
  if (eDl) return bad(500, "download_failed", eDl.message);
  const buf = await dl.arrayBuffer();
  const fileHash = await sha256Hex(buf);

  const wb = XLSX.read(buf, { type: "array" });
  const invoiceNo = extractInvoiceNo(wb);

  const { data: sf, error: eSf } = await db.from("wms_source_files").upsert({
    warehouse_code,
    source_type: "billing",
    file_name: file_name ?? path.split("/").pop(),
    storage_bucket: bucket,
    storage_path: path,
    file_hash: fileHash,
    file_version: 1,
    imported_by: auth?.uid ?? null,
    meta: { vendor_code, invoice_no: invoiceNo },
  }, { onConflict: "warehouse_code,source_type,file_hash,file_version" }).select("id").maybeSingle();
  if (eSf) return bad(500, "source_file_failed", eSf.message);
  const sourceFileId = sf?.id;

  const { data: job, error: eJob } = await db.from("wms_import_jobs").insert({
    warehouse_code,
    source_file_id: sourceFileId,
    source_type: "billing",
    status: "processing",
    file_hash: fileHash,
    file_name: file_name ?? path.split("/").pop(),
  }).select("id").maybeSingle();
  if (eJob) return bad(500, "job_create_failed", eJob.message);

  const ws = wb.Sheets["2. Monthly Billing"];
  if (!ws) return bad(422, "parse_failed", "Sheet '2. Monthly Billing' not found");

  const rows: any[][] = XLSX.utils.sheet_to_json(ws, { header: 1, defval: null });

  // Header row expected around 10th (1-indexed), find by "Plate number"
  let headerRow = -1;
  for (let i = 0; i < Math.min(rows.length, 40); i++) {
    const line = rows[i].map((x) => (x == null ? "" : String(x))).join("|");
    if (line.includes("Plate number")) { headerRow = i; break; }
  }
  if (headerRow < 0) return bad(422, "parse_failed", "Header row not found in billing sheet");

  const header = rows[headerRow].map((h) => (h == null ? "" : String(h).trim()));
  const idx = (name: string) => header.findIndex((h) => h === name);

  const iArr = idx("Ngày đến kho/\nArrival Date at Warehouse");
  const iDep = idx("Ngày xuất phát tại kho/\nDeparture day at Warehouse");
  const iFromCode = idx("Mã điểm xuất phát/From Code");
  const iFrom = idx("Từ/ From");
  const iToCode = idx("Mã điểm cuối/ \nCode at destination");
  const iTo = idx("Đến/ To");
  const iRoute = idx("Tuyến / Route");
  const iPlate = idx("Số xe/ \nPlate number");
  const iTruck = idx("Loại xe chốt bill/Type of billing truck");
  const iActualKg = idx("Lượng hàng thực tế\nActual volume (kg)");
  const iActualCbm = idx("Số khối thực tế\nActual CBM");
  const iDrop = idx("Số điểm rớt hàng/ \n# of drop point");
  const iUnitPrice = idx("Đơn giá xe/ \nUnit price");
  const iTotalFee = idx("Tổng phí/ Total fee");
  const iVndKg = idx("VNĐ/KG");
  const iVndCbm = idx("VND/CBM");

  const insertsRows: any[] = [];
  const upsertsFacts: any[] = [];
  let total = 0;

  for (let r = headerRow + 1; r < rows.length; r++) {
    const row = rows[r];
    if (!row || row.every((x) => x == null || String(x).trim() === "")) continue;

    total++;
    const plate = normText(row[iPlate]);
    const dep = parseDate(row[iDep]);
    const arr = parseDate(row[iArr]);

    const routeText = normText(row[iRoute]);
    // route_code: prefer mapping by From/To code -> route map table (optional), else keep routeText
    const routeCode = routeText || null;

    const totalFee = row[iTotalFee] != null ? Number(row[iTotalFee]) : null;

    const rowFingerprint = await sha256Hex(new TextEncoder().encode(JSON.stringify({
      vendor_code, invoiceNo, plate, dep, arr, routeCode, totalFee
    })).buffer);

    insertsRows.push({
      warehouse_code,
      source_file_id: sourceFileId,
      sheet_name: "2. Monthly Billing",
      row_number: r + 1,
      row_fingerprint: rowFingerprint,
      raw_row: Object.fromEntries(header.map((h, i) => [h || `col_${i+1}`, row[i] ?? null])),
      parsed_fields: { plate_no: plate, departure_date: dep, route_code: routeCode, total_fee_vnd: totalFee },
    });

    const businessLineId = await sha256Hex(new TextEncoder().encode(`${warehouse_code}|${vendor_code}|${invoiceNo ?? ""}|${plate}|${dep ?? ""}|${routeCode ?? ""}|${totalFee ?? ""}`).buffer);

    upsertsFacts.push({
      warehouse_code,
      business_line_id: businessLineId,
      source_row_id: null,
      vendor_code,
      invoice_no: invoiceNo,
      departure_date: dep,
      arrival_date: arr,
      from_code: normText(row[iFromCode]) || null,
      from_name: normText(row[iFrom]) || null,
      to_code: normText(row[iToCode]) || null,
      to_name: normText(row[iTo]) || null,
      route_text: routeText || null,
      route_code: routeCode,
      plate_no: plate || null,
      truck_type: normText(row[iTruck]) || null,
      actual_kg: row[iActualKg] != null ? Number(row[iActualKg]) : null,
      actual_cbm: row[iActualCbm] != null ? Number(row[iActualCbm]) : null,
      drop_points: row[iDrop] != null ? Number(row[iDrop]) : null,
      unit_price_vnd: row[iUnitPrice] != null ? Number(row[iUnitPrice]) : null,
      vnd_per_kg: row[iVndKg] != null ? Number(row[iVndKg]) : null,
      vnd_per_cbm: row[iVndCbm] != null ? Number(row[iVndCbm]) : null,
      total_fee_vnd: totalFee,
    });
  }

  // insert source rows
  const batchSize = 500;
  const fingerToId = new Map<string,string>();
  for (let i = 0; i < insertsRows.length; i += batchSize) {
    const batch = insertsRows.slice(i, i + batchSize);
    const { data: ins, error: eIns } = await db.from("wms_source_rows")
      .upsert(batch, { onConflict: "source_file_id,row_fingerprint" })
      .select("id,row_fingerprint");
    if (eIns) return bad(500, "source_rows_failed", eIns.message);
    (ins ?? []).forEach((x:any) => fingerToId.set(x.row_fingerprint, x.id));
  }

  const factsFinal = upsertsFacts.map((f:any, idx:number) => {
    const fp = insertsRows[idx].row_fingerprint;
    return { ...f, source_row_id: fingerToId.get(fp) ?? null };
  });

  for (let i = 0; i < factsFinal.length; i += batchSize) {
    const batch = factsFinal.slice(i, i + batchSize);
    const { error: eUp } = await db.from("wms_billing_trip_fact")
      .upsert(batch, { onConflict: "warehouse_code,business_line_id" });
    if (eUp) return bad(500, "upsert_failed", eUp.message);
  }

  await db.from("wms_import_jobs").update({ status: "done", total_rows: total, ok_rows: total })
    .eq("id", job.id);

  return ok({ job_id: job.id, source_file_id: sourceFileId, total_rows: total });
});
