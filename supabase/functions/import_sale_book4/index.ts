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
  // accept dd/mm/yyyy or yyyy-mm-dd
  const m1 = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);
  if (m1) {
    const dd = m1[1].padStart(2, "0");
    const mm = m1[2].padStart(2, "0");
    return `${m1[3]}-${mm}-${dd}`;
  }
  const m2 = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
  if (m2) return `${m2[1]}-${m2[2].padStart(2,"0")}-${m2[3].padStart(2,"0")}`;
  return null;
}

function parseMeasurement(rawWeight: any, code: any, alt: any) {
  // You already decided: classify by Code + fallback parse in "Gross Weight"/"Tấn/CBM"
  const codeStr = normText(code).toUpperCase();
  const raw = normText(rawWeight);
  const altStr = normText(alt);

  let measurement_type: "WEIGHT" | "VOLUME" | "COST" | "UNKNOWN" = "UNKNOWN";
  if (codeStr.includes("KG") || codeStr.includes("WEIGHT")) measurement_type = "WEIGHT";
  else if (codeStr.includes("CBM") || codeStr.includes("M3") || codeStr.includes("VOL")) measurement_type = "VOLUME";
  else if (codeStr.includes("VND") || codeStr.includes("COST") || codeStr.includes("PRICE")) measurement_type = "COST";

  // fallback parse
  const combined = `${raw} ${altStr}`;
  const n = combined.match(/([0-9]+(?:\.[0-9]+)?)/);
  const num = n ? Number(n[1]) : null;

  let gross_value_raw = raw || altStr || (num != null ? String(num) : "");
  let gross_unit_raw = "";
  let normalized_kg: number | null = null;

  if (measurement_type === "WEIGHT") {
    // if string mentions tấn/ton then convert to kg
    if (/tấn|ton/i.test(combined) && num != null) normalized_kg = num * 1000;
    else if (num != null) normalized_kg = num; // assume already kg
    gross_unit_raw = /tấn|ton/i.test(combined) ? "TON" : "KG";
  } else if (measurement_type === "VOLUME") {
    gross_unit_raw = "CBM";
  } else if (measurement_type === "COST") {
    gross_unit_raw = "VND";
  }

  return { measurement_type, gross_value_raw, gross_unit_raw, normalized_kg };
}

