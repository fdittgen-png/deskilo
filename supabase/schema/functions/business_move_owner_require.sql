-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_owner_require(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_main uuid := public.business_rest_main_room(array(
    select w.id from public.workspaces w
     where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id)));
begin
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = v_main and m.user_id = auth.uid()
                                                                        and m.is_owner and m.status = 'active') then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner decides where the business goes');
  end if;
  if coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'second_factor'), 'confirm with your second factor first');
  end if;
  return v_main;
end
$function$
