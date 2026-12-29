-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_keep_before(p_who uuid, p_members uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old jsonb := (select to_jsonb(p) from public.profiles p where p.id = p_who);
begin
  insert into public.business_move_before (member_id, workspace_id, user_id, member, identity)
  select m.id, m.workspace_id, p_who,
         jsonb_build_object('managed_identity', m.managed_identity, 'managed_name', m.managed_name, 'managed_access', m.managed_access, 'person_id', m.person_id), mi.identity
    from public.members m left join public.managed_identities mi on mi.member_id = m.id where m.id = any (p_members) and m.user_id is null
  on conflict (member_id) do update set user_id = excluded.user_id, came_at = now(), member = excluded.member, identity = excluded.identity, profile = '{}';
  perform public.business_move_profile_fill(p_who, p_members);
  -- in one line of the person, or the undo would find the fields twice
  update public.business_move_before b set profile = coalesce(
    (select jsonb_object_agg(f, jsonb_build_array(v_old -> f, to_jsonb(p) -> f))
       from public.profiles p, unnest(array['display_name', 'courtesy', 'first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'address', 'country_code', 'subdivision']) f
      where p.id = p_who and v_old -> f is distinct from to_jsonb(p) -> f), '{}')
   where b.user_id = p_who and b.member_id = (select min(m::text)::uuid from unnest(p_members) m) and b.came_at = now();
end
$function$
