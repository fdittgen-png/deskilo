-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_owner_step(p_workspace_id uuid)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_main uuid; v_rooms uuid[]; v_reason text;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'sign in first'); end if;
  -- an assistant acts for the owner and is not the owner
  if public.mcp_is_delegated() then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner lets people in and ends a membership');
  end if;
  v_main := public.business_move_owner_require(p_workspace_id);
  v_rooms := array(select w.id from public.workspaces w where w.id = v_main or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v_main));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests');
  end if;
  return v_rooms;
end
$function$