Deno.serve(async (req) => {
  const body = await readJson(req);
  if ((body as any)._cors_preflight) return new Response("", { status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, x-client-info, apikey, content-type", "access-control-allow-methods": "POST, OPTIONS" } });

  const { warehouse_code, bucket, path, file_name, vendor_code } = body as any;
  if (!warehouse_code || !bucket || !path) return bad(400, "bad_request", "warehouse_code, bucket, path are required");

  const auth = await verifyFirebase(req).catch(() => null);

  const db = supabaseService();

  // Download file from Storage
  const { data: dl, error: eDl } = await db.storage.from(bucket).download(path);
  if (eDl) return bad(500, "download_failed", eDl.message);
  const buf = await dl.arrayBuffer();
  const fileHash = await sha256Hex(buf);

  // Register source file & job
  const { data: sf, error: eSf } = await db.from("wms_source_files").upsert({
    warehouse_code,
    source_type: "sale",
    file_name: file_name ?? path.split("/").pop(),
    storage_bucket: bucket,
    storage_path: path,
    file_hash: fileHash,
    file_version: 1,
    imported_by: auth?.uid ?? null,
  }, { onConflict: "warehouse_code,source_type,file_hash,file_version" }).select("id").maybeSingle();
  if (eSf) return bad(500, "source_file_failed", eSf.message);

  const sourceFileId = sf?.id;
  const { data: job, error: eJob } = await db.from("wms_import_jobs").insert({
    warehouse_code,
    source_file_id: sourceFileId,
    source_type: "sale",
    status: "processing",
    file_hash: fileHash,
    file_name: file_name ?? path.split("/").pop(),
  }).select("id").maybeSingle();
  if (eJob) return bad(500, "job_create_failed", eJob.message);

  // Parse XLSX
  const wb = XLSX.read(buf, { type: "array" });
  const sheetName = wb.SheetNames[0];
  const ws = wb.Sheets[sheetName];
  const rows: any[][] = XLSX.utils.sheet_to_json(ws, { header: 1, defval: null });

  // Find header row containing 'Số DO/DO Number'
  let headerRow = -1;
  for (let i = 0; i < Math.min(rows.length, 40); i++) {
    const line = rows[i].map((x) => (x == null ? "" : String(x))).join("|");
    if (line.includes("Số DO/DO Number")) { headerRow = i; break; }
  }
  if (headerRow < 0) return bad(422, "parse_failed", "Header row not found for Book4 template");

  const header = rows[headerRow].map((h) => (h == null ? "" : String(h).trim()));
  const idx = (name: string) => header.findIndex((h) => h === name);

  const iDO = idx("Số DO/DO Number");
  const iSO = idx("Số SO/SO Number");
  const iShipment = idx("Shipment No.");
  const iDoDate = idx("Ngày DO/DO Date");
  const iVendor = idx("MaNCC/Vendor");
  const iPlate = idx("Số xe/Cont ID");
  const iDriver = idx("Tên tài xế");
  const iSoldTo = idx("MaKH/Sold-to-");
  const iSoldName = idx("Tên KH/Sold. Name");
  const iShipTo = idx("MaDC/Ship-to");
  const iShipName = idx("Ship-to. Name (Điểm đến)");
  const iFrom = idx("Điểm đi");
  const iInv = idx("Số hóa đơn/InvNbr SD");
  const iGross = idx("Trọng lượng/Gross Weight");
  const iCode = idx("Code");
  const iNote = idx("Ghi chú/Note");
  const iPickup = idx("Ngày lấy");
  const iDelivery = idx("Ngày giao");
  const iAlt = idx("Tấn/CBM");

  const insertsRows: any[] = [];
  const upsertsFacts: any[] = [];
  let total = 0;
  let issues = 0;

  for (let r = headerRow + 1; r < rows.length; r++) {
    const row = rows[r];
    if (!row || row.every((x) => x == null || String(x).trim() === "")) continue;

    total++;
    const doNo = normText(row[iDO]);
    const soNo = normText(row[iSO]);
    const shipmentNo = normText(row[iShipment]);
    const doDate = parseDate(row[iDoDate]);
    const pickupDate = parseDate(row[iPickup]);
    const deliveryDate = parseDate(row[iDelivery]);
    const shipToCode = normText(row[iShipTo]);
    const shipToName = normText(row[iShipName]);

    // route lookup by ship_to_code
    let routeCode: string | null = null;
    if (shipToCode) {
      const { data: rm } = await db.from("wms_route_map").select("route_code")
        .eq("warehouse_code", warehouse_code).eq("ship_to_code", shipToCode).maybeSingle();
      routeCode = rm?.route_code ?? null;
      if (!routeCode) {
        issues++;
        await db.from("wms_issues").insert({
          warehouse_code,
          entity_type: "route_map",
          severity: "warning",
          issue_code: "route_missing",
          message: `Missing route mapping for ship_to ${shipToCode}`,
          meta: { ship_to_code: shipToCode, ship_to_name: shipToName },
        });
      }
    }

    const meas = parseMeasurement(row[iGross], row[iCode], iAlt >= 0 ? row[iAlt] : null);
    if (meas.measurement_type === "UNKNOWN") {
      issues++;
      await db.from("wms_issues").insert({
        warehouse_code,
        entity_type: "measurement",
        severity: "warning",
        issue_code: "measurement_unknown",
        message: `Unknown measurement type for DO ${doNo || "(missing)"}`,
        meta: { raw: row[iGross], code: row[iCode], alt: iAlt >= 0 ? row[iAlt] : null },
      });
    }

    const rowFingerprint = await sha256Hex(new TextEncoder().encode(JSON.stringify({
      doNo, soNo, shipmentNo, doDate, pickupDate, deliveryDate, shipToCode, shipToName,
      plate: normText(row[iPlate]), gross: meas.gross_value_raw, unit: meas.gross_unit_raw
    })).buffer);

    const sourceRow = {
      warehouse_code,
      source_file_id: sourceFileId,
      sheet_name: sheetName,
      row_number: r + 1,
      row_fingerprint: rowFingerprint,
      raw_row: Object.fromEntries(header.map((h, i) => [h || `col_${i+1}`, row[i] ?? null])),
      parsed_fields: {
        do_no: doNo,
        ship_to_code: shipToCode,
        route_code: routeCode,
        normalized_kg: meas.normalized_kg,
      },
    };
    insertsRows.push(sourceRow);

    const businessLineId = await sha256Hex(new TextEncoder().encode(`${warehouse_code}|${doNo}|${shipToCode}|${doDate ?? ""}`).buffer);

    upsertsFacts.push({
      warehouse_code,
      source_row_id: null, // filled after inserting source rows
      business_line_id: businessLineId,
      do_no: doNo || null,
      so_no: soNo || null,
      shipment_no: shipmentNo || null,
      do_date: doDate,
      pickup_date: pickupDate,
      delivery_date: deliveryDate,
      vendor_code: normText(row[iVendor]) || vendor_code || null,
      plate_no: normText(row[iPlate]) || null,
      driver_name: normText(row[iDriver]) || null,
      sold_to_code: normText(row[iSoldTo]) || null,
      sold_to_name: normText(row[iSoldName]) || null,
      ship_to_code: shipToCode || null,
      ship_to_name: shipToName || null,
      from_location: normText(row[iFrom]) || null,
      to_location: shipToName || null,
      route_code: routeCode,
      gross_value_raw: meas.gross_value_raw,
      gross_unit_raw: meas.gross_unit_raw,
      normalized_kg: meas.normalized_kg,
      measurement_type: meas.measurement_type,
      note: normText(row[iNote]) || null,
    });
  }

  // Insert source rows in batches and map ids back by fingerprint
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

  // Attach source_row_id and upsert facts
  const factsFinal = upsertsFacts.map((f:any, idx:number) => {
    const fp = insertsRows[idx].row_fingerprint;
    return { ...f, source_row_id: fingerToId.get(fp) ?? null };
  });

  for (let i = 0; i < factsFinal.length; i += batchSize) {
    const batch = factsFinal.slice(i, i + batchSize);
    const { error: eUp } = await db.from("wms_sale_do_fact")
      .upsert(batch, { onConflict: "warehouse_code,business_line_id" });
    if (eUp) return bad(500, "upsert_failed", eUp.message);
  }

  await db.from("wms_import_jobs").update({
    status: "done",
    total_rows: total,
    ok_rows: total - issues,
    issue_rows: issues
  }).eq("id", job.id);

  return ok({ job_id: job.id, source_file_id: sourceFileId, total_rows: total, issue_rows: issues });
});
