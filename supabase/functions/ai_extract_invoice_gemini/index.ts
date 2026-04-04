// Supabase Edge Function: ai_extract_invoice_gemini
// Purpose: Read invoice image/PDF from Storage, call Gemini Vision + Structured Output,
// then store results into wms_invoices + wms_invoice_items.
//
// Secrets required:
// - GEMINI_API_KEY
// - SUPABASE_SERVICE_ROLE_KEY
// Optional:
// - APP_ALLOWED_ORIGIN (for stricter CORS)
// - GEMINI_MODEL (default: gemini-2.5-flash-lite)

import { serve } from 'https://deno.land/std@0.224.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

const APP_ALLOWED_ORIGIN = Deno.env.get('APP_ALLOWED_ORIGIN') ?? '*';
const GEMINI_MODEL = Deno.env.get('GEMINI_MODEL') ?? 'gemini-2.5-flash-lite';
const MAX_FILE_BYTES = 20 * 1024 * 1024;
const SUPPORTED_MIME_TYPES = new Set([
  'application/pdf',
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
]);

const corsHeaders = {
  'Access-Control-Allow-Origin': APP_ALLOWED_ORIGIN,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function toBase64(buf: ArrayBuffer): string {
  const bytes = new Uint8Array(buf);
  const chunkSize = 0x8000;
  let binary = '';
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

function sanitizeInvoiceDate(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed) return null;
  const isoLike = /^\d{4}-\d{2}-\d{2}$/;
  if (isoLike.test(trimmed)) return trimmed;
  return trimmed;
}

function coerceNumber(value: unknown): number | null {
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (typeof value === 'string') {
    const normalized = value.replaceAll(',', '').trim();
    if (!normalized) return null;
    const parsed = Number(normalized);
    return Number.isFinite(parsed) ? parsed : null;
  }
  return null;
}

async function fetchGeminiJson(params: {
  apiKey: string;
  mimeType: string;
  base64Data: string;
}): Promise<Record<string, unknown>> {
  const schema = {
    type: 'object',
    properties: {
      invoice_no: { type: 'string', nullable: true },
      invoice_date: { type: 'string', nullable: true, description: 'YYYY-MM-DD if possible' },
      currency: { type: 'string', nullable: true },
      seller: {
        type: 'object',
        nullable: true,
        properties: {
          name: { type: 'string', nullable: true },
          tax_id: { type: 'string', nullable: true },
          address: { type: 'string', nullable: true },
        },
      },
      buyer: {
        type: 'object',
        nullable: true,
        properties: {
          name: { type: 'string', nullable: true },
          tax_id: { type: 'string', nullable: true },
          address: { type: 'string', nullable: true },
        },
      },
      subtotal: { type: 'number', nullable: true },
      tax_total: { type: 'number', nullable: true },
      total: { type: 'number', nullable: true },
      items: {
        type: 'array',
        items: {
          type: 'object',
          properties: {
            description: { type: 'string', nullable: true },
            qty: { type: 'number', nullable: true },
            uom: { type: 'string', nullable: true },
            unit_price: { type: 'number', nullable: true },
            amount: { type: 'number', nullable: true },
          },
        },
      },
      extra_fields: {
        type: 'array',
        items: {
          type: 'object',
          properties: {
            key: { type: 'string' },
            value: { type: 'string', nullable: true },
          },
          required: ['key'],
        },
      },
      notes: { type: 'string', nullable: true },
    },
    required: ['items', 'extra_fields'],
  };

  const prompt =
    'Bạn là hệ thống trích xuất dữ liệu hóa đơn. ' +
    'Không được bịa. Không thấy thì null. ' +
    'Chuẩn hóa ngày theo YYYY-MM-DD nếu đọc được. ' +
    'Trả về JSON đúng schema. ' +
    'items: bảng hàng nếu có; nếu không có, items có thể rỗng. ' +
    'extra_fields: các thông tin khác theo từng công ty.';

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 25000);

  try {
    const geminiResp = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`,
      {
        method: 'POST',
        headers: {
          'x-goog-api-key': params.apiKey,
          'Content-Type': 'application/json',
        },
        signal: controller.signal,
        body: JSON.stringify({
          contents: [
            { role: 'user', parts: [{ text: prompt }] },
            {
              role: 'user',
              parts: [{ inlineData: { mimeType: params.mimeType, data: params.base64Data } }],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
            responseJsonSchema: schema,
          },
        }),
      },
    );

    if (!geminiResp.ok) {
      const errText = await geminiResp.text();
      throw new Error(`GEMINI_ERROR:${geminiResp.status}:${errText.slice(0, 1200)}`);
    }

    const geminiJson = await geminiResp.json();
    const outText = geminiJson?.candidates?.[0]?.content?.parts?.[0]?.text;
    if (!outText) {
      throw new Error('EMPTY_GEMINI_OUTPUT');
    }

    try {
      return JSON.parse(outText);
    } catch {
      const cleaned = outText.trim().replace(/```json|```/g, '');
      return JSON.parse(cleaned);
    }
  } finally {
    clearTimeout(timeout);
  }
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'METHOD_NOT_ALLOWED' }, 405);

  try {
    const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
    const SUPABASE_ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!;
    const SERVICE_ROLE = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const GEMINI_API_KEY = Deno.env.get('GEMINI_API_KEY')!;

    if (!GEMINI_API_KEY) return json({ error: 'MISSING_GEMINI_API_KEY' }, 500);
    if (!SERVICE_ROLE) return json({ error: 'MISSING_SUPABASE_SERVICE_ROLE_KEY' }, 500);

    const authHeader = req.headers.get('Authorization') || '';
    if (!authHeader.startsWith('Bearer ')) return json({ error: 'UNAUTHORIZED' }, 401);

    const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(SUPABASE_URL, SERVICE_ROLE);

    const { data: userRes, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userRes?.user) return json({ error: 'UNAUTHORIZED' }, 401);
    const userId = userRes.user.id;

    const body = await req.json();
    const warehouse_code = (body.warehouse_code ?? '').toString();
    const invoice_id = (body.invoice_id ?? '').toString();
    const attachment_id = (body.attachment_id ?? '').toString();

    if (!warehouse_code || !invoice_id || !attachment_id) {
      return json({ error: 'MISSING_PARAMS', required: ['warehouse_code', 'invoice_id', 'attachment_id'] }, 400);
    }

    const { data: allowedData, error: allowedErr } = await userClient.rpc('allowed_warehouses');
    if (allowedErr) return json({ error: 'ALLOWED_WAREHOUSES_FAILED', detail: String(allowedErr) }, 500);
    const allowedList: string[] = Array.isArray(allowedData)
      ? allowedData.map((e: Record<string, unknown>) => (e.warehouse_code ?? '').toString())
      : [];
    if (!allowedList.includes(warehouse_code)) return json({ error: 'FORBIDDEN_WAREHOUSE' }, 403);

    const { data: att, error: attErr } = await userClient
      .from('wms_attachments')
      .select('id, warehouse_code, file_path, mime')
      .eq('id', attachment_id)
      .single();

    if (attErr || !att) return json({ error: 'ATTACHMENT_NOT_FOUND' }, 404);
    if ((att.warehouse_code ?? '') !== warehouse_code) {
      return json({ error: 'ATTACHMENT_WAREHOUSE_MISMATCH' }, 400);
    }

    const mimeType = (att.mime ?? 'application/octet-stream').toString().toLowerCase();
    if (!SUPPORTED_MIME_TYPES.has(mimeType)) {
      return json({ error: 'UNSUPPORTED_MIME_TYPE', mime: mimeType }, 400);
    }

    const { data: blob, error: dlErr } = await adminClient.storage.from('wms_attachments').download(att.file_path);
    if (dlErr || !blob) return json({ error: 'DOWNLOAD_FAILED', detail: String(dlErr) }, 400);

    const ab = await blob.arrayBuffer();
    if (ab.byteLength > MAX_FILE_BYTES) {
      return json({ error: 'FILE_TOO_LARGE', limit_mb: 20 }, 400);
    }

    const extracted = await fetchGeminiJson({
      apiKey: GEMINI_API_KEY,
      mimeType,
      base64Data: toBase64(ab),
    });

    const invRow = {
      id: invoice_id,
      warehouse_code,
      status: 'DRAFT',
      invoice_no: (extracted.invoice_no ?? null) as string | null,
      invoice_date: sanitizeInvoiceDate(extracted.invoice_date),
      seller_name: (extracted?.seller as Record<string, unknown> | undefined)?.name ?? null,
      seller_tax_id: (extracted?.seller as Record<string, unknown> | undefined)?.tax_id ?? null,
      buyer_name: (extracted?.buyer as Record<string, unknown> | undefined)?.name ?? null,
      buyer_tax_id: (extracted?.buyer as Record<string, unknown> | undefined)?.tax_id ?? null,
      currency: (extracted.currency ?? 'VND') as string,
      subtotal: coerceNumber(extracted.subtotal),
      tax_total: coerceNumber(extracted.tax_total),
      total: coerceNumber(extracted.total),
      attachment_id,
      payload: { extracted, model: GEMINI_MODEL },
      notes: (extracted.notes ?? null) as string | null,
      created_by: userId,
    };

    const { error: upErr } = await adminClient.from('wms_invoices').upsert(invRow, { onConflict: 'id' });
    if (upErr) return json({ error: 'DB_UPSERT_INVOICE_FAILED', detail: String(upErr) }, 500);

    await adminClient.from('wms_invoice_items').delete().eq('invoice_id', invoice_id);

    const items: Record<string, unknown>[] = Array.isArray(extracted.items)
      ? (extracted.items as Record<string, unknown>[])
      : [];

    const rows = items.map((it, idx) => ({
      id: crypto.randomUUID(),
      warehouse_code,
      invoice_id,
      line_no: idx + 1,
      description: (it.description ?? null) as string | null,
      qty: coerceNumber(it.qty),
      uom: (it.uom ?? null) as string | null,
      unit_price: coerceNumber(it.unit_price),
      amount: coerceNumber(it.amount),
      sku_id: null,
      payload: { raw: it },
    }));

    if (rows.length > 0) {
      const { error: insErr } = await adminClient.from('wms_invoice_items').insert(rows);
      if (insErr) return json({ error: 'DB_INSERT_ITEMS_FAILED', detail: String(insErr) }, 500);
    }

    return json({ ok: true, invoice_id, items_count: rows.length, model: GEMINI_MODEL });
  } catch (e) {
    return json({ error: 'UNHANDLED', detail: String(e) }, 500);
  }
});
