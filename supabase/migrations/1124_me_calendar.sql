-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new reader; one feature registry row; nothing stored changes)
--
-- #4735 M1 -- the person's own calendar, across every business they are connected to.
--   * `me_calendar_v1(p_from, p_to, p_after_at, p_after_key, p_limit)` answers for the caller only, from the caller's own
--     rows, ordered by when, then kind, then id, one page at a time:
--       - in each business where the caller is an active member: their bookings, the classes they attend and the
--         classes they teach, the requests they made while they wait, and the decisions taken on them;
--       - from a business where the caller is not a member, through a billing access grant the caller accepted and that
--         stands: the invoices they received, on their issue day and on their due day, and the reminders sent for them.
--   * Each item names its business and says whether the caller is a member there (a member opens the business's page;
--     anyone else opens the document as received). An amount appears only on an invoice the caller received.
--   * The period is bounded (an end after the start, at most 366 days) and a page holds at most 500 items; `next` is the
--     cursor of the page after, or null. An assistant acting for the person does not read it.

create or replace function public.me_calendar_v1(p_from timestamptz, p_to timestamptz, p_after_at timestamptz default null,
                                                 p_after_key text default null, p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_last jsonb;
begin
  if v_me is null then
    raise exception 'sign in to read your calendar' using errcode = '42501';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not read the person''s calendar' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 366) then
    raise exception 'a calendar period ends after it starts and spans at most 366 days' using errcode = '22023';
  end if;

  with mine as (
    select m.id, m.workspace_id from public.members m
     where m.user_id = v_me and m.status = 'active' and not m.is_kiosk
  ),
  received as (
    select distinct g.workspace_id, g.financial_subject_id from public.billing_access_grants g
     where g.principal_user_id = v_me and g.accepted_at is not null and g.revoked_at is null
       and not exists (select 1 from mine where mine.workspace_id = g.workspace_id)
  ),
  items as (
    select 'booking'::text as kind, r.id, r.workspace_id, true as member, r.starts_at as at, r.ends_at as until,
           coalesce(r.space_label, '') as title, r.status as state, null::integer as amount_minor, null::text as currency,
           null::text as number
      from public.reservations r join mine on mine.id = r.member_id
     where r.status <> 'cancelled' and r.starts_at < p_to and r.ends_at > p_from
    union all
    select 'class', b.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b join mine on mine.id = b.member_id
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null
      from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
      join mine on mine.id = p.member_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status <> 'pending' and e.decided_at >= p_from and e.decided_at < p_to
    union all
    select 'invoice', i.id, i.workspace_id, false, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, false, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, false, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
      from public.invoice_reminders rm join public.invoices i on i.id = rm.invoice_id
      join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and rm.sent_at >= p_from and rm.sent_at < p_to
  ),
  page as (
    select it.*, it.kind || ':' || it.id::text as key from items it
     where p_after_at is null or (it.at, it.kind || ':' || it.id::text) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.kind || ':' || it.id::text
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', w.name, 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p join public.workspaces w on w.id = p.workspace_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$fn$;

revoke execute on function public.me_calendar_v1(timestamptz, timestamptz, timestamptz, text, integer) from public, anon;
grant execute on function public.me_calendar_v1(timestamptz, timestamptz, timestamptz, text, integer) to authenticated;

select public.set_deskilo_schema_version(1124);
