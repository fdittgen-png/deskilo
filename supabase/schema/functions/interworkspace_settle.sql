-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_settle(p_id uuid, p_reason text DEFAULT NULL::text, p_detail jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_order public.interworkspace_orders;
  v_now record;
begin
  select * into v_order from public.interworkspace_orders o where o.id = p_id;
  select * into v_now from public.interworkspace_sync(v_order);
  update public.interworkspace_orders set sync_state = v_now.state,
    sync_reason = case when v_now.state = 'diverged' then coalesce(p_reason, v_now.reason) else '' end,
    sync_detail = case when v_now.state = 'diverged' and p_reason is not null then coalesce(p_detail, '{}') else '{}' end
   where id = p_id;
end;
$function$
