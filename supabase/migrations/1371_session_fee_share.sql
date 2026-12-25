-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns, a third kind of rule and new fields of the answers; an app of the last release shows a rule by share without its
-- kind, never changes it, and reads the fee of a line and a reason it does not know as it always did)
--
-- A teacher's fee as a share of what their class was worth.
--
--   * session_fee_rules.basis 'share': the share in hundredths of a percent, 0 to 10000, in share_points; the amount is 0.
--   * the worth of a class is what it took of the sales, as session_sale_allocations keeps it, VAT included. The fee is the
--     worth times the share, rounded once per session and teacher, half a unit up, never below 0.
--   * a class somebody has still to pay, or whose rest is not invoiced, is to settle (worth_open). What never completes itself, a
--     visit by membership, a sale nobody can share or one in another currency, is named on the line instead.
--   * the worth, the share and the fee are kept with the confirmation. When the worth changes after it, the supplier's next open
--     statement names the class, and a person takes the difference over as a correction.

-- whoever reads the finances reads the rows of both tables, and with them the new columns
-- audience: all row readers
alter table public.session_fee_rules drop constraint session_fee_rules_basis_check;
alter table public.session_fee_rules add constraint session_fee_rules_basis_check check (basis in ('session', 'hour', 'share'));
alter table public.session_fee_rules add column share_points int check (share_points between 0 and 10000);
alter table public.session_fee_rules add constraint session_fee_rules_share
  check ((basis = 'share') = (share_points is not null) and (basis <> 'share' or amount_minor = 0));
comment on column public.session_fee_rules.share_points is 'The share of what a class was worth, in hundredths of a percent; there exactly when the basis is share.';

alter table public.session_fee_lines drop constraint session_fee_lines_basis_check;
alter table public.session_fee_lines add constraint session_fee_lines_basis_check check (basis in ('session', 'hour', 'share'));
alter table public.session_fee_lines add column share_points int check (share_points between 0 and 10000);
alter table public.session_fee_lines add column worth_minor bigint;
alter table public.session_fee_lines add column worth_missing text[] check (worth_missing <@ array['membership', 'other_currency', 'unreadable']);
-- a correction keeps the worth it was made at: from there on a change is a new one
alter table public.session_fee_lines add constraint session_fee_lines_share
  check ((basis is not distinct from 'share') = (share_points is not null)
     and (share_points is not null) = (worth_missing is not null)
     and (share_points is null or (worth_minor is not null and rate_minor = 0))
     and (worth_minor is null or share_points is not null or kind = 'correction'));
comment on column public.session_fee_lines.share_points is 'The share the fee was reckoned with, in hundredths of a percent.';
comment on column public.session_fee_lines.worth_minor is 'What the class was worth, VAT included, when the line or the correction was made.';
comment on column public.session_fee_lines.worth_missing is 'What is not in the worth and never will be by itself.';

-- ── the arithmetic and the worth ────────────────────────────────────────────────────────────────────────────────────
-- The fee for a share of [p_worth_minor]: rounded once, half a unit up, never below 0.
create function public.session_fee_share(p_worth_minor bigint, p_share_points int)
returns bigint language sql immutable set search_path = public as $function$
  select round(greatest(p_worth_minor, 0)::numeric * p_share_points / 10000)::bigint;
$function$;
comment on function public.session_fee_share(bigint, int) is 'The fee for a share, in hundredths of a percent, of what a class was worth.';
revoke execute on function public.session_fee_share(bigint, int) from public, anon, authenticated;

-- What a class took of the sales in one currency, VAT included.
create function public.session_fee_worth(p_session_id uuid, p_currency text)
returns bigint language sql stable security definer set search_path = public as $function$
  select coalesce(sum(a.amount_minor), 0)::bigint
    from public.sessions s join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
   where s.id = p_session_id and a.currency = p_currency;
$function$;
comment on function public.session_fee_worth(uuid, text) is 'What a class was worth in one currency, as the fees of teachers read it.';
revoke execute on function public.session_fee_worth(uuid, text) from public, anon, authenticated;

