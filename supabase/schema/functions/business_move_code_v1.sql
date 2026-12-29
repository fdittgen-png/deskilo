-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_code_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[] := array(select w.id from public.workspaces w
                           where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  v_code text;
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited') then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  -- in one of the two rooms is enough: the live one pauses whoever may only use the test room
  if not exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = auth.uid() and m.status in ('active', 'pending')) then
    perform public.refuse('DKR34', jsonb_build_object('reason', 'paused'), 'a paused member gets no code: the owner of the business helps');
  end if;
  select c.code into v_code
    from public.business_departures d join public.business_move_codes c on c.departure_id = d.id and c.user_id = auth.uid()
   where d.business_id = any (v_rooms) and d.released_at is not null and d.ended_at is null and public.business_moved_away(p_workspace_id);
  if v_code is null then
    perform public.refuse('DKR33', jsonb_build_object('reason', 'no_code'), 'there is no code: the business has not moved, or it moved without one for you');
  end if;
  return jsonb_build_object('code', v_code);
end
$function$
