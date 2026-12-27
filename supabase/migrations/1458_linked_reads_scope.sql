-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column, one more parameter with a default, two more keys in two answers, three helpers the server keeps to itself; an app of
-- the last release sends the two parameters it knows and shares from today on, and reads the hours and the rentals in the shape it knows)
--
-- Two linked businesses read of each other what belongs to their link.
--
--   * party_link_hours_v1 answers the completed classes a teacher gave under an engagement whose supplier is the business that
--     reads, inside the days of the engagement and from the day the host shares them from. A class says itself under which
--     engagement each teacher gave it (session_given_by, which the fee statements ask as well), and a supplier is that business by
--     its confirmed link. A class without an engagement belongs to no business: it is not guessed.
--   * share_party_link_hours_v1 takes the day the hours are shared from: today when none is named, an earlier day when one is, never
--     one that has not come (DKU07). Named again for a share that stands, the day is changed.
--   * Each teacher of the answer says the day (shared_from), and what is missing when no engagement leads to that business. The host
--     reads in party_links_v1 which step is left: 'engagement', or 'supplier_link' where the supplier of one is not linked with it.
--   * linked_rentals_v1 answers the bookings marked as rented and those with a rental charge that stands, from the day the link was
--     confirmed; one that began before and still ran on that day is among them.
--   * A link that ended and was made again is a new link: it shares no hours until that is said, and its rentals start with its day.
--
-- Rows that change: none. party_links gets the column hours_shared_from, empty for every share there is; an empty one means the day the
-- link was confirmed, so a business that reads hours keeps those held under its own engagement since then.

-- audience: all row readers (who manages the teachers sees from which day their hours are shared)
alter table public.party_links
  add column hours_shared_from date,
  add constraint party_links_hours_from_shared check (hours_shared_from is null or hours_shared_at is not null);
comment on column public.party_links.hours_shared_from is
  'The first day whose hours the host shares, in its own calendar; empty on a share made before a day could be named, which counts from the day the link was confirmed.';

-- The first day whose hours a link shares, where the host is; null while it shares none.
create or replace function public.party_link_hours_from(l public.party_links)
returns date language sql stable security definer set search_path = public as $fn$
  select case when l.hours_shared_at is not null then coalesce(l.hours_shared_from, (
           select (coalesce(l.decided_at, l.hours_shared_at) at time zone w.timezone)::date from public.workspaces w where w.id = l.workspace_id)) end
$fn$;
revoke execute on function public.party_link_hours_from(public.party_links) from public, anon, authenticated;

-- The engagements of a linked teacher whose supplier is the business of the link, with their days: the supplier's own confirmed link
-- says which business it is.
create or replace function public.party_link_engagements(l public.party_links)
returns table (engagement_id uuid, valid_from date, valid_until date)
language sql stable security definer set search_path = public as $fn$
  select e.id, e.valid_from, e.valid_until
    from public.session_practitioner_engagements e
    join public.session_practitioner_engagement_suppliers es on es.engagement_id = e.id
    join public.party_links s on s.workspace_id = e.workspace_id and s.subject_kind = 'supplier' and s.supplier_id = es.supplier_id
                             and s.target_workspace_id = l.target_workspace_id and s.state = 'confirmed'
   where e.workspace_id = l.workspace_id and e.practitioner_id = l.practitioner_id
$fn$;
revoke execute on function public.party_link_engagements(public.party_links) from public, anon, authenticated;

-- What a shared teacher still needs before any hour belongs to the business of the link: an engagement through a supplier, or the
-- link of that supplier. Null when nothing is missing, and for a link that shares no hours.
create or replace function public.party_link_hours_missing(l public.party_links)
returns text language sql stable security definer set search_path = public as $fn$
  select case when l.hours_shared_at is null or l.state <> 'confirmed' or exists (select 1 from public.party_link_engagements(l)) then null
              when exists (select 1 from public.session_practitioner_engagements e
                             join public.session_practitioner_engagement_suppliers es on es.engagement_id = e.id
                            where e.workspace_id = l.workspace_id and e.practitioner_id = l.practitioner_id) then 'supplier_link'
              else 'engagement' end
$fn$;
revoke execute on function public.party_link_hours_missing(public.party_links) from public, anon, authenticated;