-- What is not in that worth: the reasons of session_worth_open, and a sale in another currency.
create function public.session_fee_worth_missing(p_session_id uuid, p_currency text)
returns text[] language sql stable security definer set search_path = public as $function$
  select coalesce(array_agg(m.reason order by m.reason collate "C"), '{}')
    from (select unnest(public.session_worth_open(p_session_id)) as reason
          union all
          select 'other_currency' where exists (
            select 1 from public.sessions s join public.session_sale_allocations a on a.workspace_id = s.workspace_id and a.session_id = s.id
             where s.id = p_session_id and a.currency <> p_currency
             group by a.currency having sum(a.amount_minor) <> 0)) m;
$function$;
comment on function public.session_fee_worth_missing(uuid, text) is 'What is not in the worth of a class, as the fees of teachers read it.';
revoke execute on function public.session_fee_worth_missing(uuid, text) from public, anon, authenticated;

-- ── the statement ───────────────────────────────────────────────────────────────────────────────────────────────────
-- it answers three columns more: a function's columns are only changed by making it again
drop function public.session_fee_sessions(public.session_fee_statements);
-- The sessions statement [p_statement] is about, one row for each teacher who gave one under a contract with its supplier:
-- those of the period, and those of a period already confirmed that were settled since. [settle] is null for a line, else
-- says what is missing: the engagement, the rule, the closing of the attendance, or a part of the worth its fee is a share of.
-- restates 1327
create or replace function public.session_fee_sessions(p_statement public.session_fee_statements)
returns table (session_id uuid, practitioner_id uuid, engagement_id uuid, service_id uuid, day date, starts_at timestamptz,
  minutes int, outcome text, booked int, attended int, no_shows int, late_cancelled int, rule_id uuid, basis text,
  rate_minor bigint, fee_minor bigint, settle text, revision int, share_points int, worth_minor bigint, worth_missing text[])
language sql stable security definer set search_path = public as $function$
  with confirmed as (
    select t.period_start, t.period_end from public.session_fee_statements t
     where t.workspace_id = p_statement.workspace_id and t.supplier_id = p_statement.supplier_id and t.state = 'confirmed'
       and t.period_start < p_statement.period_start
  ), given as (
    -- the day a session starts on where the business is: it decides the period and the rule
    select s.*, g.practitioner_id as teacher, g.engagement_id as under, d.day,
           (d.day >= p_statement.period_start and d.day < p_statement.period_end) as own_period
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day) d
      cross join lateral public.session_given_by(s.id) g
     where s.workspace_id = p_statement.workspace_id
       and s.starts_at < p_statement.period_end + 2
       and s.starts_at >= least(p_statement.period_start, (select min(c.period_start) from confirmed c)) - 2
       -- a session the timetable replaced was never called off: the one that took its place is there
       and (s.state = 'completed' or (s.state = 'cancelled' and s.state_reason is distinct from 'entry_changed')
            or (s.state in ('scheduled', 'held_for_payment') and s.ends_at < now()))
       and ((d.day >= p_statement.period_start and d.day < p_statement.period_end)
            or exists (select 1 from confirmed c where d.day >= c.period_start and d.day < c.period_end))
  ), paid as (
    select v.*, e.kind as engagement_kind, l.supplier_id as owed_to,
           round(extract(epoch from v.ends_at - v.starts_at) / 60)::int as length_minutes
      from given v
      left join public.session_practitioner_engagements e on e.workspace_id = v.workspace_id and e.id = v.under
      left join public.session_practitioner_engagement_suppliers l on l.engagement_id = e.id
     where not exists (select 1 from public.session_fee_lines x join public.session_fee_statements t on t.id = x.statement_id
                        where x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher
                          and t.id <> p_statement.id and (t.state = 'confirmed' or not v.own_period))
       and not (p_statement.state = 'confirmed' and exists (select 1 from public.session_fee_lines x
                 where x.statement_id = p_statement.id and x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher))
  )
  select p.id, p.teacher, p.under, p.service_id, p.day, p.starts_at, p.length_minutes,
         case when p.state = 'cancelled' then 'called_off' else 'held' end,
         b.booked, b.attended, b.no_shows, b.late_cancelled,
         r.id, r.basis, r.amount_minor,
         -- a session that did not take place earns nothing; an hour's rate is rounded once, on the line, half a unit up
         case when p.state = 'cancelled' then 0
              when r.basis = 'hour' then round(r.amount_minor::numeric * p.length_minutes / 60)::bigint
              when r.basis = 'share' then public.session_fee_share(v.worth_minor, r.share_points)
              else r.amount_minor end,
         case when p.state = 'cancelled' then null
              when p.owed_to is null then 'no_engagement'
              when p.state <> 'completed' then 'not_closed'
              when r.id is null then 'no_rule'
              -- somebody has still to pay, or the rest is on no invoice: the worth is not known yet
              when v.worth_missing && array['to_pay', 'not_invoiced'] then 'worth_open' end,
         p.revision, r.share_points, v.worth_minor, v.worth_missing
    from paid p
    cross join lateral (
      select count(*) filter (where k.state in ('booked', 'held', 'attended', 'no_show'))::int as booked,
             count(*) filter (where k.state = 'attended')::int as attended,
             count(*) filter (where k.state = 'no_show')::int as no_shows,
             count(*) filter (where k.state = 'cancelled' and k.cancelled_late)::int as late_cancelled
        from public.session_bookings k where k.workspace_id = p.workspace_id and k.session_id = p.id) b
    -- the rule for the service goes before the one for every service
    left join lateral (
      select f.* from public.session_fee_rules f
       where f.workspace_id = p.workspace_id and f.engagement_id = p.under and p.state <> 'cancelled'
         and (f.service_id is null or f.service_id = p.service_id) and f.currency = p_statement.currency
         and daterange(f.valid_from, f.valid_until, '[)') @> p.day
       order by f.service_id nulls last limit 1) r on true
    -- the worth is read once, and for a rule by share alone
    cross join lateral (
      select case when r.basis = 'share' then public.session_fee_worth(p.id, p_statement.currency) end as worth_minor,
             case when r.basis = 'share' then public.session_fee_worth_missing(p.id, p_statement.currency) end as worth_missing
      offset 0) v
   where (p.owed_to = p_statement.supplier_id and p.engagement_kind in ('contractor', 'supplied'))
      -- given under no engagement by somebody this supplier sends: listed until a person says under which
      or (p.state <> 'cancelled' and coalesce(p.engagement_kind, 'unstated') = 'unstated' and exists (
            select 1 from public.session_practitioner_engagements o
              join public.session_practitioner_engagement_suppliers os on os.engagement_id = o.id
             where o.workspace_id = p.workspace_id and o.practitioner_id = p.teacher and os.supplier_id = p_statement.supplier_id));
