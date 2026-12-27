-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_order_ship_dates_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_header_date date, p_lines jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_from date;
  v_known text[];
  v_bad text[] := '{}';
  v_seen text[] := '{}';
  v_sent jsonb := coalesce(nullif(p_lines, 'null'::jsonb), '[]'::jsonb);
  v_line jsonb;
  v_idx bigint;
  v_day date;
  v_stray boolean;
begin
  perform public.customer_order_actor(p_workspace_id);
  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status = 'cancelled' then
    raise exception 'a cancelled order ships nothing' using errcode = 'DKQ03';
  end if;
  if v_o.ship_dates_version is distinct from p_expected_version then
    raise exception 'the ship days changed since they were read' using errcode = 'DKQ02';
  end if;
  if jsonb_typeof(v_sent) <> 'array' then
    raise exception 'the lines are a list' using errcode = 'DKQ06', detail = 'lines';
  end if;
  -- the order's date is the latest revision's; the lines a day may name are the draft's and those of the revision in
  -- force
  select r.ordered_on into v_from from public.customer_order_revisions r
   where r.order_id = v_o.id order by r.revision desc limit 1;
  v_known := array(select distinct e ->> 'line_id' from public.customer_order_revisions r
                     cross join lateral jsonb_array_elements(r.lines) e
                    where r.order_id = v_o.id and (r.status = 'draft' or r.superseded_at is null)
                      and jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null);
  if p_header_date < v_from then
    v_bad := v_bad || 'ship_confirmed_on'::text;
  end if;
  for v_line, v_idx in select e, i from jsonb_array_elements(v_sent) with ordinality t(e, i) loop
    -- a line of the order, named once (worked out before the IF: a CASE inside its condition does not parse)
    v_stray := jsonb_typeof(v_line) is distinct from 'object'
               or not coalesce((v_line ->> 'line_id') = any (v_known), false)
               or coalesce((v_line ->> 'line_id') = any (v_seen), false);
    if v_stray then
      v_bad := v_bad || ('line_' || v_idx || '_line_id');
      continue;
    end if;
    v_seen := v_seen || (v_line ->> 'line_id');
    v_day := public.document_day(v_line ->> 'date');
    if (coalesce(v_line -> 'date', 'null'::jsonb) <> 'null'::jsonb and v_day is null) or v_day < v_from then
      v_bad := v_bad || ('line_' || v_idx || '_ship_confirmed_on');
    end if;
  end loop;
  if cardinality(v_bad) > 0 then
    raise exception 'a ship day is refused' using errcode = 'DKQ06', detail = array_to_string(v_bad, ',');
  end if;
  if p_header_date is not null then
    -- the order's day: every line of the order takes it, whatever was sent for the lines
    insert into public.customer_order_ship_dates (workspace_id, order_id, line_id, ship_confirmed_on)
    select p_workspace_id, v_o.id, k, p_header_date from unnest(array[''] || v_known) k
    on conflict (order_id, line_id) do update set ship_confirmed_on = excluded.ship_confirmed_on;
  else
    -- no day for the order: its lines keep theirs, and those sent are set or cleared
    delete from public.customer_order_ship_dates s where s.order_id = v_o.id and s.line_id = '';
    delete from public.customer_order_ship_dates s
     where s.order_id = v_o.id
       and s.line_id in (select e ->> 'line_id' from jsonb_array_elements(v_sent) e
                          where coalesce(e -> 'date', 'null'::jsonb) = 'null'::jsonb);
    insert into public.customer_order_ship_dates (workspace_id, order_id, line_id, ship_confirmed_on)
    select p_workspace_id, v_o.id, e ->> 'line_id', public.document_day(e ->> 'date')
      from jsonb_array_elements(v_sent) e
     where public.document_day(e ->> 'date') is not null
    on conflict (order_id, line_id) do update set ship_confirmed_on = excluded.ship_confirmed_on;
  end if;
  update public.customer_orders set ship_dates_version = ship_dates_version + 1
   where id = v_o.id returning * into v_o;
  perform public.interworkspace_tell_source(p_workspace_id, 'order', v_o.id);
  return jsonb_build_object('order_id', v_o.id, 'ship_dates_version', v_o.ship_dates_version,
                            'ship_confirmed_on', p_header_date);
end
$function$
