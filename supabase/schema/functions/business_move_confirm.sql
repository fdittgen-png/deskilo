-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_confirm(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_who uuid := auth.uid();
  v_code text := lower(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'));
  v_print text := public.business_move_print(v_code);
  v_line public.moved_people; v_rooms uuid[]; v_members uuid[]; v_here boolean; v_reason text;
  v_taken timestamptz; v_row public.moved_rows_waiting;
  -- the day as the business writes it
  c_day constant text := 'YYYY-MM-DD';
  v_zone text;
begin
  -- held until the end: of two who give the same code at once, the second one reads here what the first one did. The members come first,
  -- as for whoever takes the record another way and ends the code behind it.
  perform 1 from public.members m where m.id in (select p.member_id from public.moved_people p where p.code_print = v_print) order by m.id for update;
  perform 1 from public.moved_people p where p.code_print = v_print order by p.workspace_id for update;
  select p.* into v_line from public.moved_people p where p.code_print = v_print or p.void_print = v_print order by p.void_print nulls last, p.workspace_id limit 1;
  if v_line.move_id is null then
    if exists (select 1 from public.business_move_owner_codes c where c.code_print = v_print) then return public.business_move_confirm_let_in(v_print); end if;
    perform public.refuse('DKR28', jsonb_build_object('reason', 'unknown'), 'nobody waits here with this code');
  end if;
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = v_line.workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v_line.workspace_id));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests here: it has not started yet, or it moves on');
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = v_line.workspace_id;
  v_here := exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who);
  if v_line.void_print is not null then
    if v_here then perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already'); end if;
    if v_line.undone_at is not null then perform public.refuse('DKR35', jsonb_build_object('reason', 'ended'), 'the business ended this membership'); end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_line.voided_at at time zone v_zone, c_day)), 'somebody took this place already');
  end if;
  if v_line.confirmed_at is not null then
    if v_line.new_user_id = v_who then
      -- the owner came with the business, without a code: theirs is the proof now
      update public.moved_people set used_code = v_code where code_print = v_print and used_code is null;
      return public.business_move_confirmed(v_print);
    end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'used', 'day', to_char(v_line.confirmed_at at time zone v_zone, c_day)), 'this code was used already');
  end if;

  -- the member records of this person; one that was joined with another since is that other one
  with recursive found(id, joined_into, step) as (
    select m.id, m.joined_into, 0 from public.moved_people p join public.members m on m.id = p.member_id and m.workspace_id = p.workspace_id where p.code_print = v_print
    union all
    select m.id, m.joined_into, f.step + 1 from found f join public.members m on m.id = f.joined_into and m.workspace_id = any (v_rooms) where f.step < 20)
  select array_agg(distinct f.id) into v_members from found f where f.joined_into is null;
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  select coalesce(m.claimed_at, m.modified_datetime) into v_taken from public.members m
   where m.id = any (v_members) and m.user_id is not null and m.user_id <> v_who order by 1 limit 1;
  if found then
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_taken at time zone v_zone, c_day)), 'somebody took this place already');
  end if;
  -- the owner let this account in before: now it brings the code of the old server, and with it what is personal
  if v_here and not public.business_move_let_in(v_members, v_who) then perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already'); end if;

  perform public.business_move_keep_before(v_who, v_members);
  delete from public.managed_identities where member_id = any (v_members);
  -- before the member record, which ends every code that is not marked as used
  update public.moved_people set new_user_id = v_who, confirmed_at = now(), used_code = v_code where code_print = v_print;
  begin
    -- both rooms in one statement: after the first alone, the rule of the pair would make a second member in the other room
    update public.members set user_id = v_who, claimed_at = now(), managed_identity = '{}', managed_name = '', managed_access = '{}'
     where id = any (v_members) and user_id is null;
  exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'rules', 'rule', sqlstate), 'a rule of the business does not let this member in: ' || sqlerrm);
  end;
  for v_row in select w.* from public.moved_rows_waiting w
                where w.move_id = v_line.move_id and w.old_user_id = v_line.old_user_id and w.done_at is null order by w.id loop
    perform public.business_move_row_place(v_row, v_who);
  end loop;
  perform public.business_move_places_fill(v_line.move_id, v_line.old_user_id, v_who);
  return public.business_move_confirmed(v_print);
end
$function$