$function$;
revoke execute on function public.session_fee_sessions(public.session_fee_statements) from public, anon, authenticated;

-- Brings the session lines of the proposed statement [p_id] to what the sessions and the rules say now, and answers whether
-- that changed anything. A statement that changed is a new revision: whoever confirms has read the lines they confirm.
-- restates 1327
create or replace function public.session_fee_refresh(p_id uuid)
returns boolean language plpgsql volatile security definer set search_path = public as $function$
declare
  t public.session_fee_statements;
  v_lines jsonb;
  v_gone int;
  v_written int;
begin
  select * into t from public.session_fee_statements x where x.id = p_id;
  select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb) into v_lines from public.session_fee_sessions(t) f where f.settle is null;
  -- a session given under another contract since it was proposed leaves the proposal it was on
  with moved as (
    delete from public.session_fee_lines l
     using jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
     where l.kind = 'session' and l.session_id = n.session_id and l.practitioner_id = n.practitioner_id and l.statement_id <> t.id
    returning l.statement_id)
  update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select m.statement_id from moved m);
  delete from public.session_fee_lines l
   where l.statement_id = t.id and l.kind = 'session'
     and not exists (select 1 from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
                      where n.session_id = l.session_id and n.practitioner_id = l.practitioner_id);
  get diagnostics v_gone = row_count;
  insert into public.session_fee_lines as l (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
    day, starts_at, minutes, outcome, booked, attended, no_shows, late_cancelled, rule_id, basis, rate_minor, fee_minor,
    share_points, worth_minor, worth_missing)
  select t.workspace_id, t.id, 'session', n.session_id, n.practitioner_id, n.engagement_id, n.service_id, n.day, n.starts_at,
         n.minutes, n.outcome, n.booked, n.attended, n.no_shows, n.late_cancelled, n.rule_id, n.basis, n.rate_minor, n.fee_minor,
         n.share_points, n.worth_minor, n.worth_missing
    from jsonb_populate_recordset(null::public.session_fee_lines, v_lines) n
  on conflict (session_id, practitioner_id) where kind = 'session' do update
     set engagement_id = excluded.engagement_id, service_id = excluded.service_id, day = excluded.day, starts_at = excluded.starts_at,
         minutes = excluded.minutes, outcome = excluded.outcome, booked = excluded.booked, attended = excluded.attended,
         no_shows = excluded.no_shows, late_cancelled = excluded.late_cancelled, rule_id = excluded.rule_id,
         basis = excluded.basis, rate_minor = excluded.rate_minor, fee_minor = excluded.fee_minor,
         share_points = excluded.share_points, worth_minor = excluded.worth_minor, worth_missing = excluded.worth_missing
   where (l.engagement_id, l.service_id, l.day, l.starts_at, l.minutes, l.outcome, l.booked, l.attended, l.no_shows,
          l.late_cancelled, l.rule_id, l.basis, l.rate_minor, l.fee_minor, l.share_points, l.worth_minor, l.worth_missing)
         is distinct from (excluded.engagement_id, excluded.service_id, excluded.day, excluded.starts_at, excluded.minutes,
          excluded.outcome, excluded.booked, excluded.attended, excluded.no_shows, excluded.late_cancelled, excluded.rule_id,
          excluded.basis, excluded.rate_minor, excluded.fee_minor, excluded.share_points, excluded.worth_minor, excluded.worth_missing);
  get diagnostics v_written = row_count;
  if v_gone + v_written = 0 then
    return false;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return true;
