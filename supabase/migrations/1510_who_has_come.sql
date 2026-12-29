-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; an app of the last release does not ask for the list)
--
-- After a move the owner of the business sees on the new server who has come, who has not, and who took their member record without the
-- code of the old server. The answer names people and days, and never a code nor what a code is compared with.

create function public.business_move_people_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_main uuid;
  v_rooms uuid[];
begin
  -- an assistant acts for the owner and is not the owner
  if public.mcp_is_delegated() then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner reads who has come');
  end if;
  v_main := public.business_move_owner_require(p_workspace_id);
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = v_main or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v_main));
  if not exists (select 1 from public.business_moves b where b.workspace_id = any (v_rooms)) then
    return '{"arrived": false, "people": []}';
  end if;
  return (
    -- the records the old sign-ins had; one that was joined with another since is that other one
    with recursive led(move_id, old_user_id, id, joined_into, step) as (
      select p.move_id, p.old_user_id, m.id, m.joined_into, 0
        from public.moved_people p join public.members m on m.id = p.member_id and m.workspace_id = p.workspace_id
       where p.workspace_id = any (v_rooms)
      union all
      select l.move_id, l.old_user_id, m.id, m.joined_into, l.step + 1
        from led l join public.members m on m.id = l.joined_into and m.workspace_id = any (v_rooms) where l.step < 20),
    records as (
      select distinct l.move_id, l.old_user_id, m.id, m.workspace_id, m.user_id, m.status, m.managed_name, m.claimed_at
        from led l join public.members m on m.id = l.id where l.joined_into is null and m.status <> 'exited'),
    -- whoever is in both rooms is one person: the record of the main room stands for them
    people as (
      select distinct on (r.id) r.* from records r
       where r.workspace_id = v_main
          or not exists (select 1 from records o where o.workspace_id = v_main and o.move_id = r.move_id and o.old_user_id = r.old_user_id)
       order by r.id),
    told as (
      select r.id, r.status, r.user_id, r.claimed_at,
             coalesce(nullif(public.account_display_name(r.user_id), ''), nullif(r.managed_name, ''),
                      (select nullif(btrim(concat_ws(' ', i.identity ->> 'first_name', i.identity ->> 'last_name')), '')
                         from public.managed_identities i where i.member_id = r.id), '') as name,
             c.came_at, c.proved
        from people r
        -- every line of the business that this account confirmed: it may have come in the test room
        cross join lateral (select max(p.confirmed_at) as came_at, coalesce(bool_or(p.used_code is not null), false) as proved from public.moved_people p
                             where p.workspace_id = any (v_rooms) and p.new_user_id = r.user_id) c)
    select jsonb_build_object('arrived', true, 'people', coalesce(jsonb_agg(jsonb_build_object(
             'member_id', t.id, 'name', t.name, 'status', t.status,
             'how', case when t.user_id is null then 'waiting' when t.user_id = auth.uid() then 'you'
                         when t.proved then 'code' else 'without_code' end,
             'came_at', case when t.user_id is not null then coalesce(t.came_at, t.claimed_at) end)
             order by lower(t.name), t.id), '[]'))
      from told t);
end
$fn$;
comment on function public.business_move_people_v1(uuid) is
  'For the owner on the new server, with the second factor: who of the business has come, who has not, and who came without the code of the old server.';
revoke execute on function public.business_move_people_v1(uuid) from public, anon;
grant execute on function public.business_move_people_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1510);
