-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_reason_save_v1(p_workspace_id uuid, p_code text, p_name text, p_processes text[], p_sort_order integer, p_archived boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.counter_cash_reasons;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
  v_code text;
  v_base text;
  v_n integer := 1;
begin
  perform public.command_actor(p_workspace_id, 'configureTill', 'counterCashReasons',
    'only who configures the tills sets the cash reasons', 'cash reasons are off in this business');
  if p_processes is null or cardinality(p_processes) = 0
     or not (p_processes <@ array['paid_in', 'paid_out', 'count_difference', 'price_override', 'stock_count_difference']) then
    perform public.refuse('DKL13', '{"reason": "reason_process"}'::jsonb, 'a reason serves at least one process');
  end if;
  if p_code is null then
    if v_name is null or char_length(v_name) > 60 then
      perform public.refuse('DKL13', '{"reason": "reason_name"}'::jsonb, 'a reason of the business has a name');
    end if;
    v_base := left(coalesce(nullif(btrim(regexp_replace(lower(v_name), '[^a-z0-9]+', '_', 'g'), '_'), ''), 'reason'), 36);
    v_code := v_base;
    while exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and r.code = v_code) loop
      v_n := v_n + 1;
      v_code := v_base || '_' || v_n;
    end loop;
    insert into public.counter_cash_reasons (workspace_id, code, builtin, name, processes, sort_order, archived)
    values (p_workspace_id, v_code, false, v_name, p_processes, coalesce(p_sort_order, 100), coalesce(p_archived, false))
    returning * into v_row;
  else
    select * into v_row from public.counter_cash_reasons
     where workspace_id = p_workspace_id and code = p_code for update;
    if v_row.id is null then
      perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'no such reason in this business');
    end if;
    -- a name kept whole from the old setting (up to 200 characters) stays as it is; a name typed now has up to 60
    if not v_row.builtin and (v_name is null or (char_length(v_name) > 60 and v_name is distinct from v_row.name)) then
      perform public.refuse('DKL13', '{"reason": "reason_name"}'::jsonb, 'a reason of the business has a name');
    end if;
    update public.counter_cash_reasons
       set name = case when builtin then null else v_name end,
           processes = (select array_agg(distinct p order by p) from unnest(p_processes) p),
           sort_order = coalesce(p_sort_order, sort_order),
           archived = coalesce(p_archived, archived)
     where id = v_row.id
     returning * into v_row;
  end if;
  return jsonb_build_object('code', v_row.code, 'builtin', v_row.builtin, 'name', v_row.name,
                            'processes', to_jsonb(v_row.processes), 'archived', v_row.archived, 'sort_order', v_row.sort_order);
end;
$function$
