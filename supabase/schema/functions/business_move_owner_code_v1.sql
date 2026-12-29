-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_owner_code_v1(p_workspace_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[] := public.business_move_owner_step(p_workspace_id);
  v_members uuid[];
  v_code text := encode(extensions.gen_random_bytes(16), 'hex');
  v_until timestamptz := now() + make_interval(days => 7);
  v_room uuid;
begin
  select m.workspace_id into v_room from public.members m where m.id = p_member_id and m.workspace_id = any (v_rooms);
  if found then v_members := public.business_move_records(p_member_id); end if;
  if coalesce(cardinality(v_members), 0) = 0 then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'unknown'), 'this person did not come with the business');
  end if;
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  if exists (select 1 from public.members m where m.id = any (v_members) and m.user_id is not null) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'taken'), 'somebody holds this member record');
  end if;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  update public.business_move_owner_codes set ended_at = now(), ended_how = 'replaced' where member_id = any (v_members) and used_at is null and ended_at is null;
  insert into public.business_move_owner_codes (workspace_id, member_id, code_print, good_until) values (v_room, p_member_id, public.business_move_print(v_code), v_until);
  return jsonb_build_object('code', v_code, 'good_until', v_until);
end
$function$
