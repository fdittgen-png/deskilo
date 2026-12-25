-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new key in the rows of the classes; an app of the last release does not read it)
--
-- The fee of a class, beside what the class was worth.
--
--   * What one teacher earns for one class is reckoned in one place, session_fee_reckoning. The statements read it, and so
--     does the fee of a class.
--   * The fee of a class is the sum over the teachers who give it: what a confirmed statement says, with its confirmed
--     corrections, else what is reckoned now. As long as the fee of one of them is not known, the class has none.
--   * kpi_session_rows_v1 says it once for each class, for whoever may read the fees. It is never taken off the worth.

-- ── what one teacher earns for one class ────────────────────────────────────────────────────────────────────────────
-- Whose statements a class given by a teacher under an engagement belongs to: the engagement's supplier; under no stated
-- engagement every supplier who sends the teacher, until a person says under which; nobody for an employee.
create function public.session_fee_suppliers(p_session_id uuid, p_practitioner_id uuid, p_engagement_id uuid)
returns uuid[] language sql stable security definer set search_path = public as $function$
  select case when e.kind in ('contractor', 'supplied')
              then array(select l.supplier_id from public.session_practitioner_engagement_suppliers l where l.engagement_id = e.id)
              when s.state <> 'cancelled' and coalesce(e.kind, 'unstated') = 'unstated'
              then array(select distinct os.supplier_id from public.session_practitioner_engagements o
                           join public.session_practitioner_engagement_suppliers os on os.engagement_id = o.id
                          where o.workspace_id = s.workspace_id and o.practitioner_id = p_practitioner_id)
              else '{}' end
    from public.sessions s
    left join public.session_practitioner_engagements e on e.workspace_id = s.workspace_id and e.id = p_engagement_id
   where s.id = p_session_id;
$function$;
comment on function public.session_fee_suppliers(uuid, uuid, uuid) is 'The suppliers whose statements a class given by a teacher belongs to.';
revoke execute on function public.session_fee_suppliers(uuid, uuid, uuid) from public, anon, authenticated;

-- What a teacher earns for a class in [p_currency], by the rule of its day. [settle] is null when the fee is known, else
-- says what is missing: the engagement, the closing of the attendance, the rule, or a part of the worth the fee is a share of.
create function public.session_fee_reckoning(p_session_id uuid, p_practitioner_id uuid, p_engagement_id uuid, p_currency text)
returns table (minutes int, rule_id uuid, basis text, rate_minor bigint, fee_minor bigint, settle text, share_points int, worth_minor bigint,
               worth_missing text[])
