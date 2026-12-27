-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_asked(p_workspace_id uuid, p_change_id uuid, p_number integer, OUT me uuid, OUT found_order interworkspace_orders, OUT found_change interworkspace_changes)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_id uuid;
  v_own record;
begin
  perform public.interworkspace_writer(p_workspace_id);
  select o.id into v_id from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
   where c.id = p_change_id and p_workspace_id = case c.side when 'seller' then o.buyer_workspace_id else o.workspace_id end;
  if v_id is null then raise exception 'unknown change' using errcode = 'DKQ01'; end if;
  select * into v_own from public.interworkspace_own(p_workspace_id, v_id);
  me := v_own.me;
  found_order := v_own.found_order;
  select * into found_change from public.interworkspace_changes c where c.id = p_change_id for update;
  if found_change.number is distinct from p_number or found_change.state = 'superseded' then
    raise exception 'the change was replaced since it was read' using errcode = 'DKQ20', detail = 'stale';
  end if;
end;
$function$