end;
$function$;
revoke execute on function public.session_fee_refresh(uuid) from public, anon, authenticated;

-- restates 1327
create or replace function public.session_fee_line_json(l public.session_fee_lines)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', l.id, 'kind', l.kind, 'session_id', l.session_id, 'practitioner_id', l.practitioner_id,
           'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id),
           'service_id', l.service_id, 'service_name', (select s.name from public.services s where s.id = l.service_id),
           'day', l.day, 'starts_at', l.starts_at, 'minutes', l.minutes, 'outcome', l.outcome, 'booked', l.booked,
           'attended', l.attended, 'no_shows', l.no_shows, 'late_cancelled', l.late_cancelled, 'basis', l.basis,
           'rate_minor', l.rate_minor, 'fee_minor', l.fee_minor, 'label', l.label, 'corrects_line_id', l.corrects_line_id,
           'share_points', l.share_points, 'worth_minor', l.worth_minor, 'worth_missing', l.worth_missing);
$function$;
revoke execute on function public.session_fee_line_json(public.session_fee_lines) from public, anon, authenticated;

-- The confirmed sessions of the supplier whose worth changed since, on the open statement that can take the difference over: the
-- first after the one that paid them, or the one that corrects them already. A correction, taken over or by hand, settles the
-- worth it was made at. The worth is compared for lines by share alone.
create function public.session_fee_worth_changed(t public.session_fee_statements)
returns jsonb language sql stable security definer set search_path = public as $function$
  select coalesce(jsonb_agg(jsonb_build_object('line_id', l.id, 'session_id', l.session_id, 'practitioner_id', l.practitioner_id,
           'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id),
           'service_id', l.service_id, 'service_name', (select s.name from public.services s where s.id = l.service_id),
           'day', l.day, 'starts_at', l.starts_at, 'period_start', c.period_start, 'share_points', l.share_points,
           'worth_then', k.worth, 'worth_now', n.worth, 'fee_paid', k.paid, 'fee_now', public.session_fee_share(n.worth, l.share_points))
           order by l.starts_at, l.id), '[]'::jsonb)
    from public.session_fee_statements c
    join public.session_fee_lines l on l.statement_id = c.id and l.kind = 'session' and l.basis = 'share'
    cross join lateral (
      select l.fee_minor + coalesce(sum(f.fee_minor), 0)::bigint as paid,
             coalesce((array_agg(f.worth_minor order by x.state = 'proposed' desc, x.confirmed_at desc, x.period_start desc)
                         filter (where f.worth_minor is not null))[1], l.worth_minor) as worth,
             bool_or(x.id = t.id) as here, bool_or(x.state = 'proposed') as taken
        from public.session_fee_lines f join public.session_fee_statements x on x.id = f.statement_id
       where f.corrects_line_id = l.id) k
    cross join lateral (select public.session_fee_worth(l.session_id, t.currency) as worth offset 0) n
   where t.state = 'proposed' and c.state = 'confirmed' and c.workspace_id = t.workspace_id and c.supplier_id = t.supplier_id
     and c.currency = t.currency
     and case when k.taken then k.here
              else t.id = (select x.id from public.session_fee_statements x
                            where x.workspace_id = t.workspace_id and x.supplier_id = t.supplier_id and x.state = 'proposed'
                              and x.period_start > c.period_start order by x.period_start limit 1) end
     and n.worth <> k.worth and public.session_fee_share(n.worth, l.share_points) <> k.paid;