-- The host shares a linked teacher's hours from a day on, or withdraws them; one more parameter, so the shorter one goes.
drop function if exists public.share_party_link_hours_v1(uuid, boolean);
-- restates 1111
create or replace function public.share_party_link_hours_v1(p_link_id uuid, p_share boolean, p_from date default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  v_me uuid;
  v_from date;
  v_changed boolean;
begin
  if public.mcp_is_delegated() then
    raise exception 'only someone who manages the teachers shares their hours' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id for update;
  if l.id is null or l.subject_kind <> 'teacher' or l.state <> 'confirmed'
     or not public.has_permission(l.workspace_id, 'manageServices') then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if p_share is null then
    raise exception 'a grant shares or withdraws' using errcode = 'DKU07';
  end if;
  if p_share then
    -- without a day a share that stands keeps the one it has: an app that knows none changes nothing by asking again
    v_from := coalesce(p_from, public.party_link_hours_from(l), public.workspace_today(l.workspace_id));
    if not isfinite(v_from) or v_from > public.workspace_today(l.workspace_id) then
      raise exception 'hours are shared from today or an earlier day' using errcode = 'DKU07';
    end if;
  end if;
  v_changed := v_from is distinct from public.party_link_hours_from(l);
  if v_changed then
    select m.id into v_me from public.members m
     where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.party_links
       set hours_shared_at = case when p_share then now() end, hours_shared_by = case when p_share then v_me end, hours_shared_from = v_from
     where id = l.id;
  end if;
  return jsonb_build_object('link_id', l.id, 'hours_shared', p_share, 'hours_shared_from', v_from, 'changed', v_changed);
end;
$fn$;
revoke execute on function public.share_party_link_hours_v1(uuid, boolean, date) from public, anon;
grant execute on function public.share_party_link_hours_v1(uuid, boolean, date) to authenticated;

-- restates 1111 as 1437 patched it: a teacher's link says from which day its hours are shared and what is missing for them
create or replace function public.party_links_v1(p_workspace_id uuid, p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or public.party_link_right(p_kind) is null
     or not public.has_permission(p_workspace_id, public.party_link_right(p_kind)) then
    raise exception 'only whoever manages the teachers or the suppliers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.party_link_answer(l, false) - 'replayed'
                     || jsonb_build_object('business', case when l.state = 'confirmed' then w.name end,
                                           'hours_shared', l.hours_shared_at is not null)
                     || case when l.subject_kind = 'supplier' then public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)
                             else jsonb_build_object('hours_shared_from', public.party_link_hours_from(l), 'hours_missing', public.party_link_hours_missing(l)) end
                     order by l.requested_at desc, l.id)
      from public.party_links l join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id and l.subject_kind = p_kind), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_v1(uuid, text) from public, anon;
grant execute on function public.party_links_v1(uuid, text) to authenticated;

-- restates 1111 as 1331 patched it: the hours held for the business that reads, and what is missing where none can be
create or replace function public.party_link_hours_v1(p_workspace_id uuid, p_host_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads the hours shared with it' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    raise exception 'a span of at most a year' using errcode = 'DKU07';
  end if;
  if not exists (select 1 from public.party_links l
                  where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
                    and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_host_workspace_id;
  return coalesce((
    with shared as materialized (
      select l.id, l.practitioner_id, p.display_name, public.party_link_hours_from(l) as since, public.party_link_hours_missing(l) as missing
        from public.party_links l join public.session_practitioners p on p.id = l.practitioner_id
       where l.workspace_id = p_host_workspace_id and l.target_workspace_id = p_workspace_id
         and l.subject_kind = 'teacher' and l.state = 'confirmed' and l.hours_shared_at is not null
    ), engaged as materialized (
      select l.id as link_id, e.* from public.party_links l cross join lateral public.party_link_engagements(l) e
       where l.id in (select h.id from shared h)
    )
    select jsonb_agg(jsonb_build_object(
             'link_id', h.id, 'teacher', h.display_name, 'shared_from', h.since,
             -- which step is left is the host's business; the one that reads is told that no engagement leads to it
             'missing', case when h.missing is not null then 'engagement' end,
             'classes', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'day', d.day, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'minutes', (extract(epoch from s.ends_at - s.starts_at) / 60)::int, 'service', sv.name)
                      order by s.starts_at, s.id)
                 from public.sessions s join public.services sv on sv.id = s.service_id
                 cross join lateral (select (s.starts_at at time zone v_tz)::date as day) d
                where s.workspace_id = p_host_workspace_id and s.state = 'completed' and s.ends_at <= now()
                  and d.day between greatest(p_from, h.since) and p_to
                  and exists (select 1 from public.session_given_by(s.id) g join engaged e on e.link_id = h.id and e.engagement_id = g.engagement_id
                               where g.practitioner_id = h.practitioner_id and daterange(e.valid_from, e.valid_until, '[)') @> d.day)), '[]'::jsonb))
           order by h.display_name, h.id)
      from shared h), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_link_hours_v1(uuid, uuid, date, date) from public, anon;
grant execute on function public.party_link_hours_v1(uuid, uuid, date, date) to authenticated;

-- restates 1357: what is rented to the linked customer, from the day of the link
create or replace function public.linked_rentals_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'managePurchases', null,
    'only whoever manages the purchases reads what this business rents');
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'business', w.name, 'rentals', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'place', coalesce(public.mcp_place_label(r.seat_id, r.desk_id, r.office_id, r.level_id),
                                        public.reservation_charge_place_day(c) ->> 'place', ''),
                      'from', r.starts_at, 'until', r.ends_at, 'charge_cents', c.amount_cents, 'currency', w.currency_code)
                      order by r.starts_at desc, r.id)
               from public.reservations r
               left join public.reservation_charges c on c.reservation_id = r.id and c.reversed_at is null
              where r.workspace_id = l.workspace_id and r.member_id = l.member_id and r.status <> 'cancelled'
                and (r.rented or c.id is not null)
                -- the whole day of the confirmation, where the place is
                and r.ends_at > date_trunc('day', coalesce(l.decided_at, l.requested_at), w.timezone)), '[]'::jsonb))
             order by w.name, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
     where l.target_workspace_id = p_workspace_id and l.state = 'confirmed'), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.linked_rentals_v1(uuid) from public, anon;
grant execute on function public.linked_rentals_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1458);