language sql stable security definer set search_path = public as $function$
  select p.minutes, r.id, r.basis, r.amount_minor,
         -- a session that did not take place earns nothing; an hour's rate is rounded once, on the line, half a unit up
         case when p.state = 'cancelled' then 0
              when r.basis = 'hour' then round(r.amount_minor::numeric * p.minutes / 60)::bigint
              when r.basis = 'share' then public.session_fee_share(v.worth_minor, r.share_points)
              else r.amount_minor end,
         case when p.state = 'cancelled' then null
              when not exists (select 1 from public.session_practitioner_engagement_suppliers l where l.engagement_id = p_engagement_id) then 'no_engagement'
              when p.state <> 'completed' then 'not_closed'
              when r.id is null then 'no_rule'
              -- somebody has still to pay, or the rest is on no invoice: the worth is not known yet
              when v.worth_missing && array['to_pay', 'not_invoiced'] then 'worth_open' end,
         r.share_points, v.worth_minor, v.worth_missing
    from (select s.id, s.workspace_id, s.service_id, s.state, round(extract(epoch from s.ends_at - s.starts_at) / 60)::int as minutes,
                 -- the day it starts on where the business is decides the rule
                 (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day
            from public.sessions s join public.workspaces w on w.id = s.workspace_id where s.id = p_session_id) p
    -- the rule for the service goes before the one for every service
    left join lateral (
      select f.* from public.session_fee_rules f
       where f.workspace_id = p.workspace_id and f.engagement_id = p_engagement_id and p.state <> 'cancelled'
         and (f.service_id is null or f.service_id = p.service_id) and f.currency = p_currency
         and daterange(f.valid_from, f.valid_until, '[)') @> p.day
       order by f.service_id nulls last limit 1) r on true
    -- the worth is read once, and for a rule by share alone
    cross join lateral (
      select case when r.basis = 'share' then public.session_fee_worth(p.id, p_currency) end as worth_minor,
             case when r.basis = 'share' then public.session_fee_worth_missing(p.id, p_currency) end as worth_missing
      offset 0) v;
$function$;
comment on function public.session_fee_reckoning(uuid, uuid, uuid, text) is 'What a teacher earns for a class by the rule of its day, or what is missing.';
revoke execute on function public.session_fee_reckoning(uuid, uuid, uuid, text) from public, anon, authenticated;

-- The sessions statement [p_statement] is about, one row for each teacher who gave one under a contract with its supplier:
-- those of the period, and those of a period already confirmed that were settled since. [settle] is null for a line, else
-- says what is missing, as session_fee_reckoning does.
-- restates 1373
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
    select v.* from given v
     where not exists (select 1 from public.session_fee_lines x join public.session_fee_statements t on t.id = x.statement_id
                        where x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher
                          and t.id <> p_statement.id and (t.state = 'confirmed' or not v.own_period))
       and not (p_statement.state = 'confirmed' and exists (select 1 from public.session_fee_lines x
                 where x.statement_id = p_statement.id and x.kind = 'session' and x.session_id = v.id and x.practitioner_id = v.teacher))
  )
  select p.id, p.teacher, p.under, p.service_id, p.day, p.starts_at, r.minutes,
         case when p.state = 'cancelled' then 'called_off' else 'held' end,
         b.booked, b.attended, b.no_shows, b.late_cancelled,
         r.rule_id, r.basis, r.rate_minor, r.fee_minor, r.settle, p.revision, r.share_points, r.worth_minor, r.worth_missing
    from paid p
    cross join lateral (
      select count(*) filter (where k.state in ('booked', 'held', 'attended', 'no_show'))::int as booked,
             count(*) filter (where k.state = 'attended')::int as attended,
             count(*) filter (where k.state = 'no_show')::int as no_shows,
             count(*) filter (where k.state = 'cancelled' and k.cancelled_late)::int as late_cancelled
        from public.session_bookings k where k.workspace_id = p.workspace_id and k.session_id = p.id) b
    cross join lateral public.session_fee_reckoning(p.id, p.teacher, p.under, p_statement.currency) r
   where p_statement.supplier_id = any (public.session_fee_suppliers(p.id, p.teacher, p.under));
$function$;
revoke execute on function public.session_fee_sessions(public.session_fee_statements) from public, anon, authenticated;

-- ── the fee of a class ──────────────────────────────────────────────────────────────────────────────────────────────
-- What the teachers of a class earn for it together, as {"amount_minor", "currency"}. Null when no teacher has an agreed fee,
-- when the fee of one of them is not known yet, and when they are paid in several currencies: no part stands for the whole.
create function public.session_fee_of_class(p_session_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  with parts as (
    select case when c.fee_minor is not null then c.fee_minor when r.settle is null then r.fee_minor end as fee_minor,
           coalesce(c.currency, r.currency) as currency
      from public.session_given_by(p_session_id) g
      -- what was confirmed for it, its confirmed corrections with it: a rule changed later changes nothing
      left join lateral (
        select l.fee_minor + coalesce((select sum(x.fee_minor) from public.session_fee_lines x join public.session_fee_statements y on y.id = x.statement_id
                                        where x.corrects_line_id = l.id and y.state = 'confirmed'), 0)::bigint as fee_minor, t.currency
          from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
         where l.kind = 'session' and l.session_id = p_session_id and l.practitioner_id = g.practitioner_id and t.state = 'confirmed') c on true
      -- else what is reckoned now, in the currency a statement proposed today is written in
      left join lateral (
        select k.fee_minor, k.settle, w.currency_code as currency
          from public.sessions s join public.workspaces w on w.id = s.workspace_id
          cross join lateral public.session_fee_reckoning(s.id, g.practitioner_id, g.engagement_id, w.currency_code) k
         where c.currency is null and s.id = p_session_id
           -- a session the timetable replaced was never called off: the one that took its place is there
           and not (s.state = 'cancelled' and s.state_reason is not distinct from 'entry_changed')
           and cardinality(public.session_fee_suppliers(s.id, g.practitioner_id, g.engagement_id)) > 0) r on true
     where c.currency is not null or r.currency is not null
  )
  select case when count(*) > 0 and bool_and(p.fee_minor is not null) and count(distinct p.currency) = 1
              then jsonb_build_object('amount_minor', sum(p.fee_minor)::bigint, 'currency', min(p.currency)) end
    from parts p;
$function$;
comment on function public.session_fee_of_class(uuid) is 'What the teachers of a class earn for it together, once it is known for all of them.';
revoke execute on function public.session_fee_of_class(uuid) from public, anon, authenticated;

-- Whether the caller may read the fees of [p_workspace_id]: what session_fee_actor asks for, answered without a refusal.
create function public.session_fee_readable(p_workspace_id uuid)
returns boolean language plpgsql stable security definer set search_path = public as $function$
begin
  perform public.session_fee_actor(p_workspace_id);
  return true;
exception when sqlstate 'DKN01' then
  return false;
end;
$function$;
comment on function public.session_fee_readable(uuid) is 'Whether the caller may read the fees of teachers, without a refusal.';
revoke execute on function public.session_fee_readable(uuid) from public, anon, authenticated;

-- ── the classes behind a figure ─────────────────────────────────────────────────────────────────────────────────────
-- In the order of time, page by page. No customer stands in it; a teacher only for who may read the people, and never one
-- who stands among the others. The fee of a class only for who may read the fees too, and never of a teacher left out.
-- restates 1367
create or replace function public.kpi_session_rows_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text default null,
  p_filter_value text default null, p_after_starts timestamptz default null, p_after_id uuid default null, p_limit int default 100)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_people boolean;
  v_fees boolean;
  v_rows jsonb;
  v_next jsonb;