$function$;
comment on function public.session_fee_worth_changed(public.session_fee_statements) is 'The confirmed sessions whose worth changed since, for the statement that can correct them.';
revoke execute on function public.session_fee_worth_changed(public.session_fee_statements) from public, anon, authenticated;

-- A statement as the desk reads it: its lines, the sessions still to settle with the engagements each may take, what it is
-- owed by, and what the invoice differs by.
-- restates 1327
create or replace function public.session_fee_statement_json(t public.session_fee_statements)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', t.id, 'supplier_id', t.supplier_id,
    'supplier_name', (select s.name from public.suppliers s where s.id = t.supplier_id),
    'period_start', t.period_start, 'period_end', t.period_end, 'currency', t.currency, 'state', t.state, 'revision', t.revision,
    'confirmed_at', t.confirmed_at, 'confirmed_by', t.confirmed_by,
    'lines', coalesce((select jsonb_agg(public.session_fee_line_json(l) order by l.kind = 'session' desc, l.starts_at, l.created_datetime, l.id)
                         from public.session_fee_lines l where l.statement_id = t.id), '[]'::jsonb),
    'total_minor', public.session_fee_total(t.id),
    'to_settle', coalesce((
      select jsonb_agg(jsonb_build_object('session_id', f.session_id, 'revision', f.revision, 'practitioner_id', f.practitioner_id,
               'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = f.practitioner_id),
               'service_id', f.service_id, 'service_name', (select s.name from public.services s where s.id = f.service_id),
               'engagement_id', f.engagement_id, 'day', f.day, 'starts_at', f.starts_at, 'minutes', f.minutes, 'reason', f.settle,
               'worth_missing', case when f.settle = 'worth_open' then f.worth_missing end,
               'choices', case when f.settle = 'no_engagement' then coalesce((
                 select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind) order by e.kind, e.id)
                   from public.session_practitioner_engagements e
                  where e.kind <> 'unstated'
                    and e.id = any (public.session_engagements_in_force(t.workspace_id, f.practitioner_id, f.service_id, f.day))),
                 '[]'::jsonb) end) order by f.starts_at, f.session_id)
        from public.session_fee_sessions(t) f where f.settle is not null), '[]'::jsonb),
    'worth_changed', public.session_fee_worth_changed(t),
    'document', public.session_fee_bill(t.document_id) || jsonb_build_object('origin', t.document_origin),
    'invoice', public.session_fee_bill(t.invoice_id),
    'difference_minor', case when t.invoice_id is not null
      then (public.session_fee_bill(t.invoice_id) ->> 'gross_minor')::bigint - public.session_fee_total(t.id) end,
    'accepted_difference_minor', t.accepted_difference_minor);
$function$;
revoke execute on function public.session_fee_statement_json(public.session_fee_statements) from public, anon, authenticated;

-- ── the rules ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1327
create or replace function public.session_fee_rule_json(r public.session_fee_rules)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('id', r.id, 'engagement_id', r.engagement_id, 'practitioner_id', e.practitioner_id,
           'service_id', r.service_id, 'service_name', (select s.name from public.services s where s.id = r.service_id),
           'basis', r.basis, 'amount_minor', r.amount_minor, 'share_points', r.share_points, 'currency', r.currency, 'valid_from', r.valid_from,
           'valid_until', r.valid_until,
           'used_until', (select max(l.day) from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
                           where l.rule_id = r.id and t.state = 'confirmed'))
    from public.session_practitioner_engagements e where e.id = r.engagement_id;
