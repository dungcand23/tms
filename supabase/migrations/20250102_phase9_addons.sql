-- WMS Pro - Supabase Phase 9 Add-ons (OPTIONAL)
-- Run this AFTER: supabase_schema_phase9_final.sql
-- Adds extra commercial tables often needed in real warehouses:
--   1) Replenishment tasks (pick-face replenishment)
--   2) QC/Inspection holds
--   3) Serial number tracking (optional)
--   4) Label/print jobs (optional)
--
-- Safe to re-run (CREATE IF NOT EXISTS)

-- 1) Replenishment tasks (bulk -> pick face)
create table if not exists public.wms_replenishment_tasks (
  id text primary key,
  warehouse_code text not null,
  status text not null,          -- 'OPEN'|'IN_PROGRESS'|'DONE'|'CANCELLED'
  priority int not null default 100,
  from_location_id text,
  to_location_id text,
  sku_id text not null,
  lot_id text not null,
  qty_base numeric not null,
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_repl_wh on public.wms_replenishment_tasks(warehouse_code);
create index if not exists idx_wms_repl_status on public.wms_replenishment_tasks(warehouse_code, status);

-- 2) QC / Inspection (quality hold, inbound inspection, cycle recount)
create table if not exists public.wms_inspections (
  id text primary key,
  warehouse_code text not null,
  entity_type text not null,     -- 'DOC'|'LOT'|'SKU'|'LOCATION'|'PICK_TASK'|...
  entity_id text not null,
  status text not null,          -- 'OPEN'|'PASSED'|'FAILED'|'HOLD'|'CANCELLED'
  payload jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_insp_wh on public.wms_inspections(warehouse_code);
create index if not exists idx_wms_insp_entity on public.wms_inspections(warehouse_code, entity_type, entity_id);

-- 3) Serial tracking (optional)
create table if not exists public.wms_serial_numbers (
  id text primary key,
  warehouse_code text not null,
  sku_id text not null,
  serial text not null,
  status text not null,          -- 'IN_STOCK'|'ALLOCATED'|'SHIPPED'|'SCRAPPED'
  location_id text,
  lot_id text,
  payload jsonb,
  created_at timestamptz not null default now()
);
create unique index if not exists uq_wms_serial on public.wms_serial_numbers(warehouse_code, sku_id, serial);
create index if not exists idx_wms_serial_wh on public.wms_serial_numbers(warehouse_code);

-- 4) Label / Print jobs (optional)
create table if not exists public.wms_label_jobs (
  id text primary key,
  warehouse_code text not null,
  kind text not null,            -- 'DOC'|'LOCATION'|'SKU'|'PALLET'|...
  status text not null,          -- 'PENDING'|'RUNNING'|'DONE'|'FAILED'
  payload jsonb not null,        -- template + params
  created_at timestamptz not null default now()
);
create index if not exists idx_wms_label_wh on public.wms_label_jobs(warehouse_code);
create index if not exists idx_wms_label_status on public.wms_label_jobs(warehouse_code, status);

-- ------------------------------
-- OPTIONAL RLS (only if you enabled RLS pack)
-- Requires helper functions: public.in_allowed_warehouse() and public.current_role()
-- ------------------------------
do $$
declare
  has_func boolean := exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname='public' and p.proname='in_allowed_warehouse'
  );
begin
  if has_func then
    -- enable RLS
    execute 'alter table public.wms_replenishment_tasks enable row level security';
    execute 'alter table public.wms_inspections enable row level security';
    execute 'alter table public.wms_serial_numbers enable row level security';
    execute 'alter table public.wms_label_jobs enable row level security';

    -- read policies
    execute 'drop policy if exists "repl_read" on public.wms_replenishment_tasks';
    execute 'create policy "repl_read" on public.wms_replenishment_tasks for select using (public.in_allowed_warehouse(warehouse_code))';
    execute 'drop policy if exists "insp_read" on public.wms_inspections';
    execute 'create policy "insp_read" on public.wms_inspections for select using (public.in_allowed_warehouse(warehouse_code))';
    execute 'drop policy if exists "serial_read" on public.wms_serial_numbers';
    execute 'create policy "serial_read" on public.wms_serial_numbers for select using (public.in_allowed_warehouse(warehouse_code))';
    execute 'drop policy if exists "label_read" on public.wms_label_jobs';
    execute 'create policy "label_read" on public.wms_label_jobs for select using (public.in_allowed_warehouse(warehouse_code))';

    -- write policies (staff+)
    execute 'drop policy if exists "repl_write" on public.wms_replenishment_tasks';
    execute 'create policy "repl_write" on public.wms_replenishment_tasks for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff'')) with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff''))';
    execute 'drop policy if exists "insp_write" on public.wms_inspections';
    execute 'create policy "insp_write" on public.wms_inspections for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff'')) with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff''))';
    execute 'drop policy if exists "serial_write" on public.wms_serial_numbers';
    execute 'create policy "serial_write" on public.wms_serial_numbers for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff'')) with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff''))';
    execute 'drop policy if exists "label_write" on public.wms_label_jobs';
    execute 'create policy "label_write" on public.wms_label_jobs for all using (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff'')) with check (public.in_allowed_warehouse(warehouse_code) and public.current_role() in (''admin'',''supervisor'',''poster'',''staff''))';
  end if;
end $$;
