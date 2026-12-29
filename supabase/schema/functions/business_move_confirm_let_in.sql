-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_confirm_let_in(p_print text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_who uuid := auth.uid();
  v public.business_move_owner_codes; v_members uuid[]; v_rooms uuid[]; v_reason text; v_zone text;
  -- the day as the business writes it
  c_day constant text := 'YYYY-MM-DD';
begin
  select c.* into v from public.business_move_owner_codes c where c.code_print = p_print;
  v_members := public.business_move_records(v.member_id);
  -- the members first, as for whoever takes the record another way and ends the code behind it
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  select c.* into v from public.business_move_owner_codes c where c.code_print = p_print for update;
  select w.timezone into v_zone from public.workspaces w where w.id = v.workspace_id;
  v_rooms := array(select w.id from public.workspaces w where w.id = v.workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v.workspace_id));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests here');
  end if;
  if v.ended_how = 'undone' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'ended'), 'the business ended this membership');
  elsif v.ended_how = 'replaced' then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'replaced'), 'the owner made a newer code');
  elsif v.ended_how = 'taken' then
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v.ended_at at time zone v_zone, c_day)), 'somebody took this place already');
  elsif v.used_at is not null then
    if v.used_by = v_who and exists (select 1 from public.members m where m.id = any (v_members) and m.user_id = v_who) then return public.business_move_came(v_members); end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'used', 'day', to_char(v.used_at at time zone v_zone, c_day)), 'this code was used already');
  elsif v.good_until <= now() then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'expired', 'day', to_char(v.good_until at time zone v_zone, c_day)), 'this code was good for seven days');
  end if;
  if exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who) then
    perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already');
  end if;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  perform public.business_move_keep_before(v_who, v_members);
  delete from public.managed_identities where member_id = any (v_members);
  -- before the member record, which else ends the codes of the old server
  update public.business_move_owner_codes set used_at = now(), used_by = v_who where id = v.id;
  begin
    update public.members set user_id = v_who, claimed_at = now(), managed_identity = '{}', managed_name = '', managed_access = '{}'
     where id = any (v_members) and user_id is null;
  exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'rules', 'rule', sqlstate), 'a rule of the business does not let this member in: ' || sqlerrm);
  end;
  return public.business_move_came(v_members);
end
$function$
