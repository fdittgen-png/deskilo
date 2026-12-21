-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one read; no table, no right, no row changes)
--
-- The studio's customers at the desk: one read of the people the business gives sessions to, for the customers table.
--   * session_desk_customers_v1: who books for any practitioner (manageReservations or manageServices) reads every
--     active person who holds or held something for sessions or was ever booked into one, with what they hold now and
--     until when, their last visit, and how often they cancelled late or did not come.
--   * A practitioner (viewRoster, checkInSessions or bookOwnAppointments, without the desk's rights) reads only their own
--     clients, as the client search finds them (session_client_is_mine): the name and the last visit with them. What a
--     person holds and their late cancellations and no-shows are figures about that person the desk reads; reading a
--     roster gives no right to them, and the answer says which of the two scopes it is so the table drops the columns
--     instead of showing them empty.
--   * What a person holds is what the studio sold or granted: the coworking holdings the use catalogue mirrors
--     (source_kind migrated: a member's share, carnets of half-days, guest passes) neither make someone a customer of the
--     studio nor show as held here, or every member of a coworking studio would be listed with their plan.
--   * No money: the open amount per currency is the receivables' read, under the finance rights, never this one.
-- Refusals: DKN01 the sessions are off, the call is an assistant's, or none of the rights above is held.

create or replace function public.session_desk_customers_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_all boolean;
  v_me uuid;
  v_today date;
  -- A bound on one answer: the table says when it is not every customer instead of reading a business without end.
  v_limit constant int := 2000;
  v_rows jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.session_books_for_anyone(p_workspace_id)
             or public.has_permission(p_workspace_id, 'viewRoster')
             or public.has_permission(p_workspace_id, 'checkInSessions')
             or public.has_permission(p_workspace_id, 'bookOwnAppointments')) then
    perform public.refuse('DKN01', null, 'reading the customers is not allowed');
  end if;
  v_all := public.session_books_for_anyone(p_workspace_id);
  v_me := public.session_caller_member(p_workspace_id);
  -- the business's day, not the database's: a pass valid until today is still held this evening in the business
  v_today := public.workspace_today(p_workspace_id);

  if v_all then
    select coalesce(jsonb_agg(c.row order by c.sort_name, c.id), '[]'::jsonb) into v_rows
      from (select m.id, lower(n.name) as sort_name,
                   jsonb_build_object(
                     'member_id', m.id,
                     'name', n.name,
                     'has_account', m.user_id is not null,
                     'last_visit', (select max(s.starts_at)
                                      from public.session_bookings b
                                      join public.sessions s on s.id = b.session_id
                                     where b.workspace_id = p_workspace_id and b.member_id = m.id
                                       and b.state = 'attended' and s.starts_at < now()),
                     'late_cancellations', (select count(*)
                                              from public.session_bookings b
                                             where b.workspace_id = p_workspace_id and b.member_id = m.id
                                               and b.state = 'cancelled' and b.cancelled_late is true),
                     'no_shows', (select count(*)
                                    from public.session_bookings b
                                   where b.workspace_id = p_workspace_id and b.member_id = m.id
                                     and b.state = 'no_show'),
                     'holdings', (select coalesce(jsonb_agg(jsonb_build_object(
                                           'entitlement_id', e.id,
                                           'name', e.product ->> 'name',
                                           'kind', e.product ->> 'kind',
                                           'state', e.state,
                                           'sessions_left', e.sessions_left,
                                           'valid_until', e.valid_until,
                                           'frozen_until', (select max(f.to_date)
                                                              from public.session_entitlement_freezes f
                                                             where f.workspace_id = p_workspace_id
                                                               and f.entitlement_id = e.id
                                                               and f.from_date <= v_today and f.to_date >= v_today))
                                         -- the one that ends first is the one the person uses first
                                         order by e.valid_until nulls last, e.id), '[]'::jsonb)
                                    from public.session_entitlements e
                                   where e.workspace_id = p_workspace_id and e.member_id = m.id
                                     and e.source_kind <> 'migrated'
                                     and e.state in ('pending', 'active')
                                     and (e.valid_until is null or e.valid_until >= v_today))) as row
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active'
               and (exists (select 1 from public.session_bookings b
                             where b.workspace_id = p_workspace_id and b.member_id = m.id)
                    or exists (select 1 from public.session_entitlements e
                                where e.workspace_id = p_workspace_id and e.member_id = m.id
                                  and e.source_kind <> 'migrated'))
             order by lower(n.name), m.id
             limit v_limit + 1) c;
  else
    -- a practitioner's own clients: the name and the last visit with them, nothing the desk alone reads
    select coalesce(jsonb_agg(c.row order by c.sort_name, c.id), '[]'::jsonb) into v_rows
      from (select m.id, lower(n.name) as sort_name,
                   jsonb_build_object(
                     'member_id', m.id,
                     'name', n.name,
                     'has_account', m.user_id is not null,
                     'last_visit', (select max(s.starts_at)
                                      from public.session_bookings b
                                      join public.sessions s on s.id = b.session_id
                                      join public.session_practitioners p on p.id = s.practitioner_id
                                     where b.workspace_id = p_workspace_id and b.member_id = m.id
                                       and p.member_id = v_me
                                       and b.state = 'attended' and s.starts_at < now())) as row
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active'
               and public.session_client_is_mine(p_workspace_id, m.id)
             order by lower(n.name), m.id
             limit v_limit + 1) c;
  end if;

  return jsonb_build_object(
    'scope', case when v_all then 'all' else 'own' end,
    'complete', jsonb_array_length(v_rows) <= v_limit,
    'customers', case when jsonb_array_length(v_rows) <= v_limit then v_rows
                      else (select jsonb_agg(x.r order by x.i) from jsonb_array_elements(v_rows) with ordinality x (r, i)
                             where x.i <= v_limit) end);
end;
$fn$;
revoke execute on function public.session_desk_customers_v1(uuid) from public, anon;
grant execute on function public.session_desk_customers_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1241);
