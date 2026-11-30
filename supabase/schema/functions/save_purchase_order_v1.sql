-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_purchase_order_v1(p_workspace_id uuid, p_request_id uuid, p_expected_revision integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_order public.purchase_orders;
  v_id uuid := nullif(p_payload ->> 'order_id', '')::uuid;
  v_supplier uuid := nullif(p_payload ->> 'supplier_id', '')::uuid;
  v_currency text;
  v_tz text;
  v_year int;
  v_number int;
  v_email text := btrim(coalesce(p_payload ->> 'recipient_email', ''));
  e jsonb;
  n int := 0;
  v_item uuid;
  v_desc text;
  v_qty numeric;
  v_price bigint;
  v_rate numeric;
  v_rate_id uuid;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'an order and a request id are required' using errcode = '22023';
  end if;
  v_digest := md5(p_payload::text || coalesce(p_expected_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_save', v_digest);
  if v_done is not null then return v_done; end if;

  if v_supplier is null or not exists (
       select 1 from public.suppliers s
        where s.id = v_supplier and s.workspace_id = p_workspace_id and s.status = 'active') then
    raise exception 'an order goes to an active supplier of the space' using errcode = '22023';
  end if;
  select upper(w.currency_code), coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  v_currency := upper(coalesce(nullif(btrim(p_payload ->> 'currency'), ''), v_currency));
  if v_currency !~ '^[A-Z]{3}$' then
    raise exception 'unknown currency' using errcode = '22023';
  end if;
  if v_email <> '' and (v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$' or v_email ~ '[\r\n]') then
    raise exception 'the address the order is e-mailed to is not an e-mail address' using errcode = '22023';
  end if;
  if coalesce(jsonb_typeof(p_payload -> 'lines'), '') <> 'array'
     or jsonb_array_length(p_payload -> 'lines') not between 1 and 200 then
    raise exception 'an order has between 1 and 200 lines' using errcode = '22023';
  end if;

  if v_id is null then
    if coalesce(p_expected_revision, 0) <> 0 then
      raise exception 'a new order has no revision yet' using errcode = '40001';
    end if;
    v_year := extract(year from (now() at time zone v_tz))::int;
    insert into public.purchase_order_counters (workspace_id, year, last_number)
    values (p_workspace_id, v_year, 1)
    on conflict (workspace_id, year) do update
      set last_number = public.purchase_order_counters.last_number + 1
    returning last_number into v_number;
    insert into public.purchase_orders
      (workspace_id, year, number, supplier_id, currency, expected_on, note, recipient_email,
       created_by_member_id)
    values (p_workspace_id, v_year, v_number, v_supplier, v_currency,
            nullif(p_payload ->> 'expected_on', '')::date,
            left(coalesce(p_payload ->> 'note', ''), 1000), v_email, v_me)
    returning * into v_order;
  else
    select * into v_order from public.purchase_orders
     where id = v_id and workspace_id = p_workspace_id for update;
    if v_order.id is null then raise exception 'unknown purchase order' using errcode = '22023'; end if;
    if v_order.state <> 'draft' then
      raise exception 'only a draft purchase order is edited' using errcode = '22023';
    end if;
    if v_order.revision <> coalesce(p_expected_revision, -1) then
      raise exception 'stale revision' using errcode = '40001';
    end if;
    perform public.purchase_order_no_send_in_flight(v_order.id);
    update public.purchase_orders set
        revision = revision + 1, supplier_id = v_supplier, currency = v_currency,
        expected_on = nullif(p_payload ->> 'expected_on', '')::date,
        note = left(coalesce(p_payload ->> 'note', ''), 1000), recipient_email = v_email
      where id = v_order.id
      returning * into v_order;
    delete from public.purchase_order_lines where order_id = v_order.id;
  end if;

  for e in select value from jsonb_array_elements(p_payload -> 'lines') loop
    n := n + 1;
    v_item := nullif(e ->> 'service_id', '')::uuid;
    if v_item is not null and not exists (
         select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
      raise exception 'unknown item' using errcode = '22023';
    end if;
    v_desc := btrim(coalesce(e ->> 'description', ''));
    if v_desc = '' and v_item is not null then
      select s.name into v_desc from public.services s where s.id = v_item;
    end if;
    if v_desc = '' then
      raise exception 'a line names an item or describes what is ordered' using errcode = '22023';
    end if;
    v_qty := nullif(e ->> 'quantity', '')::numeric;
    if v_qty is null or v_qty <= 0 then
      raise exception 'a line is ordered in a quantity above zero' using errcode = '22023';
    end if;
    v_price := nullif(e ->> 'unit_price_cents', '')::bigint;
    if v_price is null or v_price < 0 then
      raise exception 'a line has a unit price' using errcode = '22023';
    end if;
    v_rate := nullif(e ->> 'vat_rate_percent', '')::numeric;
    v_rate_id := nullif(e ->> 'vat_rate_id', '')::uuid;
    if v_rate_id is not null then
      select r.percent into v_rate from public.vat_rates r
       where r.id = v_rate_id and r.workspace_id = p_workspace_id and r.active;
      if not found then
        perform public.stock_config_refuse(format('lines[%s].vat_rate_id', n - 1), 'vat_rate_unknown');
      end if;
    end if;
    if not public.unit_is_pickable(p_workspace_id, e ->> 'unit', v_item) then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unknown');
    end if;
    if not public.unit_is_convertible(p_workspace_id, v_item, e ->> 'unit') then
      perform public.stock_config_refuse(format('lines[%s].unit', n - 1), 'unit_unmapped');
    end if;
    if not public.vat_percent_is_known(p_workspace_id, v_rate) then
      perform public.stock_config_refuse(format('lines[%s].vat_rate_percent', n - 1), 'vat_rate_unknown');
    end if;
    insert into public.purchase_order_lines
      (workspace_id, order_id, line_no, service_id, description, quantity, unit,
       unit_price_cents, vat_rate_percent, vat_rate_id)
    values (p_workspace_id, v_order.id, n, v_item, left(v_desc, 500), v_qty,
            left(btrim(coalesce(e ->> 'unit', '')), 20), v_price, v_rate, v_rate_id);
  end loop;

  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_save', v_digest,
                                     public.purchase_order_json(v_order.id));
end;
$function$
