-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_open(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k text;
  r record;
  v_main uuid;
  v_opening uuid;
  v_diff numeric;
begin
  foreach k in array array['supplier', 'customer', 'loss', 'opening'] loop
    insert into public.stock_locations (workspace_id, kind, code, name)
    values (p_workspace_id, k, upper(k), '')
    on conflict do nothing;
  end loop;
  if public.stock_place(p_workspace_id, 'warehouse') is null then
    insert into public.stock_locations (workspace_id, kind, code)
    values (p_workspace_id, 'warehouse', 'MAIN')
    on conflict do nothing;
  end if;
  perform public.stock_transit_place(p_workspace_id);
  -- a later activation resumes the ledger as it is: nothing is reconciled
  -- from the rounded counter
  if public.stock_initialized(p_workspace_id) then return; end if;
  v_main := public.stock_place(p_workspace_id, 'warehouse');
  v_opening := public.stock_place(p_workspace_id, 'opening');
  for r in
    select s.id, s.inventory_unit, coalesce(s.stock, 0) as counted
      from public.services s
     where s.workspace_id = p_workspace_id and (s.stockable or s.stock is not null)
  loop
    update public.services set stockable = true where id = r.id and not stockable;
    if r.counted > 0 then
      perform public.stock_apply_lines(p_workspace_id, null, gen_random_uuid(), jsonb_build_array(jsonb_build_object(
          'item_id', r.id, 'from', v_opening, 'to', v_main, 'quantity', r.counted::text)), 'opening', public.business_now(p_workspace_id), '{}'::jsonb, 'open');
    end if;
  end loop;
  update public.workspaces set stock_initialized_at = public.business_now(p_workspace_id) where id = p_workspace_id;
end;
$function$
