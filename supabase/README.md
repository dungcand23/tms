## SQL apply order (recommended)
1) `supabase_schema_phase9_final.sql` (your file)
2) `supabase_phase9_addons.sql` (your file, if used)
3) `phase10_wms_posting_rpc.sql` (this repo)

Notes:
- `wms_post_document` is server-side posting. Client should never write balances/ledger directly.
- You still need to create a Storage bucket named `wms_attachments` and configure Storage policies (private bucket + RLS).


## Phase 14 - AI Invoice (Gemini)
- Apply SQL patch: `../sql_patch_phase14_ai_invoice_gemini.sql`
- Deploy Edge Function: `ai_extract_invoice_gemini`

### Secrets
```bash
supabase secrets set GEMINI_API_KEY=YOUR_GEMINI_KEY
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVICE_ROLE_KEY
```

### Deploy function
```bash
supabase functions deploy ai_extract_invoice_gemini
```
