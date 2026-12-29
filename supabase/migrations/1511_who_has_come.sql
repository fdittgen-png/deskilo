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
    -- each record that stands today, with every old sign-in that leads to it
    ids as (
      select distinct l.move_id, l.old_user_id, l.id from led l join public.members m on m.id = l.id where l.joined_into is null and m.status <> 'exited'),
    -- who holds a record. A code proves the person it was made for: only a line of an old sign-in that leads to this record counts,
    -- and not another one the same account confirmed
    records as (
      select m.id, m.workspace_id, m.user_id, m.status, m.managed_name, coalesce(c.came_at, m.claimed_at) as came_at,
             c.came_at is not null as known, coalesce(c.proved, false) as proved
        from public.members m
        cross join lateral (
          select max(p.confirmed_at) as came_at, bool_or(p.used_code is not null) as proved
            from ids i join public.moved_people p on p.move_id = i.move_id and p.old_user_id = i.old_user_id and p.workspace_id = any (v_rooms)
           where i.id = m.id and p.new_user_id = m.user_id) c
       where m.id in (select i.id from ids i)),
    -- the records of one person hang together by an old sign-in, in both rooms; the smallest number stands for the person
    together(id, other) as (
      select i.id, i.id from ids i
      union
      select t.id, b.id from together t join ids a on a.id = t.other join ids b on b.move_id = a.move_id and b.old_user_id = a.old_user_id),
    persons as (
      select t.id, min(t.other::text) as person from together t group by t.id),
    states as (
      select p.person,
             (array_agg(r.id order by (r.workspace_id = v_main) desc, r.id))[1] as shown,
             count(r.user_id) as taken, count(distinct r.user_id) as holders,
             count(*) filter (where r.user_id is not null and not r.proved) as unproved,
             coalesce(bool_and(r.user_id = auth.uid() and r.known) filter (where r.user_id is not null), false) as you,
             max(r.came_at) filter (where r.user_id is not null) as came_at,
             max(r.came_at) filter (where r.user_id is not null and not r.proved) as unproved_at,
             array_agg(distinct case when r.workspace_id = v_main then 'live' else 'test' end) filter (where r.user_id is not null and not r.proved) as unproved_in
        from records r join persons p on p.id = r.id group by p.person),
    told as (
      select r.id, r.status, s.came_at, s.unproved_at, s.unproved_in,
             case when s.taken = 0 then 'waiting' when s.holders > 1 then 'without_code' when s.you then 'you'
                  when s.unproved > 0 then 'without_code' else 'code' end as how,
             coalesce(nullif(public.account_display_name(r.user_id), ''), nullif(r.managed_name, ''),
                      (select nullif(btrim(concat_ws(' ', i.identity ->> 'first_name', i.identity ->> 'last_name')), '')
                         from public.managed_identities i where i.member_id = r.id), '') as name
        from states s join records r on r.id = s.shown)
    select jsonb_build_object('arrived', true, 'people', coalesce(jsonb_agg(jsonb_build_object(
             'member_id', t.id, 'name', t.name, 'status', t.status, 'how', t.how,
             -- in which room somebody took the place without the code; a business with one room has nothing to tell apart
             'rooms', case when t.how = 'without_code' and cardinality(v_rooms) > 1 then to_jsonb(t.unproved_in) end,
             'came_at', case when t.how = 'without_code' then coalesce(t.unproved_at, t.came_at) else t.came_at end)
             order by lower(t.name), t.id), '[]'))
      from told t);
end
$fn$;
comment on function public.business_move_people_v1(uuid) is
  'For the owner on the new server, with the second factor: who of the business has come, who has not, and who came without the code of the old server.';
revoke execute on function public.business_move_people_v1(uuid) from public, anon;
grant execute on function public.business_move_people_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1511);
