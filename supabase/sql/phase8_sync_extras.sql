-- Phase 8 extras (optional but recommended)
-- Device + sync state helpers for Option B

create table if not exists wms_devices (
  device_id text primary key,
  identity_id uuid references wms_identities(id) on delete cascade,
  warehouse_code text not null,
  last_seen_iso text,
  created_at timestamptz not null default now()
);

create index if not exists wms_devices_warehouse_code_idx on wms_devices(warehouse_code);

create table if not exists wms_sync_state (
  identity_id uuid references wms_identities(id) on delete cascade,
  warehouse_code text not null,
  device_id text references wms_devices(device_id) on delete set null,
  last_sync_iso text,
  updated_at timestamptz not null default now(),
  primary key (identity_id, warehouse_code, device_id)
);

create index if not exists wms_sync_state_warehouse_code_idx on wms_sync_state(warehouse_code);