$function$;
revoke execute on function public.session_fee_rule_json(public.session_fee_rules) from public, anon, authenticated;

-- Sets what a teacher earns, as before: a rule by share has "share_points" in place of the amount.
-- restates 1327: 14 of 98 lines change
create or replace function public.session_fee_rule_save_v1(p_workspace_id uuid, p_request_id uuid, p_rule jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(v_me::text || coalesce(p_rule::text, ''));
  v_done jsonb;
  r public.session_fee_rules;
  o public.session_fee_rules;
  v_used date;
  v_kind text;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_rule', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  if p_rule ->> 'id' is not null then
    select * into o from public.session_fee_rules x where x.workspace_id = p_workspace_id and x.id = (p_rule ->> 'id')::uuid for update;
    if o.id is null then
      perform public.refuse('DKO18', '{"reason": "rule_unknown"}'::jsonb, 'no such rule of this business');
    end if;
    select max(l.day) into v_used from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
     where l.rule_id = o.id and t.state = 'confirmed';
  end if;
  if (p_rule ->> 'remove')::boolean and o.id is not null then
    if v_used is not null then
      perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
    end if;
    -- the lines of a proposal made with it are made again without it
    with gone as (delete from public.session_fee_lines l where l.workspace_id = p_workspace_id and l.rule_id = o.id returning l.statement_id)
    update public.session_fee_statements x set revision = x.revision + 1 where x.id in (select g.statement_id from gone g);
    delete from public.session_fee_rules x where x.id = o.id;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest,
      jsonb_build_object('id', o.id, 'removed', true));
  end if;
  r.engagement_id := (p_rule ->> 'engagement_id')::uuid;
  r.service_id := nullif(p_rule ->> 'service_id', '')::uuid;
  r.basis := p_rule ->> 'basis';
  -- read as a number only once it looks like one
  r.amount_minor := case when p_rule ->> 'amount_minor' ~ '^[0-9]{1,10}$' then (p_rule ->> 'amount_minor')::bigint end;
  if r.basis = 'share' then
    r.amount_minor := 0;
    r.share_points := case when p_rule ->> 'share_points' ~ '^[0-9]{1,5}$' then (p_rule ->> 'share_points')::int end;
  end if;
  r.valid_from := nullif(p_rule ->> 'valid_from', '')::date;
  r.valid_until := nullif(p_rule ->> 'valid_until', '')::date;
  if coalesce(r.basis, '') not in ('session', 'hour', 'share') then
    perform public.refuse('DKO18', '{"reason": "basis"}'::jsonb, 'a fee is per session, per hour or a share of what the class was worth');
  end if;
  if r.basis = 'share' and coalesce(r.share_points, -1) not between 0 and 10000 then
    perform public.refuse('DKO18', '{"reason": "share"}'::jsonb, 'a share is between nothing and the whole, in hundredths of a percent');
  end if;
  if coalesce(r.amount_minor, -1) not between 0 and 2147483647 then
    perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a fee is an amount of zero or more');
  end if;
  if r.valid_from is null or r.valid_until <= r.valid_from then
    perform public.refuse('DKO18', '{"reason": "dates"}'::jsonb, 'a rule starts on a day and ends after it');
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e
   where e.workspace_id = p_workspace_id and e.id = r.engagement_id;
  if v_kind is null then
    perform public.refuse('DKO18', '{"reason": "engagement_unknown"}'::jsonb, 'no such engagement of this business');
  end if;
  if v_kind not in ('contractor', 'supplied') then
    perform public.refuse('DKO18', '{"reason": "engagement_not_freelance"}'::jsonb, 'only a teacher engaged through a supplier earns a fee');
  end if;
  if r.service_id is not null and not (
       exists (select 1 from public.services s where s.workspace_id = p_workspace_id and s.id = r.service_id and s.offered_as is not null)
       and (not exists (select 1 from public.session_practitioner_engagement_services x where x.engagement_id = r.engagement_id)
            or exists (select 1 from public.session_practitioner_engagement_services x
                        where x.engagement_id = r.engagement_id and x.service_id = r.service_id))) then
    perform public.refuse('DKO18', '{"reason": "service_unknown"}'::jsonb, 'this engagement does not cover the service');
  end if;
  if v_used is not null and ((o.engagement_id, o.service_id, o.basis, o.amount_minor, o.share_points, o.valid_from)
                             is distinct from (r.engagement_id, r.service_id, r.basis, r.amount_minor, r.share_points, r.valid_from)
                             or r.valid_until <= v_used) then
    perform public.refuse('DKO18', jsonb_build_object('reason', 'rule_used', 'used_until', v_used), 'a confirmed statement was made with this rule');
  end if;
  if exists (select 1 from public.session_fee_rules x
              where x.engagement_id = r.engagement_id and x.service_id is not distinct from r.service_id
                and x.id is distinct from o.id
                and daterange(x.valid_from, x.valid_until, '[)') && daterange(r.valid_from, r.valid_until, '[)')) then
    perform public.refuse('DKO18', '{"reason": "rule_overlap"}'::jsonb, 'another rule is in force on these days');
  end if;
  if o.id is null then
    insert into public.session_fee_rules (workspace_id, engagement_id, service_id, basis, amount_minor, share_points, currency, valid_from, valid_until)
    values (p_workspace_id, r.engagement_id, r.service_id, r.basis, r.amount_minor, r.share_points,
            (select w.currency_code from public.workspaces w where w.id = p_workspace_id), r.valid_from, r.valid_until)
    returning * into o;
  else
    update public.session_fee_rules x
       set engagement_id = r.engagement_id, service_id = r.service_id, basis = r.basis, amount_minor = r.amount_minor, share_points = r.share_points,
           -- a changed amount is said in the business's currency of today; an ended rule keeps the one it paid in
           currency = case when v_used is null then (select w.currency_code from public.workspaces w where w.id = p_workspace_id) else x.currency end,
           valid_from = r.valid_from, valid_until = r.valid_until
     where x.id = o.id returning * into o;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest, public.session_fee_rule_json(o));
