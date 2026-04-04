-- Phase 9 (Option B) DB patches for sync performance
-- Safe to run multiple times.

-- Balances are pulled incrementally by updated_at_iso
create index if not exists idx_wms_bal_updated
  on public.wms_balances(warehouse_code, updated_at_iso);

-- Audit log is pulled incrementally by ts_iso
create index if not exists idx_wms_audit_ts
  on public.wms_audit_log(warehouse_code, ts_iso);
