\
-- Phase 10: Commercial hardening for WMS posting (server-side)
-- Requires Phase 9 schema already applied.

create extension if not exists pgcrypto;

create or replace function public.wms_balance_key(
  _warehouse_code text,
  _location_id text,
  _sku_id text,
  _lot_id text,
  _status text
) returns text
language sql
immutable
as $$
  select _warehouse_code || '|' || _location_id || '|' || _sku_id || '|' || _lot_id || '|' || _status;
$$;

create or replace function public.wms_upsert_balance(
  _warehouse_code text,
  _location_id text,
  _sku_id text,
  _lot_id text,
  _status text,
  _delta_base numeric,
  _ts_iso text,
  _doc_id text,
  _doc_no text,
  _doc_type text,
  _line_id text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  _key text;
  _cur numeric;
  _new numeric;
begin
  _key := public.wms_balance_key(_warehouse_code, _location_id, _sku_id, _lot_id, _status);

  select qty_base into _cur
  from public.wms_balances
  where key = _key
  for update;

  _cur := coalesce(_cur, 0);
  _new := _cur + _delta_base;

  if _new < 0 then
    raise exception 'Insufficient inventory: key=%, cur=%, delta=%', _key, _cur, _delta_base;
  end if;

  if exists (select 1 from public.wms_balances where key = _key) then
    update public.wms_balances
    set qty_base = _new,
        updated_at_iso = _ts_iso,
        payload = jsonb_build_object(
          'last_doc_id', _doc_id,
          'last_doc_no', _doc_no,
          'last_doc_type', _doc_type,
          'last_line_id', _line_id
        )
    where key = _key;
  else
    insert into public.wms_balances(
      key, warehouse_code, location_id, sku_id, lot_id, status, qty_base, updated_at_iso, payload
    ) values (
      _key, _warehouse_code, _location_id, _sku_id, _lot_id, _status, _new, _ts_iso,
      jsonb_build_object(
        'last_doc_id', _doc_id,
        'last_doc_no', _doc_no,
        'last_doc_type', _doc_type,
        'last_line_id', _line_id
      )
    );
  end if;
end;
$$;

create or replace function public.wms_post_document(_doc_id text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  d record;
  now_iso text := to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
  role text;
  doc_payload jsonb;
  new_payload jsonb;
  line jsonb;

  sku_id text;
  lot_id text;
  status text;
  to_status text;
  from_loc text;
  to_loc text;
  qty numeric;
  loc text;

begin
  -- Auth guard
  role := public.current_role();
  if role not in ('admin', 'supervisor', 'poster') then
    raise exception 'Forbidden: role % cannot post', role;
  end if;

  select *
  into d
  from public.wms_documents
  where id = _doc_id
  for update;

  if not found then
    raise exception 'Document not found: %', _doc_id;
  end if;

  if not public.in_allowed_warehouse(d.warehouse_code) then
    raise exception 'Forbidden: not allowed warehouse %', d.warehouse_code;
  end if;

  if d.status = 'POSTED' then
    return;
  end if;

  if d.status <> 'APPROVED' then
    raise exception 'Document must be APPROVED to post. Current status=%', d.status;
  end if;

  doc_payload := d.payload;

  if doc_payload is null then
    raise exception 'Document payload is null';
  end if;

  -- Apply movements based on doc_type and payload.lines
  for line in select * from jsonb_array_elements(coalesce(doc_payload->'lines', '[]'::jsonb))
  loop
    sku_id := line->>'skuId';
    lot_id := coalesce(line->>'lotId', 'NOLOT');
    status := coalesce(line->>'status', 'AVAILABLE');
    to_status := line->>'toStatus';
    from_loc := line->>'fromLocationId';
    to_loc := line->>'toLocationId';
    qty := (line->>'qtyBase')::numeric;

    if sku_id is null or sku_id = '' then
      raise exception 'Invalid line: missing skuId';
    end if;
    if qty is null then
      raise exception 'Invalid line: missing qtyBase';
    end if;

    if d.doc_type = 'IN' then
      if to_loc is null or to_loc = '' then
        raise exception 'IN line missing toLocationId';
      end if;

      perform public.wms_upsert_balance(d.warehouse_code, to_loc, sku_id, lot_id, status, qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');

      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        to_loc, sku_id, lot_id, status, qty,
        jsonb_build_object('source', 'post', 'direction', 'IN')
      );

    elsif d.doc_type = 'OUT' then
      if from_loc is null or from_loc = '' then
        raise exception 'OUT line missing fromLocationId';
      end if;

      perform public.wms_upsert_balance(d.warehouse_code, from_loc, sku_id, lot_id, status, -qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');

      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        from_loc, sku_id, lot_id, status, -qty,
        jsonb_build_object('source', 'post', 'direction', 'OUT')
      );

    elsif d.doc_type = 'TRF' then
      if from_loc is null or from_loc = '' or to_loc is null or to_loc = '' then
        raise exception 'TRF line missing from/to location';
      end if;

      -- subtract
      perform public.wms_upsert_balance(d.warehouse_code, from_loc, sku_id, lot_id, status, -qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');
      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        from_loc, sku_id, lot_id, status, -qty,
        jsonb_build_object('source', 'post', 'direction', 'TRF_FROM', 'to', to_loc)
      );

      -- add
      perform public.wms_upsert_balance(d.warehouse_code, to_loc, sku_id, lot_id, status, qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');
      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        to_loc, sku_id, lot_id, status, qty,
        jsonb_build_object('source', 'post', 'direction', 'TRF_TO', 'from', from_loc)
      );

    elsif d.doc_type = 'ADJ' or d.doc_type = 'REV' then
      loc := coalesce(to_loc, from_loc);
      if loc is null or loc = '' then
        raise exception 'ADJ/REV line missing location (toLocationId or fromLocationId)';
      end if;

      perform public.wms_upsert_balance(d.warehouse_code, loc, sku_id, lot_id, status, qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');

      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        loc, sku_id, lot_id, status, qty,
        jsonb_build_object('source', 'post', 'direction', 'ADJ')
      );

    elsif d.doc_type = 'STATUS_MOVE' then
      if from_loc is null or from_loc = '' then
        raise exception 'STATUS_MOVE line missing fromLocationId';
      end if;
      if to_status is null or to_status = '' then
        raise exception 'STATUS_MOVE line missing toStatus';
      end if;

      -- subtract from current status
      perform public.wms_upsert_balance(d.warehouse_code, from_loc, sku_id, lot_id, status, -qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');
      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        from_loc, sku_id, lot_id, status, -qty,
        jsonb_build_object('source', 'post', 'direction', 'STATUS_FROM', 'toStatus', to_status)
      );

      -- add to to_status
      perform public.wms_upsert_balance(d.warehouse_code, from_loc, sku_id, lot_id, to_status, qty, now_iso, d.id, d.doc_no, d.doc_type, line->>'id');
      insert into public.wms_ledger(
        id, warehouse_code, ts_iso, doc_id, doc_no, doc_type, line_id,
        location_id, sku_id, lot_id, status, delta_base, payload
      ) values (
        gen_random_uuid()::text, d.warehouse_code, now_iso, d.id, d.doc_no, d.doc_type, line->>'id',
        from_loc, sku_id, lot_id, to_status, qty,
        jsonb_build_object('source', 'post', 'direction', 'STATUS_TO', 'fromStatus', status)
      );

    else
      raise exception 'Unsupported doc_type for posting: %', d.doc_type;
    end if;

  end loop;

  -- Update document as POSTED + payload mirror
  new_payload := doc_payload;
  new_payload := jsonb_set(new_payload, '{status}', to_jsonb('POSTED'::text), true);
  new_payload := jsonb_set(new_payload, '{updatedAtIso}', to_jsonb(now_iso), true);

  update public.wms_documents
  set status = 'POSTED',
      updated_at_iso = now_iso,
      payload = new_payload
  where id = d.id;

  insert into public.wms_audit_log(
    id, warehouse_code, ts_iso, actor, entity_type, entity_id, action, note, before, after
  ) values (
    gen_random_uuid()::text, d.warehouse_code, now_iso, auth.uid()::text,
    'DOC', d.id, 'POST_DOCUMENT', null, doc_payload, new_payload
  );

end;
$$;

-- Grant execute to authenticated users (function itself checks role + warehouse)
grant execute on function public.wms_post_document(text) to authenticated;
