-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_plan_save_v1(p_workspace_id uuid, p_request_id uuid, p_plan_id uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_cycle_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_kind text;
  v_locs uuid[] := array[]::uuid[];
  v_items uuid[] := array[]::uuid[];
  v_due date;
  v_interval integer;
  v_value bigint;
  v_x text;
  v_active boolean;
  v_row public.stock_count_plans;
begin
  if p_request_id is null or p_plan_id is null or coalesce(jsonb_typeof(p_body), '') <> 'object' then
    raise exception 'a plan has a request id, its own id and a body' using errcode = 'DKG07';
  end if;
  v_digest := md5(jsonb_build_array(p_plan_id, p_body)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_count_plan', v_digest);
  if v_done is not null then return v_done; end if;
  v_kind := p_body ->> 'scope_kind';
  if v_kind is null or v_kind not in ('places', 'items', 'high_value')
     or char_length(coalesce(trim(p_body ->> 'name'), '')) not between 1 and 80
     or coalesce(p_body ->> 'next_due_on', '') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    raise exception 'a plan has a name, a scope (places, items or high value) and a due day' using errcode = 'DKG07';
  end if;
  v_due := (p_body ->> 'next_due_on')::date;
  v_interval := nullif(p_body ->> 'interval_days', '')::integer;
  if v_interval is not null and v_interval not between 1 and 366 then
    raise exception 'a plan repeats every 1 to 366 days, or once' using errcode = 'DKG07';
  end if;
  v_value := nullif(p_body ->> 'high_value_minor', '')::bigint;
  if v_value is not null and v_value < 1 then raise exception 'a threshold is at least 1' using errcode = 'DKG07'; end if;
  v_active := coalesce((p_body ->> 'active')::boolean, true);
  for v_x in select jsonb_array_elements_text(coalesce(p_body -> 'location_ids', '[]'::jsonb)) loop
    v_locs := v_locs || v_x::uuid;
  end loop;
  for v_x in select jsonb_array_elements_text(coalesce(p_body -> 'item_ids', '[]'::jsonb)) loop
    v_items := v_items || v_x::uuid;
  end loop;
  if (v_kind = 'places' and cardinality(v_locs) = 0) or (v_kind = 'items' and cardinality(v_items) = 0)
     or cardinality(v_locs) > 200 or cardinality(v_items) > 200 then
    raise exception 'the scope names what to count (at most 200)' using errcode = 'DKG07';
  end if;
  if exists (select 1 from unnest(v_locs) l where not exists (select 1 from public.stock_locations x
                where x.id = l and x.workspace_id = p_workspace_id))
     or exists (select 1 from unnest(v_items) i where not exists (select 1 from public.services x
                where x.id = i and x.workspace_id = p_workspace_id and x.stockable)) then
    raise exception 'the scope names a place or an item of another business or none' using errcode = 'DKG04';
  end if;
  if exists (select 1 from unnest(v_items) i (id) where public.item_is_composed(i.id)) then
    perform public.stock_config_refuse('item_id', 'composition_not_stocked');
  end if;
  insert into public.stock_count_plans (id, workspace_id, name, scope_kind, location_ids, item_ids, high_value_minor, interval_days, next_due_on, active)
  values (p_plan_id, p_workspace_id, trim(p_body ->> 'name'), v_kind, v_locs, v_items, v_value, v_interval, v_due, v_active)
  on conflict (id) do update
    set name = excluded.name, scope_kind = excluded.scope_kind, location_ids = excluded.location_ids, item_ids = excluded.item_ids,
        high_value_minor = excluded.high_value_minor, interval_days = excluded.interval_days, next_due_on = excluded.next_due_on,
        active = excluded.active
    where public.stock_count_plans.workspace_id = p_workspace_id
  returning * into v_row;
  if v_row.id is null then raise exception 'not a plan of this business' using errcode = 'DKG04'; end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count_plan', v_digest,
    jsonb_build_object('plan_id', v_row.id, 'next_due_on', v_row.next_due_on, 'active', v_row.active));
end;
$function$
