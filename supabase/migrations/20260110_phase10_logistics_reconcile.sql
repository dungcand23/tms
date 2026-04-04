-- Phase 10: Logistics Reconciliation Suite (Sale vs Billing) + Go-live Hardening
-- Aligns with existing WMS Pro schema (Phase 9) and naming conventions (wms_*).
-- Scope:
-- - Provenance: wms_source_files / wms_source_rows (file/sheet/row/raw/fingerprint)
-- - Sale fact grain: 1 DO (Book4 template)
-- - Billing fact grain: 1 trip/plate/date (YCH monthly billing template)
-- - Synthetic keys: business_line_id (idempotent) + source_row_id link
-- - Contract/Rates: versioned, effective dates
-- - Cost breakdown: component table
-- - POD events: proof links
-- - Location alias mapping: reduces unknown ship-to
--
-- Notes:
-- - Uses warehouse_code as the primary tenant scope (Phase 9 standard).
-- - Adds optional company_id for future multi-company expansion.

begin;

create extension if not exists unaccent;
create extension if not exists pg_trgm;

-- ---------- Provenance ----------
create table if not exists public.wms_source_files (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  warehouse_code text not null,
  file_name text,
  source_type text not null, -- 'sale'|'billing'|'pivot' etc
  storage_bucket text,
  storage_path text,
  file_hash text not null,
  file_version int not null default 1,
  imported_at timestamptz not null default now(),
  imported_by uuid,
  meta jsonb not null default '{}'::jsonb,
  unique(warehouse_code, source_type, file_hash, file_version)
);

create table if not exists public.wms_source_rows (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  warehouse_code text not null,
  source_file_id uuid not null references public.wms_source_files(id) on delete cascade,
  sheet_name text not null,
  row_number int not null,
  row_fingerprint text not null,
  raw_row jsonb not null,
  parsed_fields jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique(source_file_id, sheet_name, row_number),
  unique(source_file_id, row_fingerprint)
);

create index if not exists idx_wms_source_rows_lookup
  on public.wms_source_rows(warehouse_code, source_file_id, sheet_name, row_number);

-- ---------- Sale DO fact ----------
create table if not exists public.wms_sale_do_fact (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  warehouse_code text not null,
  source_row_id uuid references public.wms_source_rows(id),
  business_line_id text not null, -- synthetic key for upsert (stable)
  do_no text,
  so_no text,
  shipment_no text,
  do_date date,
  pickup_date date,
  delivery_date date,
  vendor_code text,
  plate_no text,
  driver_name text,
  sold_to_code text,
  sold_to_name text,
  ship_to_code text,
  ship_to_name text,
  from_location text,
  to_location text,
  route_code text,
  gross_value_raw text,
  gross_unit_raw text,
  normalized_kg numeric,
  measurement_type text not null default 'WEIGHT', -- WEIGHT|VOLUME|COST|UNKNOWN
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(warehouse_code, business_line_id)
);

create index if not exists idx_sale_do_dates on public.wms_sale_do_fact(warehouse_code, do_date, pickup_date, delivery_date);
create index if not exists idx_sale_do_search on public.wms_sale_do_fact using gin (unaccent(coalesce(do_no,'') || ' ' || coalesce(ship_to_name,'') || ' ' || coalesce(plate_no,'')) gin_trgm_ops);

-- ---------- Billing trip fact ----------
create table if not exists public.wms_billing_trip_fact (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  warehouse_code text not null,
  source_row_id uuid references public.wms_source_rows(id),
  business_line_id text not null,
  vendor_code text not null,
  invoice_no text,
  statement_period text, -- e.g. '2022-03'
  departure_date date,
  arrival_date date,
  from_code text,
  from_name text,
  to_code text,
  to_name text,
  route_text text,
  route_code text,
  plate_no text,
  truck_type text,
  booking_kg numeric,
  booking_cbm numeric,
  actual_kg numeric,
  actual_cbm numeric,
  drop_points int,
  unit_price_vnd numeric,
  vnd_per_kg numeric,
  vnd_per_cbm numeric,
  total_fee_vnd numeric,
  computed_cost_vnd numeric,
  rate_basis text, -- KG|CBM|TRIP
  contract_version_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(warehouse_code, business_line_id)
);

create index if not exists idx_billing_trip_dates on public.wms_billing_trip_fact(warehouse_code, departure_date, arrival_date);
create index if not exists idx_billing_trip_plate on public.wms_billing_trip_fact(warehouse_code, plate_no);

-- ---------- Contract/Rates (versioned) ----------
create table if not exists public.wms_vendors (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  vendor_code text not null,
  vendor_name text,
  meta jsonb not null default '{}'::jsonb,
  unique(coalesce(company_id, gen_random_uuid()), vendor_code) deferrable initially deferred
);

-- We can't have unique across nullable company_id cleanly without partial index.
-- Create practical unique index per (vendor_code) within a warehouse scope handled in app.

create table if not exists public.wms_contracts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  vendor_code text not null,
  contract_code text not null,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  meta jsonb not null default '{}'::jsonb,
  unique(coalesce(company_id, gen_random_uuid()), vendor_code, contract_code) deferrable initially deferred
);

create table if not exists public.wms_contract_versions (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  contract_id uuid not null references public.wms_contracts(id) on delete cascade,
  version_no int not null,
  effective_from date not null,
  effective_to date,
  pricing_model text not null default 'STANDARD',
  notes text,
  meta jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique(contract_id, version_no)
);

