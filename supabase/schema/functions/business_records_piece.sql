-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_piece(p_rooms uuid[], p_rows integer, p_until timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c_shared constant text[] := array['interworkspace_orders', 'interworkspace_changes', 'interworkspace_deliveries', 'party_links', 'party_link_decisions',
                                    'billing_party_links', 'billing_party_link_decisions'];
  t record;
  v_holding text[] := '{}';
  v_plan jsonb := '[]';
  v_has boolean;
  v_gone bigint := 0;
  v_n bigint;
  v_on text[];
  v_do text;
  v_keys uuid[];
  v_trouble text;
begin
  perform set_config('lock_timeout', '2s', true);
  perform set_config('deskilo.rest_lets', array_to_string(p_rooms, ','), true);
  for t in select o.table_name, o.condition from public.business_records_order() o order by o.place loop
    execute format('select exists (select 1 from public.%I where %s)', t.table_name, t.condition) into v_has using p_rooms;
    if v_has then
      v_holding := v_holding || t.table_name;
      v_plan := v_plan || jsonb_build_object('t', t.table_name, 'c', t.condition);
    end if;
  end loop;
  for t in select e ->> 't' as table_name, e ->> 'c' as condition from jsonb_array_elements(v_plan) with ordinality x(e, n) order by x.n loop
    loop
      exit when v_gone >= p_rows or clock_timestamp() > p_until;
      begin
        v_on := public.business_records_triggers_off(t.table_name, v_holding || c_shared);
        -- the secrets of links have a name of chance: they go with the row that names them
        for v_do in select a.attname from pg_catalog.pg_attribute a where a.attrelid = format('public.%I', t.table_name)::regclass
                                                                     and a.attname like '%secret\_id' and a.atttypid = 'uuid'::regtype and not a.attisdropped loop
          execute format('select array_agg(%I) from public.%I where %s', v_do, t.table_name, t.condition) into v_keys using p_rooms;
          delete from vault.secrets s where s.id = any (v_keys);
        end loop;
        execute format('delete from public.%1$I where ctid = any (array(select ctid from public.%1$I where %2$s limit $2))', t.table_name, t.condition)
          using p_rooms, least(p_rows - v_gone, 2000);
        get diagnostics v_n = row_count;
        set constraints all immediate;
        foreach v_do in array v_on loop execute v_do; end loop;
        v_gone := v_gone + v_n;
      exception
        when foreign_key_violation or restrict_violation or not_null_violation or lock_not_available or deadlock_detected then
          -- a later call finds its children gone, or its writers through
          v_trouble := coalesce(v_trouble, 'wait: ' || t.table_name);
          exit;
        when others then
          -- only the code: the words of an error can hold what stood in a record. The other tables go on
          v_trouble := case when v_trouble like 'error: %' then v_trouble else 'error: ' || t.table_name || ' ' || sqlstate end;
          exit;
      end;
      exit when v_n = 0;
    end loop;
  end loop;
  select exists (select 1 from jsonb_array_elements(v_plan) e
                  where public.business_records_hold(e ->> 't', e ->> 'c', p_rooms)) into v_has;
  return jsonb_build_object('gone', v_gone, 'left', v_has, 'trouble', v_trouble);
end
$function$
