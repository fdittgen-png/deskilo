-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a key added to each person found; an app of the last release reads only the id and the name)
--
-- #5223 -- people to invite who bear the same name are told apart. Each person was already found once (by their
-- account, never by name), yet two namesakes read as the same row. Each now carries `spaces`: the names of the
-- businesses the caller shares with them, at most three, sorted -- what the caller already sees in those businesses,
-- never another business of theirs, their address or anything else.

-- restates 1134
create or replace function public.me_meeting_invitable_v1(p_query text default '')
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'spaces', x.spaces)
                                    order by x.name, x.id) from (
    select b.user_id as id, public.me_meeting_name(b.user_id) as name,
           (array_agg(distinct w.name order by w.name))[1:3] as spaces
      from public.members a
      join public.members b on b.workspace_id = a.workspace_id
      join public.workspaces w on w.id = a.workspace_id
     where a.user_id = v_me and a.status in ('active', 'paused') and not a.is_kiosk
       and b.status in ('active', 'paused') and not b.is_kiosk
       and b.user_id is not null and b.user_id <> v_me
       and public.me_meeting_may_invite(v_me, b.user_id)
       and public.me_meeting_name(b.user_id) ilike '%' || coalesce(btrim(p_query), '') || '%'
     group by b.user_id
     order by 2, 1
     limit 50) x), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.me_meeting_invitable_v1(text) from public, anon;
grant execute on function public.me_meeting_invitable_v1(text) to authenticated;

select public.set_deskilo_schema_version(1196);