end;
$function$;
revoke execute on function public.session_fee_rule_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.session_fee_rule_save_v1(uuid, uuid, jsonb) to authenticated;

-- Writes a line a person decides on a proposed statement, as before. The correction of a session paid by share may carry the
-- "worth_minor" its amount was reckoned from: one that is no longer the worth of now is refused as changed.
-- restates 1327: 16 of 96 lines change
create or replace function public.session_fee_statement_line_v1(p_workspace_id uuid, p_statement_id uuid, p_revision int, p_request_id uuid, p_line jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $function$
declare
  v_me uuid := public.session_fee_actor(p_workspace_id);
  v_digest text := md5(concat_ws('|', v_me, p_statement_id, p_revision, p_line));
  v_done jsonb;
  t public.session_fee_statements;
  c public.session_fee_lines;
  v_label text := btrim(p_line ->> 'label');
  v_amount bigint;
  v_teacher uuid := nullif(p_line ->> 'practitioner_id', '')::uuid;
  v_teachers uuid[];
  v_worth bigint;
  v_replaced boolean;
begin
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'fee_line', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.session_fee_lock(p_workspace_id);
  t := public.session_fee_statement_hold(p_workspace_id, p_statement_id);
  if t.state <> 'proposed' then
    perform public.refuse('DKO18', '{"reason": "statement_confirmed"}'::jsonb, 'a confirmed statement is not changed');
  end if;
  if t.revision is distinct from p_revision then
    raise exception 'the statement changed since it was read' using errcode = 'DK409', detail = jsonb_build_object('revision', t.revision)::text;
  end if;
  if (p_line ->> 'remove')::boolean then
    delete from public.session_fee_lines l where l.statement_id = t.id and l.id = (p_line ->> 'id')::uuid and l.kind <> 'session';
    if not found then
      perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'no such adjustment or correction on this statement');
    end if;
  else
    if coalesce(char_length(v_label), 0) not between 1 and 120 then
      perform public.refuse('DKO18', '{"reason": "label"}'::jsonb, 'an adjustment and a correction say what they are for');
    end if;
    if p_line ->> 'kind' = 'correction' then
      v_amount := case when p_line ->> 'fee_minor' ~ '^[0-9]{1,9}$' then (p_line ->> 'fee_minor')::bigint end;
      if v_amount is null then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'a session is paid an amount of zero or more');
      end if;
      select l.* into c from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
       where l.workspace_id = p_workspace_id and l.id = (p_line ->> 'corrects_line_id')::uuid and l.kind = 'session'
         and x.state = 'confirmed' and x.supplier_id = t.supplier_id;
      if c.id is null then
        perform public.refuse('DKO18', '{"reason": "line_unknown"}'::jsonb, 'a correction names a confirmed session of this supplier');
      end if;
      if exists (select 1 from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
                  where l.corrects_line_id = c.id and x.state = 'proposed' and x.id <> t.id) then
        perform public.refuse('DKO18', '{"reason": "corrected_elsewhere"}'::jsonb, 'another proposed statement corrects this session');
      end if;
      if c.basis = 'share' then
        v_worth := public.session_fee_worth(c.session_id, t.currency);
        -- the amount was reckoned from a worth that is no longer the one of now
        if p_line ->> 'worth_minor' <> v_worth::text then
          raise exception 'the worth of the session changed since it was read' using errcode = 'DK409',
                detail = jsonb_build_object('revision', t.revision, 'reason', 'lines_changed')::text;
        end if;
      end if;
      -- what was confirmed for the session so far, its earlier corrections with it
      v_amount := v_amount - c.fee_minor - coalesce((
        select sum(l.fee_minor) from public.session_fee_lines l join public.session_fee_statements x on x.id = l.statement_id
         where l.corrects_line_id = c.id and x.state = 'confirmed'), 0);
      delete from public.session_fee_lines l where l.statement_id = t.id and l.corrects_line_id = c.id;
      v_replaced := found;
      -- a worth that is again what was paid for takes the correction off
      if v_amount = 0 and not (v_replaced and v_worth is not null) then
        perform public.refuse('DKO18', '{"reason": "nothing_to_correct"}'::jsonb, 'the session is already paid that amount');
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, session_id, practitioner_id, engagement_id, service_id,
        day, starts_at, minutes, fee_minor, label, corrects_line_id, worth_minor)
      select t.workspace_id, t.id, 'correction', c.session_id, c.practitioner_id, c.engagement_id, c.service_id,
        c.day, c.starts_at, c.minutes, v_amount, v_label, c.id, v_worth where v_amount <> 0;
    elsif p_line ->> 'kind' = 'adjustment' then
      v_amount := case when p_line ->> 'amount_minor' ~ '^-?[0-9]{1,9}$' then (p_line ->> 'amount_minor')::bigint end;
      if coalesce(v_amount, 0) = 0 then
        perform public.refuse('DKO18', '{"reason": "amount"}'::jsonb, 'an adjustment is an amount other than zero');
      end if;
      select array_agg(distinct e.practitioner_id) into v_teachers
        from public.session_practitioner_engagement_suppliers l join public.session_practitioner_engagements e on e.id = l.engagement_id
       where l.workspace_id = p_workspace_id and l.supplier_id = t.supplier_id;
      if v_teacher is not null and not v_teacher = any (v_teachers) then
        perform public.refuse('DKO18', '{"reason": "teacher_unknown"}'::jsonb, 'this supplier does not send that teacher');
      end if;
      -- with one teacher there is nobody else it can be about; with several, one about nobody is the supplier's alone
      if v_teacher is null and cardinality(v_teachers) = 1 then
        v_teacher := v_teachers[1];
      end if;
      insert into public.session_fee_lines (workspace_id, statement_id, kind, practitioner_id, fee_minor, label)
      values (t.workspace_id, t.id, 'adjustment', v_teacher, v_amount, v_label);
    else
      perform public.refuse('DKO18', '{"reason": "line_kind"}'::jsonb, 'a line written by hand is an adjustment or a correction');
    end if;
  end if;
  update public.session_fee_statements x set revision = x.revision + 1 where x.id = t.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_line', v_digest, public.session_fee_answer(t.id, 'done'));
end;
$function$;
revoke execute on function public.session_fee_statement_line_v1(uuid, uuid, int, uuid, jsonb) from public, anon;
grant execute on function public.session_fee_statement_line_v1(uuid, uuid, int, uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1371);
