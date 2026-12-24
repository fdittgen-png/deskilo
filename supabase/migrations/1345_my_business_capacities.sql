-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function, read only)
--
-- What each business of this installation knows of the signed-in account: in which capacity, since and until which day,
-- and which parts of the account's profile reach the business for that reason. It reads the stores as they are and keeps
-- nothing of its own:
--
--   * a membership and a request to join are the account's row of "members"; the day one ended is the last change of
--     status in "member_term_changes";
--   * a practitioner is linked by "session_practitioners.member_id"; each engagement is one capacity with its dates;
--   * a billing access is a grant the account accepted; a class guest is the record "class_guest_keys" ties to it.
--
-- A name or an address is never a link. The answer carries a word and two days for each capacity: neither the kind of an
-- engagement nor its services, a rate, a supplier, a note or a reason.

create or replace function public.my_business_capacities_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
begin
  -- the account itself, in the app: the guard of every personal read
  perform public.mcp_require_native();
  return jsonb_build_object('businesses', coalesce((
    with mine as (
      select m.id, m.workspace_id, m.status, m.joined_at, gone.applied_on as gone_on,
             -- a request that was refused never was a membership
             m.status = 'pending' or (m.status = 'exited' and coalesce(gone.from_status, '') = 'pending') as asked
        from public.members m
        left join lateral (select c.applied_on, c.from_status from public.member_term_changes c
                            where c.member_id = m.id and c.kind = 'status' and c.to_status = 'exited' and c.state = 'applied'
                            order by c.applied_on desc, c.created_datetime desc limit 1) gone on m.status = 'exited'
       where m.user_id = v_me and not m.is_kiosk
    ),
    held as (
      select n.workspace_id, 1 as rank, case when n.asked then 'request' else 'member' end as kind,
             (n.joined_at at time zone z.tz)::date as since, n.gone_on as until, n.status = 'exited' as ended
        from mine n join public.workspaces w on w.id = n.workspace_id
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
      union all
      -- a practitioner without a written engagement is still one, with no day; parted, every engagement ends that day at
      -- the latest, and one that had not begun by then never began
      select p.workspace_id, 2, 'practitioner', e.valid_from, least(e.valid_until, z.parted), false
        from mine n join public.session_practitioners p on p.workspace_id = n.workspace_id and p.member_id = n.id
             join public.workspaces w on w.id = p.workspace_id
             cross join lateral (select (p.retired_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as parted) z
             left join public.session_practitioner_engagements e on e.practitioner_id = p.id and e.workspace_id = p.workspace_id
       where z.parted is null or e.valid_from is null or e.valid_from < z.parted
      union all
      select g.workspace_id, 3, 'billing', (g.accepted_at at time zone z.tz)::date, (g.revoked_at at time zone z.tz)::date,
             g.revoked_at is not null
        from public.billing_access_grants g join public.workspaces w on w.id = g.workspace_id
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
       where g.principal_user_id = v_me and g.accepted_at is not null
      union all
      select k.workspace_id, 4, 'guest', (k.created_datetime at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, null, false
        from public.class_guest_keys k join public.workspaces w on w.id = k.workspace_id
       where k.account_id = v_me and k.member_id = public.class_guest_of(k.workspace_id, v_me)
    ),
    capacities as (
      select h.workspace_id,
             jsonb_agg(jsonb_build_object('kind', h.kind, 'since', h.since, 'until', h.until,
                         'state', case when h.ended or h.until <= t.today then 'ended'
                                       when h.since > t.today then 'ahead'
                                       else 'holds' end)
                       order by h.rank, h.since nulls first, h.until nulls last) as list
        from held h cross join lateral (select public.workspace_today(h.workspace_id) as today) t
       group by h.workspace_id
    ),
    -- the parts the account shows to anybody of a space at all: the others need no look at who is there
    shown as materialized (
      select f.part, f.rank from unnest(array['about', 'contact_channels', 'presence', 'reachability']) with ordinality f(part, rank)
       where public.community_field_shown(v_me, f.part, null)
    ),
    -- Who of a business is answered about the account, as member_profile_purposes has it: everybody there once it is a
    -- member, whoever decides the requests while it asks. Without a membership the business reads no profile.
    readers as (
      select n.workspace_id, n.status, r.user_id
        from mine n join public.members r on r.workspace_id = n.workspace_id and r.user_id <> v_me and r.status in ('active', 'paused')
       where n.status in ('active', 'paused')
          or (n.status = 'pending' and public.member_has_permission(r.id, 'manageMembers'))
    )
    select jsonb_agg(jsonb_build_object(
             'workspace_id', w.id,
             'name', nullif(btrim(w.name), ''),
             'test_side', w.environment = 'dev',
             'capacities', c.list,
             -- name and photo come with every answer of the members' list; the other parts as community_field_shown says
             -- for one of the readers. A request shows neither the profession nor who may write.
             'parts', (select coalesce(jsonb_agg(x.part order by x.rank), '[]'::jsonb)
                         from (select 'identity' as part, 0::bigint as rank
                                where exists (select 1 from readers r where r.workspace_id = w.id)
                               union all
                               select s.part, s.rank from shown s
                                where exists (select 1 from readers r
                                               where r.workspace_id = w.id
                                                 and (r.status <> 'pending' or s.part in ('contact_channels', 'presence'))
                                                 and public.community_field_shown(v_me, s.part, r.user_id))) x))
             order by nullif(btrim(w.name), '') is null, lower(btrim(w.name)), w.id)
      from capacities c join public.workspaces w on w.id = c.workspace_id), '[]'::jsonb));
end
$fn$;
revoke execute on function public.my_business_capacities_v1() from public, anon;
grant execute on function public.my_business_capacities_v1() to authenticated;
comment on function public.my_business_capacities_v1() is
  'The signed-in account''s own list: each business of this installation that knows it, in which capacity, since and until which day, and the parts of the profile that reach the business';

select public.set_deskilo_schema_version(1345);