create table if not exists public.wms_rate_cards (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  contract_version_id uuid not null references public.wms_contract_versions(id) on delete cascade,
  route_code text not null,
  truck_type text,
  basis text not null, -- KG|CBM|TRIP
  unit_price_vnd numeric not null,
  min_charge_vnd numeric,
  rules jsonb not null default '{}'::jsonb,
  unique(contract_version_id, route_code, coalesce(truck_type,''), basis)
);

create index if not exists idx_rate_cards_lookup
  on public.wms_rate_cards(contract_version_id, route_code, basis);

-- ---------- Cost breakdown ----------
create table if not exists public.wms_billing_charge_components (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  billing_trip_id uuid not null references public.wms_billing_trip_fact(id) on delete cascade,
  component_type text not null, -- base|fuel|drop|toll|detention|inspection|porter|other
  amount_vnd numeric,
  raw_label text,
  raw_amount numeric,
  raw_currency text,
  source_row_id uuid references public.wms_source_rows(id),
  created_at timestamptz not null default now()
);
create index if not exists idx_billing_components_trip
  on public.wms_billing_charge_components(warehouse_code, billing_trip_id);

-- ---------- POD events ----------
create table if not exists public.wms_pod_events (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  entity_type text not null, -- sale_do|billing_trip|recon_pair
  entity_id uuid not null,
  event_type text not null, -- departed|arrived|delivered|failed|signed
  event_time timestamptz,
  location_text text,
  proof_bucket text,
  proof_path text,
  captured_by uuid,
  source_row_id uuid references public.wms_source_rows(id),
  created_at timestamptz not null default now()
);
create index if not exists idx_pod_events_entity
  on public.wms_pod_events(warehouse_code, entity_type, entity_id);

-- ---------- Location alias mapping (uses existing wms_locations table) ----------
create or replace function public.wms_normalize_text_vi(input text)
returns text language sql immutable as $$
  select regexp_replace(lower(unaccent(coalesce(input,''))), '\s+', ' ', 'g');
$$;

create table if not exists public.wms_location_aliases (
  id uuid primary key default gen_random_uuid(),
  company_id uuid,
  warehouse_code text not null,
  source_system text not null default 'manual',
  alias_text text not null,
  normalized_alias text not null,
  location_id text references public.wms_locations(id),
  confidence numeric not null default 0,
  status text not null default 'pending', -- pending|approved|rejected
  approved_by uuid,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  unique(warehouse_code, source_system, normalized_alias)
);

create index if not exists idx_loc_alias_trgm
  on public.wms_location_aliases using gin (unaccent(normalized_alias) gin_trgm_ops);

-- ---------- Route mapping (warehouse + ship_to -> route_code) ----------
create table if not exists public.wms_route_map (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  ship_to_code text not null,
  route_code text not null,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  unique(warehouse_code, ship_to_code)
);

-- ---------- Import jobs (chunked, retry) ----------
create table if not exists public.wms_import_jobs (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  source_file_id uuid references public.wms_source_files(id),
  source_type text not null,
  status text not null default 'queued', -- queued|running|processing|partial|done|failed
  file_hash text,
  file_name text,
  file_version int not null default 1,
  imported_at timestamptz not null default now(),
  imported_by uuid,
  total_rows int not null default 0,
  ok_rows int not null default 0,
  issue_rows int not null default 0,
  reject_rows int not null default 0,
  meta jsonb not null default '{}'::jsonb
);

create table if not exists public.wms_import_job_chunks (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.wms_import_jobs(id) on delete cascade,
  chunk_index int not null,
  row_start int not null,
  row_end int not null,
  status text not null default 'queued', -- queued|running|done|failed
  attempt_count int not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(job_id, chunk_index)
);

-- ---------- Issues + manual overrides (overlay) ----------
create table if not exists public.wms_issues (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  entity_type text not null, -- sale_do|billing_trip|import_job|route_map|measurement
  entity_id uuid,
  severity text not null default 'warning', -- warning|error
  issue_code text not null,
  message text,
  status text not null default 'open', -- open|muted|resolved
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  resolved_by uuid,
  meta jsonb not null default '{}'::jsonb
);

create table if not exists public.wms_manual_overrides (
  id uuid primary key default gen_random_uuid(),
  warehouse_code text not null,
  entity_type text not null, -- sale_do|billing_trip
  entity_id uuid not null,
  field_name text not null,
  value jsonb,
  created_at timestamptz not null default now(),
  created_by uuid not null,
  unique(warehouse_code, entity_type, entity_id, field_name)
);

-- ---------- Global search helper view ----------
-- Build searchable text (accent-insensitive) for both facts
create or replace view public.wms_search_index as
select 'sale_do'::text as entity_type, id as entity_id, warehouse_code,
       unaccent(coalesce(do_no,'') || ' ' || coalesce(so_no,'') || ' ' || coalesce(shipment_no,'') || ' ' ||
                coalesce(plate_no,'') || ' ' || coalesce(driver_name,'') || ' ' ||
                coalesce(ship_to_code,'') || ' ' || coalesce(ship_to_name,'') || ' ' || coalesce(route_code,'')) as searchable
from public.wms_sale_do_fact
union all
select 'billing_trip'::text as entity_type, id as entity_id, warehouse_code,
       unaccent(coalesce(invoice_no,'') || ' ' || coalesce(plate_no,'') || ' ' || coalesce(route_code,'') || ' ' ||
                coalesce(from_name,'') || ' ' || coalesce(to_name,'')) as searchable
from public.wms_billing_trip_fact;

create index if not exists idx_wms_search_index_trgm
  on public.wms_sale_do_fact using gin (unaccent(coalesce(do_no,'') || ' ' || coalesce(ship_to_name,'') || ' ' || coalesce(plate_no,'')) gin_trgm_ops);

commit;