begin
  perform public.require_session_figures(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if (p_after_starts is null) <> (p_after_id is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a page goes on after a start and an id');
  end if;
  if public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  v_people := coalesce(public.has_permission(p_workspace_id, 'viewPersonalData'), false);
  -- a fee may be a share of what the class was worth: where that is withheld, the fee is too
  v_fees := v_people and public.session_fee_readable(p_workspace_id)
            and not public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value);
  with page as (
    select s.*, row_number() over (order by s.starts_at, s.session_id) as n
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) s
     where p_after_starts is null or (s.starts_at, s.session_id) > (p_after_starts, p_after_id)
     order by s.starts_at, s.session_id limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.session_id, 'starts_at', p.starts_at, 'ends_at', p.ends_at,
           'service_id', p.service_id, 'service', coalesce(v.name, ''), 'room_id', p.room_id, 'room', coalesce(r.name, ''),
           'offered', p.offered, 'taken', p.taken, 'came', p.came, 'not_come', p.not_come, 'attendance_open', p.attendance_open,
           'late_cancellations', p.late_not_refilled, 'waiting', p.waiting)
           || case when v_people then jsonb_build_object(
                'teachers', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.display_name) order by o.n), '[]'::jsonb)
                               from unnest(p.teachers) with ordinality o(id, n)
                               join public.session_practitioners t on t.workspace_id = p_workspace_id and t.id = o.id
                              where t.id::text = any (p.teacher_keys)),
                'teachers_withheld', 'others' = any (p.teacher_keys)) else '{}'::jsonb end
           || case when v_fees and not 'others' = any (p.teacher_keys)
                then jsonb_strip_nulls(jsonb_build_object('fee', public.session_fee_of_class(p.session_id))) else '{}'::jsonb end
           order by p.n) filter (where p.n <= v_limit), '[]'::jsonb),
         case when count(*) > v_limit then
           (jsonb_agg(jsonb_build_object('starts_at', p.starts_at, 'id', p.session_id)) filter (where p.n = v_limit)) -> 0 end
    into v_rows, v_next
    from page p
    left join public.services v on v.workspace_id = p_workspace_id and v.id = p.service_id
    left join public.session_rooms r on r.workspace_id = p_workspace_id and r.id = p.room_id;
  return jsonb_build_object('rows', v_rows, 'next', v_next, 'withheld', false);
end
$function$;
revoke execute on function public.kpi_session_rows_v1(uuid, timestamptz, timestamptz, text, text, timestamptz, uuid, int) from public, anon;
grant execute on function public.kpi_session_rows_v1(uuid, timestamptz, timestamptz, text, text, timestamptz, uuid, int) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1386);
