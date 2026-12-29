-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_undo_v1(p_workspace_id uuid, p_member_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[] := public.business_move_owner_step(p_workspace_id);
  v_reason text := btrim(coalesce(p_reason, ''));
  v_members uuid[] := '{}'; v_others uuid[]; v_all uuid[]; v_who uuid; v_came timestamptz; v_line record; v_kept jsonb;
begin
  if char_length(v_reason) not between 3 and 500 then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'reason_missing'), 'say in a few words why this membership ends');
  end if;
  if exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = any (v_rooms)) then
    v_members := public.business_move_records(p_member_id);
  end if;
  -- the records of the person, and what else the account has in the two rooms
  perform 1 from public.members m
   where m.id = any (v_members) or m.workspace_id = any (v_rooms) and m.user_id in (select b.user_id from public.business_move_before b where b.member_id = any (v_members))
   order by m.id for update;
  if exists (select 1 from public.members m where m.id = any (v_members) and (m.user_id = auth.uid() or m.is_owner)) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'self'), 'the membership of an owner is not ended here');
  end if;
  select b.user_id, b.came_at into v_who, v_came
    from public.business_move_before b join public.members m on m.id = b.member_id and m.user_id = b.user_id where b.member_id = any (v_members) order by b.came_at desc limit 1;
  if v_who is null then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'not_here'), 'nobody came for this record with a code in the last thirty days');
  end if;
  if v_came <= now() - make_interval(days => 30) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'too_late'), 'that is possible for thirty days');
  end if;
  -- What this coming brought besides: the rule of the pair (members_mirror_to_twin) writes a membership in the other room when a record
  -- in one room changes. It is told by its day, not by the account: one the account had before it came is not touched. Asked after the
  -- rows above are held, so that one written meanwhile is found.
  select coalesce(array_agg(x.id), '{}') into v_others
    from (select m.id from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who and m.id <> all (v_members) and not m.is_owner
             and greatest(m.claimed_at, m.created_datetime) >= v_came order by m.id for update) x;
  v_all := v_members || v_others;
  -- they end the same way, each as a record of its own in the directory; nothing was known of them before
  with persons as (
    insert into public.directory_people (id) select gen_random_uuid() from unnest(v_others) returning id),
  numbered as (select p.id, row_number() over () as n from persons p)
  insert into public.business_move_before (member_id, workspace_id, user_id, came_at, member)
  select m.id, m.workspace_id, v_who, v_came, jsonb_build_object('managed_identity', '{}'::jsonb, 'managed_name', '', 'managed_access', '{}'::jsonb, 'person_id', n.id,
                                                                 'exits', m.created_datetime >= v_came)
    from unnest(v_others) with ordinality o(id, n) join numbered n on n.n = o.n join public.members m on m.id = o.id
  on conflict (member_id) do update set user_id = excluded.user_id, came_at = excluded.came_at, member = excluded.member, identity = null, profile = '{}';

  for v_line in select distinct l.move_id, l.old_user_id from public.business_move_lines(v_members) l where l.new_user_id = v_who loop
    perform public.business_move_personal_back(v_line.move_id, v_line.old_user_id, v_who);
  end loop;
  -- every code of the record ends for good: the codes of the old server, used or not, and those of the owner
  update public.moved_people p set void_print = coalesce(p.code_print, p.void_print), voided_at = case when coalesce(p.code_print, p.void_print) is not null then now() end,
                                   code_print = null, used_code = null, new_user_id = null, confirmed_at = null, undone_at = now()
    from public.business_move_lines(v_members) l
   where (p.move_id, p.workspace_id, p.old_user_id) = (l.move_id, l.workspace_id, l.old_user_id) and (l.new_user_id is null or l.new_user_id = v_who);
  update public.business_move_owner_codes set ended_at = now(), ended_how = 'undone' where member_id = any (v_members) and ended_at is null;

  -- of the profile only what still has the value that was filled in
  select jsonb_object_agg(f.key, f.value -> 0) into v_kept
    from public.business_move_before b join public.profiles p on p.id = b.user_id cross join lateral jsonb_each(b.profile) f
   where b.member_id = any (v_members) and b.user_id = v_who and to_jsonb(p) -> f.key = f.value -> 1;
  update public.profiles p set (display_name, courtesy, first_name, last_name, company, street, postal_code, city, address, country_code, subdivision) =
    (select r.display_name, r.courtesy, r.first_name, r.last_name, r.company, r.street, r.postal_code, r.city, r.address, r.country_code, r.subdivision
       from jsonb_populate_record(p, v_kept) r)
   where p.id = v_who and v_kept is not null;

  perform public.business_move_setup_end(v_rooms, v_all, v_who);
  insert into public.business_move_undone (workspace_id, member_id, user_id, ended_by, reason)
  select m.workspace_id, m.id, v_who, auth.uid(), v_reason from public.members m join public.workspaces w on w.id = m.workspace_id
   where m.id = any (v_members) and m.user_id = v_who order by (w.environment = 'prod') desc, m.id limit 1;
  update public.directory_people d set merged_into = null
    from public.business_move_before b join public.members m on m.id = b.member_id
   where b.member_id = any (v_members) and d.id::text = b.member ->> 'person_id' and d.merged_into = m.person_id;
  update public.members m set user_id = null, claimed_at = null, managed_identity = b.member -> 'managed_identity', managed_name = b.member ->> 'managed_name',
                              managed_access = b.member -> 'managed_access', person_id = (b.member ->> 'person_id')::uuid,
                              -- a membership that did not exist before ends; what was done with it stays
                              status = case when (b.member ->> 'exits')::boolean then 'exited' else m.status end
    from public.business_move_before b where b.member_id = m.id and m.id = any (v_all) and m.user_id = v_who;
  insert into public.managed_identities (member_id, workspace_id, company_id, identity)
  select b.member_id, b.workspace_id, b.workspace_id, b.identity from public.business_move_before b where b.member_id = any (v_members) and b.identity is not null
  on conflict (member_id) do nothing;
  delete from public.business_move_before where member_id = any (v_all);
  return jsonb_build_object('ended', true);
end
$function$
