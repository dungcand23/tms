-- WMS Pro - Supabase FINAL (up to Phase 9)
-- This is the "never ask again" script: Phase 4/5 + Phase 6/7/8/9 foundations.
-- Safe to run multiple times (CREATE IF NOT EXISTS).
--
-- How to use:
-- 1) Supabase SQL Editor -> run ALL
-- 2) DEV/TEST: keep RLS OFF (fastest)
-- 3) PRODUCTION: keep RLS ON (section at bottom already enables + policies)
--
-- IMPORTANT SECURITY NOTE:
-- - In production, DO NOT allow client to directly write ledger/balances.
--   Prefer server-side posting (Edge Function/RPC with service role).
--
create extension if not exists pgcrypto;

-- =============================================================================
-- A) CORE DATA (Phase 4/5 compatible with current app sync)
-- =============================================================================

-- MASTER
create table if not exists public.wms_skus (
  id text primary key,
  warehouse_code text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_skus_wh on public.wms_skus(warehouse_code);

create table if not exists public.wms_uoms (
  id text primary key,
  warehouse_code text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_uoms_wh on public.wms_uoms(warehouse_code);

create table if not exists public.wms_locations (
  id text primary key,
  warehouse_code text not null,
  code text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_locations_wh on public.wms_locations(warehouse_code);
create index if not exists idx_wms_locations_code on public.wms_locations(warehouse_code, code);

create table if not exists public.wms_lots (
  id text primary key,
  warehouse_code text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_lots_wh on public.wms_lots(warehouse_code);

-- DOCUMENTS
create table if not exists public.wms_documents (
  id text primary key,
  warehouse_code text not null,
  doc_no text not null,
  doc_type text not null,
  status text not null,
  updated_at_iso text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_docs_wh on public.wms_documents(warehouse_code);
create index if not exists idx_wms_docs_lookup on public.wms_documents(warehouse_code, doc_no);
create index if not exists idx_wms_docs_status on public.wms_documents(warehouse_code, status);

-- BALANCES
create table if not exists public.wms_balances (
  key text primary key,
  warehouse_code text not null,
  location_id text not null,
  sku_id text not null,
  lot_id text not null,
  status text not null,
  qty_base numeric not null,
  updated_at_iso text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_bal_wh on public.wms_balances(warehouse_code);
create index if not exists idx_wms_bal_sku on public.wms_balances(warehouse_code, sku_id);
create index if not exists idx_wms_bal_loc on public.wms_balances(warehouse_code, location_id);

-- LEDGER
create table if not exists public.wms_ledger (
  id text primary key,
  warehouse_code text not null,
  ts_iso text not null,
  doc_id text not null,
  doc_no text not null,
  doc_type text not null,
  line_id text not null,
  location_id text not null,
  sku_id text not null,
  lot_id text not null,
  status text not null,
  delta_base numeric not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_ledger_wh on public.wms_ledger(warehouse_code);
create index if not exists idx_wms_ledger_doc on public.wms_ledger(warehouse_code, doc_no);
create index if not exists idx_wms_ledger_sku on public.wms_ledger(warehouse_code, sku_id);
create index if not exists idx_wms_ledger_loc on public.wms_ledger(warehouse_code, location_id);

-- Realtime-friendly
alter table public.wms_documents replica identity full;
alter table public.wms_balances replica identity full;
alter table public.wms_ledger replica identity full;

-- =============================================================================
-- B) PHASE 5 (workflow safety)
-- =============================================================================

-- Reason codes
create table if not exists public.wms_reason_codes (
  id text primary key,
  warehouse_code text not null,
  kind text not null, -- ADJUST / REVERSE
  code text not null,
  name text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_reason_wh on public.wms_reason_codes(warehouse_code);
create unique index if not exists uq_wms_reason_kind_code on public.wms_reason_codes(warehouse_code, kind, code);

-- Seed WH1 (safe)
insert into public.wms_reason_codes (id, warehouse_code, kind, code, name)
values
  ('rc_adj_damage', 'WH1', 'ADJUST',  'DAMAGE', 'Hư hỏng'),
  ('rc_adj_loss',   'WH1', 'ADJUST',  'LOSS',   'Thất thoát'),
  ('rc_adj_found',  'WH1', 'ADJUST',  'FOUND',  'Tìm thấy'),
  ('rc_adj_cycle',  'WH1', 'ADJUST',  'CYCLE',  'Chênh lệch kiểm kê'),
  ('rc_rev_qty',    'WH1', 'REVERSE', 'WRONG_QTY', 'Sai số lượng'),
  ('rc_rev_loc',    'WH1', 'REVERSE', 'WRONG_LOC', 'Sai vị trí'),
  ('rc_rev_lot',    'WH1', 'REVERSE', 'WRONG_LOT', 'Sai LOT')
on conflict (id) do nothing;

-- Audit log
create table if not exists public.wms_audit_log (
  id text primary key,
  warehouse_code text not null,
  ts_iso text not null,
  actor text not null,
  entity_type text not null,
  entity_id text not null,
  action text not null,
  note text,
  before jsonb,
  after jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_audit_wh on public.wms_audit_log(warehouse_code);
create index if not exists idx_wms_audit_entity on public.wms_audit_log(warehouse_code, entity_type, entity_id);

-- =============================================================================
-- C) TRANSPORT (Phase 4 feature, Phase 9-ready)
-- =============================================================================
create table if not exists public.wms_transports (
  id text primary key,
  warehouse_code text not null,
  trip_no text not null,
  status text not null, -- DRAFT/ASSIGNED/IN_PROGRESS/DONE
  updated_at_iso text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_transport_wh on public.wms_transports(warehouse_code);
create index if not exists idx_wms_transport_status on public.wms_transports(warehouse_code, status);
create unique index if not exists uq_wms_transport_trip on public.wms_transports(warehouse_code, trip_no);

create table if not exists public.wms_transport_stops (
  id text primary key,
  transport_id text not null,
  warehouse_code text not null,
  seq int not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_stops_transport on public.wms_transport_stops(warehouse_code, transport_id);
create index if not exists idx_wms_stops_seq on public.wms_transport_stops(warehouse_code, transport_id, seq);

-- =============================================================================
-- D) PHASE 6 (speed/UX): saved views, templates, scan profiles
-- =============================================================================

-- Saved Views (Documents/Inventory/Ledger filters)
create table if not exists public.wms_saved_views (
  id text primary key,
  warehouse_code text not null,
  module text not null,        -- 'documents' | 'inventory' | 'ledger' | ...
  name text not null,
  is_default boolean not null default false,
  payload jsonb not null,      -- store filter/sort columns config
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_views_wh on public.wms_saved_views(warehouse_code);
create index if not exists idx_wms_views_module on public.wms_saved_views(warehouse_code, module);

-- Document Templates
create table if not exists public.wms_doc_templates (
  id text primary key,
  warehouse_code text not null,
  doc_type text not null,
  name text not null,
  payload jsonb not null, -- header defaults + lines template
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_tpl_wh on public.wms_doc_templates(warehouse_code);
create index if not exists idx_wms_tpl_type on public.wms_doc_templates(warehouse_code, doc_type);

-- Scan profile (barcode rules)
create table if not exists public.wms_scan_profiles (
  id text primary key,
  warehouse_code text not null,
  name text not null,
  payload jsonb not null, -- e.g. {"prefixes":{"LOC:":"location","SKU:":"sku","LOT:":"lot","QTY:":"qty"}}
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_scan_wh on public.wms_scan_profiles(warehouse_code);

-- =============================================================================
-- E) PHASE 7 (reports/export): export jobs + snapshots
-- =============================================================================

-- Export job tracking (CSV/Excel generation can be done by Edge Function later)
create table if not exists public.wms_export_jobs (
  id text primary key,
  warehouse_code text not null,
  kind text not null,         -- 'inventory' | 'ledger' | 'documents'
  status text not null,       -- 'PENDING'|'RUNNING'|'DONE'|'FAILED'
  params jsonb not null,
  file_path text,             -- storage path when done
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_export_wh on public.wms_export_jobs(warehouse_code);
create index if not exists idx_wms_export_status on public.wms_export_jobs(warehouse_code, status);

-- Daily snapshot (optional, helps dashboards/trends without heavy queries)
create table if not exists public.wms_daily_snapshots (
  id text primary key,
  warehouse_code text not null,
  day date not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create unique index if not exists uq_wms_snap_day on public.wms_daily_snapshots(warehouse_code, day);

-- =============================================================================
-- F) PHASE 8 (offline + sync): devices + sync state
-- =============================================================================

create table if not exists public.wms_devices (
  id text primary key,            -- device_id generated by app
  warehouse_code text not null,
  name text,
  last_seen_at timestamptz,
  payload jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_devices_wh on public.wms_devices(warehouse_code);

create table if not exists public.wms_sync_state (
  id text primary key,            -- e.g. "{warehouse}-{device}"
  warehouse_code text not null,
  device_id text not null,
  last_sync_at_iso text,
  payload jsonb,
  created_at timestamptz not null default now()
);
create unique index if not exists uq_wms_sync_state on public.wms_sync_state(warehouse_code, device_id);

-- =============================================================================
-- G) PHASE 9 (money features): pick/putaway, reservations, attachments, routing plan
-- =============================================================================

-- 1) Attachments (photos/docs) for ADJ/CYCLE/Transport/Docs
create table if not exists public.wms_attachments (
  id text primary key,
  warehouse_code text not null,
  entity_type text not null,    -- 'DOC'|'TRANSPORT'|'SKU'|'LOCATION'|...
  entity_id text not null,
  file_path text not null,      -- storage path in bucket
  mime text,
  note text,
  payload jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_attach_wh on public.wms_attachments(warehouse_code);
create index if not exists idx_wms_attach_entity on public.wms_attachments(warehouse_code, entity_type, entity_id);

-- 2) Reservations (to prevent double-pick when many users)
create table if not exists public.wms_reservations (
  id text primary key,
  warehouse_code text not null,
  location_id text not null,
  sku_id text not null,
  lot_id text not null,
  status text not null,
  qty_base numeric not null,
  ref_type text not null,       -- 'DOC'|'ORDER'
  ref_id text not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_res_wh on public.wms_reservations(warehouse_code);
create index if not exists idx_wms_res_ref on public.wms_reservations(warehouse_code, ref_type, ref_id);

-- 3) Orders / Shipping (optional but common for commercial WMS)
create table if not exists public.wms_orders (
  id text primary key,
  warehouse_code text not null,
  order_no text not null,
  kind text not null,           -- 'SO' sales | 'TO' transfer | ...
  status text not null,         -- 'DRAFT'|'RELEASED'|'PICKING'|'SHIPPED'|'CANCELLED'
  updated_at_iso text not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create unique index if not exists uq_wms_orders_no on public.wms_orders(warehouse_code, order_no);
create index if not exists idx_wms_orders_status on public.wms_orders(warehouse_code, status);

create table if not exists public.wms_order_lines (
  id text primary key,
  order_id text not null,
  warehouse_code text not null,
  sku_id text not null,
  qty_base numeric not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_ol_order on public.wms_order_lines(warehouse_code, order_id);
create index if not exists idx_wms_ol_sku on public.wms_order_lines(warehouse_code, sku_id);

-- 4) Pick waves & tasks (pick path)
create table if not exists public.wms_pick_waves (
  id text primary key,
  warehouse_code text not null,
  wave_no text not null,
  status text not null,          -- 'DRAFT'|'RELEASED'|'IN_PROGRESS'|'DONE'|'CANCELLED'
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create unique index if not exists uq_wms_wave_no on public.wms_pick_waves(warehouse_code, wave_no);
create index if not exists idx_wms_wave_status on public.wms_pick_waves(warehouse_code, status);

create table if not exists public.wms_pick_tasks (
  id text primary key,
  warehouse_code text not null,
  wave_id text,
  order_id text,
  seq int not null default 0,
  status text not null,          -- 'OPEN'|'PICKED'|'SKIPPED'|'CANCELLED'
  location_id text not null,
  sku_id text not null,
  lot_id text not null,
  qty_base numeric not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_pick_wh on public.wms_pick_tasks(warehouse_code);
create index if not exists idx_wms_pick_wave on public.wms_pick_tasks(warehouse_code, wave_id);
create index if not exists idx_wms_pick_status on public.wms_pick_tasks(warehouse_code, status);

-- 5) Put-away tasks (put-away suggestion)
create table if not exists public.wms_putaway_tasks (
  id text primary key,
  warehouse_code text not null,
  status text not null,          -- 'OPEN'|'DONE'|'CANCELLED'
  from_location_id text,
  to_location_id text,
  sku_id text not null,
  lot_id text not null,
  qty_base numeric not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_putaway_wh on public.wms_putaway_tasks(warehouse_code);
create index if not exists idx_wms_putaway_status on public.wms_putaway_tasks(warehouse_code, status);

-- 6) Put-away / Pick rules (strategies)
create table if not exists public.wms_putaway_rules (
  id text primary key,
  warehouse_code text not null,
  priority int not null default 100,
  payload jsonb not null,        -- e.g. {"sku":"*", "zone":"A", "strategy":"NEAREST_EMPTY", "maxQty":...}
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_putrules_wh on public.wms_putaway_rules(warehouse_code);

create table if not exists public.wms_pick_rules (
  id text primary key,
  warehouse_code text not null,
  payload jsonb not null,        -- e.g. {"strategy":"FEFO","allowPartial":true,"preferZone":["A","B"]}
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_pickrules_wh on public.wms_pick_rules(warehouse_code);

-- Seed pick rule FEFO for WH1 (safe)
insert into public.wms_pick_rules (id, warehouse_code, payload, is_active)
values ('pickrule_wh1_fefo', 'WH1', '{"strategy":"FEFO","allowPartial":true}', true)
on conflict (id) do nothing;

-- 7) Route plan (for transport optimization / pick path export)
create table if not exists public.wms_route_plans (
  id text primary key,
  warehouse_code text not null,
  kind text not null,          -- 'TRANSPORT'|'PICK_PATH'
  ref_id text,                 -- transport_id or wave_id
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_route_wh on public.wms_route_plans(warehouse_code);
create index if not exists idx_wms_route_ref on public.wms_route_plans(warehouse_code, kind, ref_id);

-- =============================================================================
-- H) OPTIONAL STORAGE BUCKET (attachments)
-- =============================================================================
-- Create in UI: Storage -> New bucket -> name: wms_attachments (private)
-- DO NOT put service_role key in client.

-- =============================================================================
-- I) PRODUCTION SECURITY PACK (Auth + RLS) - OPTIONAL but recommended
-- =============================================================================

-- Profiles / RBAC
create table if not exists public.wms_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'staff', -- admin/supervisor/poster/staff/viewer/auditor
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.wms_user_warehouses (
  user_id uuid not null references auth.users(id) on delete cascade,
  warehouse_code text not null,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (user_id, warehouse_code)
);

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'trg_profiles_updated_at') then
    create trigger trg_profiles_updated_at before update on public.wms_profiles
    for each row execute function public.set_updated_at();
  end if;
end$$;

create or replace function public.current_role()
returns text language sql stable as $$
  select coalesce((select role from public.wms_profiles where user_id = auth.uid()), 'viewer');
$$;

create or replace function public.allowed_warehouses()
returns table(warehouse_code text) language sql stable as $$
  select w.warehouse_code
  from public.wms_user_warehouses w
  where w.user_id = auth.uid();
$$;

create or replace function public.in_allowed_warehouse(_wh text)
returns boolean language sql stable as $$
  select exists (select 1 from public.allowed_warehouses() w where w.warehouse_code = _wh);
$$;

-- Enable RLS
alter table public.wms_profiles enable row level security;
alter table public.wms_user_warehouses enable row level security;

alter table public.wms_skus enable row level security;
alter table public.wms_uoms enable row level security;
alter table public.wms_locations enable row level security;
alter table public.wms_lots enable row level security;
alter table public.wms_documents enable row level security;

alter table public.wms_reason_codes enable row level security;
alter table public.wms_audit_log enable row level security;

alter table public.wms_transports enable row level security;
alter table public.wms_transport_stops enable row level security;

alter table public.wms_saved_views enable row level security;
alter table public.wms_doc_templates enable row level security;
alter table public.wms_scan_profiles enable row level security;

alter table public.wms_export_jobs enable row level security;
alter table public.wms_daily_snapshots enable row level security;

alter table public.wms_devices enable row level security;
alter table public.wms_sync_state enable row level security;

alter table public.wms_attachments enable row level security;
alter table public.wms_reservations enable row level security;
alter table public.wms_orders enable row level security;
alter table public.wms_order_lines enable row level security;
alter table public.wms_pick_waves enable row level security;
alter table public.wms_pick_tasks enable row level security;
alter table public.wms_putaway_tasks enable row level security;
alter table public.wms_putaway_rules enable row level security;
alter table public.wms_pick_rules enable row level security;
alter table public.wms_route_plans enable row level security;

-- For production: balances/ledger read-only for client
alter table public.wms_balances enable row level security;
alter table public.wms_ledger enable row level security;

-- Policies (minimal, safe defaults)

-- profiles: read self or admin
drop policy if exists "profiles_read_self" on public.wms_profiles;
create policy "profiles_read_self" on public.wms_profiles
  for select using (user_id = auth.uid() or public.current_role() = 'admin');

drop policy if exists "profiles_write_admin" on public.wms_profiles;
create policy "profiles_write_admin" on public.wms_profiles
  for all using (public.current_role() = 'admin') with check (public.current_role() = 'admin');

-- user warehouses: read self or admin; write admin
drop policy if exists "uwh_read_self" on public.wms_user_warehouses;
create policy "uwh_read_self" on public.wms_user_warehouses
  for select using (user_id = auth.uid() or public.current_role() = 'admin');

drop policy if exists "uwh_write_admin" on public.wms_user_warehouses;
create policy "uwh_write_admin" on public.wms_user_warehouses
  for all using (public.current_role() = 'admin') with check (public.current_role() = 'admin');

-- Generic read policy template: in allowed warehouse
-- MASTER
drop policy if exists "skus_read" on public.wms_skus;
create policy "skus_read" on public.wms_skus for select using (public.in_allowed_warehouse(warehouse_code));
drop policy if exists "uoms_read" on public.wms_uoms;
create policy "uoms_read" on public.wms_uoms for select using (public.in_allowed_warehouse(warehouse_code));
drop policy if exists "locs_read" on public.wms_locations;
create policy "locs_read" on public.wms_locations for select using (public.in_allowed_warehouse(warehouse_code));
drop policy if exists "lots_read" on public.wms_lots;
create policy "lots_read" on public.wms_lots for select using (public.in_allowed_warehouse(warehouse_code));

-- MASTER write: admin/supervisor
drop policy if exists "skus_write" on public.wms_skus;
create policy "skus_write" on public.wms_skus
  for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'))
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'));

drop policy if exists "uoms_write" on public.wms_uoms;
create policy "uoms_write" on public.wms_uoms
  for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'))
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'));

drop policy if exists "locs_write" on public.wms_locations;
create policy "locs_write" on public.wms_locations
  for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'))
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor'));

drop policy if exists "lots_write" on public.wms_lots;
create policy "lots_write" on public.wms_lots
  for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor','poster'))
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor','poster'));

-- DOCUMENTS: read for allowed; write staff+
drop policy if exists "docs_read" on public.wms_documents;
create policy "docs_read" on public.wms_documents for select using (public.in_allowed_warehouse(warehouse_code));

drop policy if exists "docs_insert" on public.wms_documents;
create policy "docs_insert" on public.wms_documents
  for insert with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor','poster','staff'));

-- updates: staff limited; supervisor/poster/admin broader
drop policy if exists "docs_update_staff" on public.wms_documents;
create policy "docs_update_staff" on public.wms_documents
  for update using (
    public.in_allowed_warehouse(warehouse_code)
    and public.current_role() in ('admin','supervisor','poster','staff')
    and status in ('DRAFT','REJECTED')
  )
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor','poster','staff'));

drop policy if exists "docs_update_supervisor" on public.wms_documents;
create policy "docs_update_supervisor" on public.wms_documents
  for update using (
    public.in_allowed_warehouse(warehouse_code)
    and public.current_role() in ('admin','supervisor','poster')
  )
  with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in ('admin','supervisor','poster'));

-- READ-ONLY balances/ledger (client)
drop policy if exists "balances_read" on public.wms_balances;
create policy "balances_read" on public.wms_balances for select using (public.in_allowed_warehouse(warehouse_code));
drop policy if exists "ledger_read" on public.wms_ledger;
create policy "ledger_read" on public.wms_ledger for select using (public.in_allowed_warehouse(warehouse_code));

-- Other modules: allow read for warehouse; write staff+ unless sensitive
-- Reason codes: read allowed; write admin
drop policy if exists "reason_read" on public.wms_reason_codes;
create policy "reason_read" on public.wms_reason_codes for select using (public.in_allowed_warehouse(warehouse_code));
drop policy if exists "reason_write" on public.wms_reason_codes;
create policy "reason_write" on public.wms_reason_codes for all using (public.current_role() = 'admin') with check (public.current_role() = 'admin');

-- Audit: read allowed (writes should be server-side)
drop policy if exists "audit_read" on public.wms_audit_log;
create policy "audit_read" on public.wms_audit_log for select using (public.in_allowed_warehouse(warehouse_code));

-- Generic helper macro isn't supported in SQL, so we set permissive policies for the rest:
-- Saved views / templates / scan profiles / exports / snapshots / devices / sync state / attachments / reservations / orders / tasks / rules / route plans
-- Read: allowed warehouse
-- Write: admin/supervisor/poster/staff (except exports usually server-side)

-- Utility to apply same policy quickly
create or replace function public._rls_wh_read(_table regclass)
returns void language plpgsql as $$
declare
  t text := _table::text;
begin
  execute format('drop policy if exists "%s_read" on %s', t, t);
  execute format('create policy "%s_read" on %s for select using (public.in_allowed_warehouse(warehouse_code))', t, t);
end $$;

create or replace function public._rls_wh_write(_table regclass)
returns void language plpgsql as $$
declare
  t text := _table::text;
begin
  execute format('drop policy if exists "%s_write" on %s', t, t);
  execute format('create policy "%s_write" on %s for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff'')) with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff''))', t, t);
end $$;

select public._rls_wh_read('public.wms_transports'::regclass);
select public._rls_wh_write('public.wms_transports'::regclass);
select public._rls_wh_read('public.wms_transport_stops'::regclass);
select public._rls_wh_write('public.wms_transport_stops'::regclass);

select public._rls_wh_read('public.wms_saved_views'::regclass);
select public._rls_wh_write('public.wms_saved_views'::regclass);
select public._rls_wh_read('public.wms_doc_templates'::regclass);
select public._rls_wh_write('public.wms_doc_templates'::regclass);
select public._rls_wh_read('public.wms_scan_profiles'::regclass);
select public._rls_wh_write('public.wms_scan_profiles'::regclass);

select public._rls_wh_read('public.wms_daily_snapshots'::regclass);
select public._rls_wh_write('public.wms_daily_snapshots'::regclass);

select public._rls_wh_read('public.wms_devices'::regclass);
select public._rls_wh_write('public.wms_devices'::regclass);
select public._rls_wh_read('public.wms_sync_state'::regclass);
select public._rls_wh_write('public.wms_sync_state'::regclass);

select public._rls_wh_read('public.wms_attachments'::regclass);
select public._rls_wh_write('public.wms_attachments'::regclass);

select public._rls_wh_read('public.wms_reservations'::regclass);
select public._rls_wh_write('public.wms_reservations'::regclass);

select public._rls_wh_read('public.wms_orders'::regclass);
select public._rls_wh_write('public.wms_orders'::regclass);
select public._rls_wh_read('public.wms_order_lines'::regclass);
select public._rls_wh_write('public.wms_order_lines'::regclass);

select public._rls_wh_read('public.wms_pick_waves'::regclass);
select public._rls_wh_write('public.wms_pick_waves'::regclass);
select public._rls_wh_read('public.wms_pick_tasks'::regclass);
select public._rls_wh_write('public.wms_pick_tasks'::regclass);

select public._rls_wh_read('public.wms_putaway_tasks'::regclass);
select public._rls_wh_write('public.wms_putaway_tasks'::regclass);

select public._rls_wh_read('public.wms_putaway_rules'::regclass);
select public._rls_wh_write('public.wms_putaway_rules'::regclass);
select public._rls_wh_read('public.wms_pick_rules'::regclass);
select public._rls_wh_write('public.wms_pick_rules'::regclass);

select public._rls_wh_read('public.wms_route_plans'::regclass);
select public._rls_wh_write('public.wms_route_plans'::regclass);

-- Export jobs: typically server-side only; keep read allowed but write can be admin only (optional)
-- (leave as is; if you want strict, delete the _rls_wh_write call and create admin-only policy)

-- Cleanup helper functions if you want:
-- drop function public._rls_wh_read(regclass);
-- drop function public._rls_wh_write(regclass);

