-- Option B: Firebase Google Login + Supabase DB (no Supabase Auth on client)
-- Run AFTER: supabase_schema_phase9_final.sql
--
-- What this does:
-- 1) Creates identity tables for external auth (Firebase now, can add others later)
-- 2) Adds owner/actor columns to key tables so you can query by user and audit properly
--
-- Recommended runtime model:
-- - Flutter authenticates with Firebase (Google)
-- - Flutter calls Supabase Edge Functions with Firebase ID token
-- - Edge Functions verify token, enforce permissions, then write/read DB using service_role

-- 1) External identities (users)
create table if not exists public.wms_identities (
  identity_id text primary key,          -- e.g. 'fb:<firebase_uid>'
  provider text not null,                -- 'firebase'
  external_uid text not null,            -- firebase uid
  email text,
  full_name text,
  role text not null default 'staff',    -- admin/supervisor/poster/staff/viewer/auditor
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists uq_wms_identities_provider_uid
  on public.wms_identities(provider, external_uid);

create table if not exists public.wms_identity_warehouses (
  identity_id text not null references public.wms_identities(identity_id) on delete cascade,
  warehouse_code text not null,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (identity_id, warehouse_code)
);

-- updated_at trigger (reuse if already exists)
create or replace function public.wms_set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'trg_identities_updated_at') then
    create trigger trg_identities_updated_at before update on public.wms_identities
    for each row execute function public.wms_set_updated_at();
  end if;
end$$;

-- 2) Add owner/actor columns to key tables (optional but recommended)
alter table public.wms_documents
  add column if not exists created_by_identity_id text,
  add column if not exists updated_by_identity_id text;

alter table public.wms_transports
  add column if not exists owner_identity_id text,
  add column if not exists created_by_identity_id text,
  add column if not exists updated_by_identity_id text;

alter table public.wms_transport_stops
  add column if not exists owner_identity_id text;

alter table public.wms_route_plans
  add column if not exists owner_identity_id text;

alter table public.wms_saved_views
  add column if not exists owner_identity_id text;

create index if not exists idx_docs_created_by on public.wms_documents(created_by_identity_id);
create index if not exists idx_transport_owner on public.wms_transports(owner_identity_id);
create index if not exists idx_route_owner on public.wms_route_plans(owner_identity_id);

-- 3) DEMO convenience: you can auto-assign WH1 on first login in Edge Function
