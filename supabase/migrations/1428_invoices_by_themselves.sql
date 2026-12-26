-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The invoices and entries a business lets the app make by itself come on the day it chose, a night without a run is made up,
-- and what could not be made is kept with its reason.
--
-- One row per business says through which day its run has looked (billing_runs). billing_periods_due says, from that day, which
-- months are due: the coming month from its day on, and the month that has begun when its day lies after the day looked
-- through. So zero days before the month means the first of the month, and a night left out costs nobody an invoice. The day
-- moves on while issuing by itself is off: switching it on makes up nothing. It starts today for every business there is.
-- What a run could not make stands in billing_refusals, one row per customer, month and kind, until it is made or the time
-- for it is over. One customer never stops another, one business never stops another, in all four runs: subscriptions and use,
-- studio subscriptions, the hire of rooms, planned expenses. Two runs that collide leave the business to the next run.
-- The night run also got no invoice through at all: the statement of a month asked for a person who may read it, and at night
-- there is none. It may now read the figures of the business it works on.
-- An app of the last release calls the same functions with the same arguments and gets the same kind of answers.

-- ── 1. what a run remembers ─────────────────────────────────────────────────────────────────────────────────────────
create table public.billing_runs (
  workspace_id uuid primary key references public.workspaces (id) on delete cascade,
  -- the last day of the business through which its run has looked for months due
  looked_through date not null,
  -- the first day of the run in this business: the night issues no use of a month that ended before it
  started_on date not null,
  -- the days before the month in force at that run: moving them never makes a month fall between two runs
  advance_days integer not null check (advance_days between 0 and 28),
  -- null until the first run
  ran_at timestamptz,
  -- on that day, all runs of the day together
  issued integer not null default 0 check (issued >= 0),
  not_issued integer not null default 0 check (not_issued >= 0)
);
select public.ensure_system_columns('billing_runs');
select public.ensure_table_guards('public.billing_runs', array['issueInvoices']);
-- read through billing_run_overview_v1 alone
revoke all on table public.billing_runs from public, anon, authenticated;
comment on table public.billing_runs is
  'One row per business: the day through which the run that issues invoices by itself has looked, when it ran last, and how many invoices it issued and could not issue that day.';

create table public.billing_refusals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  -- null: the whole run of the business failed, not one customer
  member_id uuid references public.members (id) on delete cascade,
  kind text not null check (kind in ('invoice_run', 'subscription', 'usage', 'studio_subscription', 'room_hire', 'expense_schedule')),
  -- what is tried again: the customer, the studio subscription, the planned expense, or the business for a whole run
  subject_id uuid not null,
  period text not null check (period ~ '^[0-9]{4}-[0-9]{2}$'),
  code text not null,
  -- what is missing, word by word with commas, or the code of the error
  detail text not null default '' check (char_length(detail) <= 500),
  first_at timestamptz not null default clock_timestamp(),
  last_at timestamptz not null default clock_timestamp(),
  constraint billing_refusals_once unique (workspace_id, kind, subject_id, period)
);
create index billing_refusals_member on public.billing_refusals (member_id);
select public.ensure_system_columns('billing_refusals');
select public.ensure_table_guards('public.billing_refusals', array['issueInvoices']);
-- read through billing_run_overview_v1 alone: it leaves the planned expenses out for who may not see them
revoke all on table public.billing_refusals from public, anon, authenticated;
comment on table public.billing_refusals is
  'What a run could not make by itself, one row per customer, month and kind, with the code of the reason and the first and last time it was tried. The row goes when it is made, when its time is over, and with the person it is about.';

-- The days before the month on which a business has its subscriptions issued: 3 where it chose nothing, from 0 to 28.
create function public.billing_advance_days(p_rules jsonb)
returns integer language sql immutable set search_path = public as $function$
  select least(greatest(coalesce((p_rules ->> 'subscription_advance_days')::int, 3), 0), 28)
$function$;
revoke execute on function public.billing_advance_days(jsonb) from public, anon, authenticated;
comment on function public.billing_advance_days(jsonb) is
  'The days before the month on which a business has its subscription invoices issued, from 0 to 28.';

-- every business there is starts today: nothing is made up for the time before
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days)
select w.id, public.workspace_today(w.id), public.workspace_today(w.id), public.billing_advance_days(w.billing_rules)
  from public.workspaces w;

-- ── 2. which months are due ─────────────────────────────────────────────────────────────────────────────────────────
-- The months whose subscriptions are due on a day, without a clock of its own: the coming month from its day on, asked again
-- every day until it has begun, and the month that has begun when no run has looked through its day yet.
create function public.billing_periods_due(p_today date, p_advance_days integer, p_looked_through date)
returns setof text language sql immutable set search_path = public as $function$
  select to_char(m.first, 'YYYY-MM')
    from (values (date_trunc('month', p_today)::date),
                 ((date_trunc('month', p_today) + make_interval(months => 1))::date)) m(first)
   where case when m.first > p_today then p_today >= m.first - p_advance_days
              else m.first - p_advance_days > p_looked_through end
   order by m.first
$function$;
revoke execute on function public.billing_periods_due(date, integer, date) from public, anon, authenticated;
comment on function public.billing_periods_due(date, integer, date) is
  'The months whose subscriptions are due on a day, from the days before the month and the day through which the last run has looked.';

-- ── 3. the reasons ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether an error only says that two runs met: the work is left to the next run.
create function public.billing_run_collided(p_sqlstate text)
returns boolean language sql immutable set search_path = public as $function$
  select left(p_sqlstate, 2) = '40' or p_sqlstate = '55P03'
$function$;
revoke execute on function public.billing_run_collided(text) from public, anon, authenticated;
comment on function public.billing_run_collided(text) is
  'Whether an error says that two runs collided (class 40, or a lock not available), so that the work is left to the next run.';

-- The stable code of the reason and its detail, from the code and the detail of an error, never from its text. What the
-- business itself lacks comes first: until it is put right no customer gets an invoice.
create function public.billing_refusal_reason(p_sqlstate text, p_detail text, out code text, out detail text)
language plpgsql immutable set search_path = public as $function$
declare
  v_missing text[] := string_to_array(coalesce(p_detail, ''), ',');
begin
  if p_sqlstate = 'DKI01' then
    detail := left(coalesce(p_detail, ''), 500);
    code := case
      when 'approval_required' = any (v_missing) then 'approval_required'
      when 'invoice_feature_disabled' = any (v_missing) then 'issuing_closed'
      when exists (select 1 from unnest(v_missing) m where m like 'seller\_%') then 'business_details_missing'
      when exists (select 1 from unnest(v_missing) m where m like 'buyer\_%') then 'customer_details_missing'
      when 'vies_unverified' = any (v_missing) then 'vat_number_unverified'
      else 'invoice_details_missing' end;
  else
    code := case when p_sqlstate like 'DK%' then 'refused' else 'server_fault' end;
    detail := p_sqlstate;
  end if;
end;
$function$;
revoke execute on function public.billing_refusal_reason(text, text) from public, anon, authenticated;
comment on function public.billing_refusal_reason(text, text) is
  'The stable code and the detail of the reason why a run could not make something, from the code and the detail of the error.';

-- Keeps what a run could not make: a new row, or the row there is with its reason of now and the time of this try.
create function public.billing_refusal_keep(p_workspace_id uuid, p_member_id uuid, p_kind text, p_subject_id uuid,
                                            p_period text, p_sqlstate text, p_detail text)
returns void language plpgsql security definer set search_path = public as $function$
declare
  v_reason record;
begin
  select * into v_reason from public.billing_refusal_reason(p_sqlstate, p_detail);
  if v_reason.code = 'server_fault' then
    raise warning 'a run could not make % % of % (%)', p_kind, p_period, p_subject_id, p_sqlstate;
  end if;
  insert into public.billing_refusals as r (workspace_id, member_id, kind, subject_id, period, code, detail)
  values (p_workspace_id, p_member_id, p_kind, p_subject_id, p_period, v_reason.code, v_reason.detail)
  on conflict on constraint billing_refusals_once
  do update set code = excluded.code, detail = excluded.detail, member_id = excluded.member_id, last_at = clock_timestamp();
end;
$function$;
revoke execute on function public.billing_refusal_keep(uuid, uuid, text, uuid, text, text, text) from public, anon, authenticated;
comment on function public.billing_refusal_keep(uuid, uuid, text, uuid, text, text, text) is
  'Writes down what a run could not make for one customer, month and kind, with the reason and the time.';

-- Whether the month of this customer has what the run would issue. A subscription is issued at most once: an invoice of any
-- state ends it, voided too. The use of the month that is over is asked as by hand: a voided one may be issued again.
create function public.billing_month_done(p_member_id uuid, p_period text, p_kind text)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.invoices i
                  where i.member_id = p_member_id and i.period = p_period and i.kind in (p_kind, 'full')
                    and (p_kind = 'subscription' or i.voided_at is null))
$function$;
revoke execute on function public.billing_month_done(uuid, text, text) from public, anon, authenticated;
comment on function public.billing_month_done(uuid, text, text) is
  'Whether a month of a customer has its invoice of this kind, so that no run issues another.';

-- Whether a row still stands: what it names is not made yet, and its time is not over. The one rule for what is shown and for
-- what a run clears away.
create function public.billing_refusal_open(p_refusal public.billing_refusals)
returns boolean language sql stable security definer set search_path = public as $function$
  select case
    when p_refusal.member_id is null then true
    when p_refusal.kind = 'subscription' then
      p_refusal.period >= t.this_month and public.member_billable_in(p_refusal.member_id, p_refusal.period, 'subscription')
      and not public.billing_month_done(p_refusal.member_id, p_refusal.period, 'subscription')
    when p_refusal.kind = 'usage' then
      p_refusal.period >= t.last_month and public.member_billable_in(p_refusal.member_id, p_refusal.period, 'usage')
      and not public.billing_month_done(p_refusal.member_id, p_refusal.period, 'usage')
    when p_refusal.kind = 'studio_subscription' then
      p_refusal.period >= t.this_month
      and exists (select 1 from public.session_subscriptions s
                   where s.id = p_refusal.subject_id and (s.end_date is null or s.end_date >= to_date(p_refusal.period, 'YYYY-MM'))
                     and (s.state = 'active' or s.state_from > to_date(p_refusal.period, 'YYYY-MM')))
      and not exists (select 1 from public.session_subscription_periods p
                       where p.subscription_id = p_refusal.subject_id and p.period = p_refusal.period)
    when p_refusal.kind = 'room_hire' then
      exists (select 1 from public.session_room_hire_charges c
               where c.workspace_id = p_refusal.workspace_id and c.customer_member_id = p_refusal.subject_id
                 and c.invoice_id is null and c.held_reason is not null
                 and to_char(c.service_date, 'YYYY-MM') = p_refusal.period)
    else exists (select 1 from public.expense_schedules s
                  where s.id = p_refusal.subject_id and s.status = 'active' and s.next_due <= t.today
                    and to_char(s.next_due, 'YYYY-MM') = p_refusal.period)
    end
    from (select d.today, to_char(d.today, 'YYYY-MM') as this_month,
                 to_char(date_trunc('month', d.today) - make_interval(months => 1), 'YYYY-MM') as last_month
            from (select public.workspace_today(p_refusal.workspace_id) as today) d) t
$function$;
revoke execute on function public.billing_refusal_open(public.billing_refusals) from public, anon, authenticated;
comment on function public.billing_refusal_open(public.billing_refusals) is
  'Whether what a run could not make is still missing and still tried.';

-- Clears the rows of one kind that no longer stand.
create function public.billing_refusals_clear(p_workspace_id uuid, p_kind text)
returns void language sql security definer set search_path = public as $function$
  delete from public.billing_refusals r
   where r.workspace_id = p_workspace_id and r.kind = p_kind and not public.billing_refusal_open(r)
$function$;
revoke execute on function public.billing_refusals_clear(uuid, text) from public, anon, authenticated;
comment on function public.billing_refusals_clear(uuid, text) is
  'Deletes the rows of one kind whose invoice or entry was made since, or whose time is over.';

-- Writes down that the whole run of a business failed; a collision is only left to the next run.
create function public.billing_run_failed(p_workspace_id uuid, p_kind text, p_sqlstate text)
returns void language plpgsql security definer set search_path = public as $function$
begin
  if public.billing_run_collided(p_sqlstate) then
    raise warning 'the run % of the business % met another one and is left to the next (%)', p_kind, p_workspace_id, p_sqlstate;
    return;
  end if;
  perform public.billing_refusal_keep(p_workspace_id, null, p_kind, p_workspace_id,
                                      to_char(now() at time zone 'UTC', 'YYYY-MM'), p_sqlstate, null);
end;
$function$;
revoke execute on function public.billing_run_failed(uuid, text, text) from public, anon, authenticated;
comment on function public.billing_run_failed(uuid, text, text) is
  'Keeps the reason why the whole run of a business failed; a collision of two runs is no failure.';

-- A run that went through takes back what an earlier one of the same kind wrote down for the whole business.
create function public.billing_run_went_through(p_workspace_id uuid, p_kind text)
returns void language sql security definer set search_path = public as $function$
  delete from public.billing_refusals r where r.workspace_id = p_workspace_id and r.kind = p_kind and r.member_id is null
$function$;
revoke execute on function public.billing_run_went_through(uuid, text) from public, anon, authenticated;
comment on function public.billing_run_went_through(uuid, text) is
  'Deletes the note that the whole run of a business failed, once it went through.';

-- What a run could not make for a person goes when that person leaves or erases their membership.
create function public.billing_refusals_leave_with_member()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  delete from public.billing_refusals r where r.member_id = new.id;
  return new;
end;
$function$;
revoke execute on function public.billing_refusals_leave_with_member() from public, anon, authenticated;
comment on function public.billing_refusals_leave_with_member() is
  'Deletes the rows about a person who leaves the business or erases their membership.';
create trigger billing_refusals_leave_with_member after update of status on public.members
  for each row when (new.status = 'exited' and old.status is distinct from 'exited')
  execute function public.billing_refusals_leave_with_member();

-- ── 4. the run of one business ──────────────────────────────────────────────────────────────────────────────────────
-- Whether a customer was there on this day: who joined, was approved or came back later was not.
create function public.billing_member_there_on(p_member_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
                  where m.id = p_member_id
                    and (m.joined_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date <= p_day)
     and not exists (select 1 from public.member_term_changes c
                      where c.member_id = p_member_id and c.kind = 'status' and c.state = 'applied'
                        and c.from_status in ('pending', 'exited') and c.to_status = 'active' and c.due_on > p_day)
$function$;
revoke execute on function public.billing_member_there_on(uuid, date) from public, anon, authenticated;
comment on function public.billing_member_there_on(uuid, date) is
  'Whether a customer was a member of the business on a day: not who joined, was approved or came back after it.';

-- Issues one invoice of the run and answers whether it did. What is expected is asked before: an invoice there is, a month
-- without anything to pay. Every other refusal is kept with its reason and stops nobody else.
create function public.billing_invoice_try(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text, p_allow_zero boolean)
returns boolean language plpgsql security definer set search_path = public as $function$
declare
  v_state text;
  v_detail text;
begin
  if public.billing_month_done(p_member_id, p_period, p_kind)
     or not public.member_billable_in(p_member_id, p_period, p_kind) then
    return false;
  end if;
  if not p_allow_zero and jsonb_array_length(public.invoice_lines_for(p_member_id, p_period, p_kind)) = 0 then
    delete from public.billing_refusals r
     where r.workspace_id = p_workspace_id and r.kind = p_kind and r.subject_id = p_member_id and r.period = p_period;
    return false;
  end if;
  perform public.create_invoice(p_workspace_id, p_member_id, p_period, null, false, p_kind, p_allow_zero);
  return true;
exception when others then
  if public.billing_run_collided(sqlstate) then raise; end if;
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  perform public.billing_refusal_keep(p_workspace_id, p_member_id, p_kind, p_member_id, p_period, v_state, v_detail);
  return false;
end;
$function$;
revoke execute on function public.billing_invoice_try(uuid, uuid, text, text, boolean) from public, anon, authenticated;
comment on function public.billing_invoice_try(uuid, uuid, text, text, boolean) is
  'Issues one invoice of the run, or keeps the reason why it could not be issued; answers whether it was issued.';

-- The run of one business: its subscriptions for the months due, the use of the month that is over, its studio subscriptions.
-- It takes the lock every invoice of the business takes first, so a second run waits here and then finds the invoices.
create function public.billing_business_run(p_workspace_id uuid)
returns integer language plpgsql security definer set search_path = public as $function$
declare
  v_ws public.workspaces;
  v_run public.billing_runs;
  v_member record;
  v_period text;
  v_rules jsonb;
  v_today date;
  v_first date;
  v_this text;
  v_last text;
  v_advance int;
  v_looked date;
  v_started date;
  v_due text[];
  v_subscriptions boolean;
  v_usage boolean;
  v_n int := 0;
begin
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  -- the changes due today are in force before anything is invoiced
  perform public.apply_due_member_term_changes(p_workspace_id);
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  if v_ws.id is null then return 0; end if;
  -- the night run has no person: it may read the figures of this business, and of no other, until it is done with it
  if auth.uid() is null then
    perform set_config('deskilo.billing_run', p_workspace_id::text, true);
  end if;
  select * into v_run from public.billing_runs r where r.workspace_id = p_workspace_id;
  v_rules := coalesce(v_ws.billing_rules, '{}'::jsonb);
  v_today := public.workspace_today(p_workspace_id);
  v_first := date_trunc('month', v_today)::date;
  v_this := to_char(v_first, 'YYYY-MM');
  v_last := to_char(v_first - 1, 'YYYY-MM');
  v_advance := public.billing_advance_days(v_rules);
  -- a business created since has no row yet: its own first day is where it starts
  v_looked := coalesce(v_run.looked_through,
                       (v_ws.created_at at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC'))::date);
  v_started := coalesce(v_run.started_on, v_looked);
  -- with the days in force now and with those of the last run: a month whose day moved into the past is not lost
  v_due := array(select public.billing_periods_due(v_today, v_advance, v_looked)
                 union
                 select public.billing_periods_due(v_today, least(v_advance, v_run.advance_days), v_looked)
                 order by 1);
  v_subscriptions := public.feature_effective_in(v_ws.feature_flags, 'invoicing')
                 and public.feature_effective_in(v_ws.feature_flags, 'subscriptionInvoices')
                 and coalesce((v_rules ->> 'subscription_auto')::boolean, true)
                 and public.invoice_issuing_enabled(p_workspace_id, 'subscription');
  v_usage := public.feature_effective_in(v_ws.feature_flags, 'invoicing')
         and public.feature_effective_in(v_ws.feature_flags, 'usageInvoices')
         and coalesce((v_rules ->> 'usage_auto')::boolean, true)
         and public.invoice_issuing_enabled(p_workspace_id, 'usage')
         -- a month that ended before the business started is issued only when somebody who issues invoices starts the run
         and (auth.uid() is not null or v_first > v_started);

  if v_subscriptions or v_usage then
    for v_member in
      select m.id, m.status from public.members m
       where m.workspace_id = p_workspace_id and m.status in ('active', 'paused') and not m.is_kiosk
       order by m.id
    loop
      if v_subscriptions then
        for v_period in
          select p from unnest(v_due) p where p > v_this or public.billing_member_there_on(v_member.id, v_first)
          union
          -- refused earlier this month: tried again while the month lasts
          select r.period from public.billing_refusals r
           where r.workspace_id = p_workspace_id and r.kind = 'subscription' and r.subject_id = v_member.id
             and r.period = v_this and public.billing_member_there_on(v_member.id, v_first)
          union
          -- resumed from a pause on the first of this month, or in the days before it on which the month was issued
          select v_this
           where exists (select 1 from public.member_term_changes c
                          where c.member_id = v_member.id and c.kind = 'status' and c.state = 'applied'
                            and c.from_status = 'paused' and c.to_status = 'active'
                            and c.due_on >= v_first - v_advance and c.due_on <= v_first)
          order by 1
        loop
          if public.billing_invoice_try(p_workspace_id, v_member.id, v_period, 'subscription', false) then
            v_n := v_n + 1;
          end if;
        end loop;
      end if;
      -- the use of the month that is over, so the figures can no longer move
      if v_usage and public.billing_invoice_try(p_workspace_id, v_member.id, v_last, 'usage',
           coalesce((v_rules ->> 'usage_when_zero')::boolean, false) and v_member.status = 'active') then
        v_n := v_n + 1;
      end if;
    end loop;
  end if;
  perform public.billing_refusals_clear(p_workspace_id, 'subscription');
  perform public.billing_refusals_clear(p_workspace_id, 'usage');

  -- a studio whose subscriptions fail as a whole keeps the invoices issued above
  begin
    v_n := v_n + public.session_subscriptions_bill_due(p_workspace_id);
    perform public.billing_run_went_through(p_workspace_id, 'studio_subscription');
  exception when others then
    if public.billing_run_collided(sqlstate) then raise; end if;
    perform public.billing_run_failed(p_workspace_id, 'studio_subscription', sqlstate);
  end;

  insert into public.billing_runs as r (workspace_id, looked_through, started_on, advance_days, ran_at, issued, not_issued)
  values (p_workspace_id, greatest(v_looked, v_today), v_started, v_advance, clock_timestamp(), v_n,
          (select count(*) from public.billing_refusals f
            where f.workspace_id = p_workspace_id and f.member_id is not null
              and f.kind in ('subscription', 'usage', 'studio_subscription')))
  on conflict (workspace_id) do update
    set looked_through = excluded.looked_through, advance_days = excluded.advance_days, ran_at = excluded.ran_at,
        issued = excluded.issued + case when r.ran_at is not null and r.looked_through = excluded.looked_through then r.issued else 0 end,
        not_issued = excluded.not_issued;
  perform set_config('deskilo.billing_run', '', true);
  return v_n;
end;
$function$;
revoke execute on function public.billing_business_run(uuid) from public, anon, authenticated;
comment on function public.billing_business_run(uuid) is
  'The run of one business: issues what is due and not issued yet, keeps what could not be issued, and moves the day looked through.';

-- Who reads the figures of a customer: the customer, and whoever sees the finances or issues the invoices. And the night run,
-- which has no person: without this every invoice of the night was refused, because the month's statement asks this function.
-- It is let in only while it works on that one business (deskilo.billing_run, set by billing_business_run alone).
-- restates 0131
create or replace function public.may_view_member_finances(p_member_id uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select exists (
    select 1 from public.members m
     where m.id = p_member_id
       and (m.user_id = auth.uid()
            or public.has_permission(m.workspace_id, 'viewFinances')
            or public.has_permission(m.workspace_id, 'issueInvoices')
            or (auth.uid() is null and current_setting('deskilo.billing_run', true) = m.workspace_id::text))
  );
$function$;
revoke execute on function public.may_view_member_finances(uuid) from public, anon;

-- ── 5. the four runs ────────────────────────────────────────────────────────────────────────────────────────────────
-- The night run over every business, or the run of one for whoever issues its invoices. Answers how many invoices it issued.
-- restates 0142
create or replace function public.sweep_billing_invoices(p_workspace_id uuid default null::uuid)
returns integer language plpgsql security definer set search_path to 'public' as $function$
declare
  v_ws uuid;
  v_total int := 0;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then
      raise exception 'workspace required' using errcode = 'DKX13', detail = 'request';
    end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;
  -- every business, also one that issues nothing by itself: its day moves on; in the order of their ids, as every run locks them
  for v_ws in
    select w.id from public.workspaces w where p_workspace_id is null or w.id = p_workspace_id order by w.id
  loop
    begin
      v_total := v_total + public.billing_business_run(v_ws);
      perform public.billing_run_went_through(v_ws, 'invoice_run');
    exception when others then
      -- nothing of this business stays, its day neither: the next run makes it up
      perform public.billing_run_failed(v_ws, 'invoice_run', sqlstate);
    end;
  end loop;
  return v_total;
end;
$function$;
revoke execute on function public.sweep_billing_invoices(uuid) from public, anon;
comment on function public.sweep_billing_invoices(uuid) is
  'Issues what is due by itself, for every business at night or for one business asked by whoever issues its invoices; answers how many invoices it issued.';

-- The studio subscriptions of one business, each month of each on its own.
-- restates 1079
CREATE OR REPLACE FUNCTION public.session_subscriptions_bill_due(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date;
  v_next date;
  v_advance int;
  s public.session_subscriptions;
  v_period date;
  v_count int := 0;
  v_state text;
  v_detail text;
begin
  if auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'the subscriptions are billed by whoever issues invoices');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return 0;
  end if;
  -- nothing can be issued while the business has closed issuing: that is a choice, not a refusal to keep
  if not public.invoice_issuing_enabled(p_workspace_id, 'full') then
    return 0;
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  v_today := public.workspace_today(p_workspace_id);
  v_next := date_trunc('month', v_today + make_interval(months => 1))::date;
  v_advance := least(greatest(coalesce((select (w.billing_rules ->> 'subscription_advance_days')::int
                                           from public.workspaces w where w.id = p_workspace_id), 3), 0), 28);
  for s in select * from public.session_subscriptions x where x.workspace_id = p_workspace_id and x.start_date <= v_next
            order by x.id for update loop
    for v_period in select unnest(array[date_trunc('month', v_today)::date] ||
                                  case when v_today >= v_next - v_advance then array[v_next] else '{}'::date[] end) loop
      continue when (v_period + make_interval(months => 1))::date - 1 < s.start_date;
      continue when s.end_date is not null and v_period > s.end_date;
      continue when s.state <> 'active' and s.state_from <= v_period;
      -- each month of each subscription on its own: one that cannot be billed stops no other
      begin
        if public.session_subscription_bill(s, to_char(v_period, 'YYYY-MM')) then
          v_count := v_count + 1;
        end if;
      exception when others then
        if public.billing_run_collided(sqlstate) then raise; end if;
        get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
        perform public.billing_refusal_keep(p_workspace_id, s.member_id, 'studio_subscription', s.id,
                                            to_char(v_period, 'YYYY-MM'), v_state, v_detail);
      end;
    end loop;
  end loop;
  perform public.billing_refusals_clear(p_workspace_id, 'studio_subscription');
  return v_count;
end;
$function$;
revoke execute on function public.session_subscriptions_bill_due(uuid) from public, anon;

-- The hire of rooms of one business; the reason stands at the charge, as before, and in the list of what was not issued.
-- restates 1286
CREATE OR REPLACE FUNCTION public.session_room_hire_bill_due(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_each boolean;
  v_month date;
  v_group record;
  v_invoice uuid;
  v_detail text;
  v_state text;
  v_reason record;
  v_count int := 0;
begin
  if public.mcp_is_delegated() or (auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'the hire of rooms is invoiced by whoever issues invoices');
  end if;
  if not public.session_room_hire_on(p_workspace_id) then
    return 0;
  end if;
  -- the lock every invoice of the business takes, first: a second run waits here and then finds the charges invoiced
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform public.session_room_hire_charge_due(p_workspace_id);
  perform public.session_room_hire_charges_ready(p_workspace_id);
  v_each := public.setting_value(p_workspace_id, 'sessions.room_hire_invoicing') #>> '{}' = 'reservation';
  v_month := date_trunc('month', public.workspace_today(p_workspace_id))::date;
  for v_group in
    select o.customer_member_id as customer, array_agg(o.id) as charges, to_char(min(o.service_date), 'YYYY-MM') as period
      from (select c.id, c.customer_member_id, c.service_date, case when v_each then c.id::text else to_char(c.service_date, 'YYYY-MM') end as key,
                   (row_number() over (partition by c.customer_member_id, date_trunc('month', c.service_date)
                                       order by c.service_date, c.description, c.id) - 1) / 100 as part
              from public.session_room_hire_charges c join public.workspaces w on w.id = c.workspace_id
             where c.workspace_id = p_workspace_id and c.invoice_id is null and (v_each or c.service_date < v_month)
               and c.customer_member_id is not null and c.currency = w.currency_code
               and coalesce(c.service_id, public.session_room_hire_service(c.workspace_id)) is not null) o
     group by o.customer_member_id, o.key, o.part
     order by o.key, o.customer_member_id, o.part
  loop
    begin
      v_invoice := public.standalone_invoice_issue_core(p_workspace_id,
        public.session_room_hire_issuer(p_workspace_id, v_group.customer),
        public.session_room_hire_draft(p_workspace_id, v_group.customer, v_group.charges));
      update public.session_room_hire_charges c set invoice_id = v_invoice, held_reason = null where c.id = any (v_group.charges);
      v_count := v_count + 1;
    -- one customer whose invoice lacks something holds up nobody else; the reason is kept and the next run tries again
    exception when others then
      if public.billing_run_collided(sqlstate) then raise; end if;
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
      select * into v_reason from public.billing_refusal_reason(v_state, v_detail);
      update public.session_room_hire_charges c
         set held_reason = left(case when v_state = 'DKI01' then coalesce(nullif(v_detail, ''), 'DKI01') else v_reason.code end, 500)
       where c.id = any (v_group.charges);
      perform public.billing_refusal_keep(p_workspace_id, v_group.customer, 'room_hire', v_group.customer, v_group.period,
                                          v_state, v_detail);
    end;
  end loop;
  perform public.billing_refusals_clear(p_workspace_id, 'room_hire');
  return v_count;
end;
$function$;
revoke execute on function public.session_room_hire_bill_due(uuid) from public, anon;

-- The hourly run over the businesses that hire rooms out.
-- restates 1286
CREATE OR REPLACE FUNCTION public.session_room_hire_bill_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_count int := 0;
begin
  for v_ws in select w.id from public.workspaces w
               where exists (select 1 from public.session_room_hires h where h.workspace_id = w.id)
               order by w.id loop
    -- each business on its own: one that fails is written down and stops no other
    begin
      v_count := v_count + public.session_room_hire_bill_due(v_ws);
      perform public.billing_run_went_through(v_ws, 'room_hire');
    exception when others then
      perform public.billing_run_failed(v_ws, 'room_hire', sqlstate);
    end;
  end loop;
  return v_count;
end;
$function$;
revoke execute on function public.session_room_hire_bill_tick() from public, anon, authenticated;

-- The planned expenses that are due, each on its own.
-- restates 1365
CREATE OR REPLACE FUNCTION public.sweep_expense_schedules(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_s record;
  v_n int;
  v_total int := 0;
  v_state text;
  v_detail text;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then raise exception 'workspace required' using errcode = 'DKX13', detail = 'request'; end if;
    if not exists (select 1 from public.members m
                    where m.workspace_id = p_workspace_id
                      and m.user_id = auth.uid() and m.status = 'active') then
      raise exception 'not an active member' using errcode = 'DKN01';
    end if;
  end if;

  for v_ws in
    select w.id from public.workspaces w
     where (p_workspace_id is null or w.id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'scheduledExpenses')
       and exists (select 1 from public.expense_schedules s where s.workspace_id = w.id)
     order by w.id
  loop
    -- each business on its own, and in it each schedule
    begin
      v_n := 0;
      for v_s in
        select s.id, s.member_id, s.next_due, public.workspace_today(s.workspace_id) as today from public.expense_schedules s
         where s.workspace_id = v_ws and s.status = 'active' and s.next_due <= public.workspace_today(s.workspace_id)
         order by s.id
      loop
        begin
          v_n := v_n + public.expense_schedule_run(v_s.id, v_s.today);
        exception when others then
          if public.billing_run_collided(sqlstate) then raise; end if;
          get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
          perform public.billing_refusal_keep(v_ws, v_s.member_id, 'expense_schedule', v_s.id,
                                              to_char(v_s.next_due, 'YYYY-MM'), v_state, v_detail);
        end;
      end loop;
      perform public.billing_refusals_clear(v_ws, 'expense_schedule');
      perform public.billing_run_went_through(v_ws, 'expense_schedule');
      v_total := v_total + v_n;
    exception when others then
      perform public.billing_run_failed(v_ws, 'expense_schedule', sqlstate);
    end;
  end loop;
  return v_total;
end;
$function$;
revoke execute on function public.sweep_expense_schedules(uuid) from public, anon;

-- ── 6. what whoever issues invoices reads ───────────────────────────────────────────────────────────────────────────
-- The name a document gives a customer, or their number where no name is known.
create function public.billing_customer_name(p_member_id uuid)
returns text language sql stable security definer set search_path = public as $function$
  select coalesce(nullif(public.profile_full_name(pr), ''), nullif(pr.display_name, ''), m.member_number, '')
    from public.members m,
         lateral jsonb_populate_record(null::public.profiles,
           coalesce(public.billing_party_buyer(m.workspace_id, m.id),
                    (select to_jsonb(p) from public.profiles p where p.id = m.user_id),
                    (select mi.identity from public.managed_identities mi where mi.member_id = m.id), '{}'::jsonb)) pr
   where m.id = p_member_id
$function$;
revoke execute on function public.billing_customer_name(uuid) from public, anon, authenticated;
comment on function public.billing_customer_name(uuid) is
  'The name an invoice gives a customer, or their number where no name is known.';

-- The last run of a business and everything its runs could not make, for whoever issues its invoices.
create function public.billing_run_overview_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_rows jsonb;
begin
  if public.mcp_is_delegated() or not coalesce(public.has_permission(p_workspace_id, 'issueInvoices'), false) then
    perform public.refuse('DKN01', null, 'what was not issued is read by whoever issues invoices');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'member_id', r.member_id, 'name', public.billing_customer_name(r.member_id), 'kind', r.kind, 'subject_id', r.subject_id,
           'period', r.period, 'code', r.code, 'detail', to_jsonb(array_remove(string_to_array(r.detail, ','), '')),
           'first_at', r.first_at, 'last_at', r.last_at)
           order by r.period, r.first_at, r.id), '[]'::jsonb)
    into v_rows
    from public.billing_refusals r
   where r.workspace_id = p_workspace_id and public.billing_refusal_open(r);
  return jsonb_build_object(
    'last_run', (select jsonb_build_object('looked_through', b.looked_through, 'ran_at', b.ran_at, 'issued', b.issued,
                                           'not_issued', b.not_issued)
                   from public.billing_runs b where b.workspace_id = p_workspace_id and b.ran_at is not null),
    'not_issued', jsonb_path_query_array(v_rows, '$[*] ? (@.member_id != null && @.kind != "expense_schedule")'),
    -- a planned expense is read by whoever reads the expenses
    'expenses', case when public.has_permission(p_workspace_id, 'approveExpenses')
                       or public.has_permission(p_workspace_id, 'viewFinances')
                     then jsonb_path_query_array(v_rows, '$[*] ? (@.member_id != null && @.kind == "expense_schedule")')
                     else '[]'::jsonb end,
    'failed_runs', jsonb_path_query_array(v_rows, '$[*] ? (@.member_id == null)'));
end;
$function$;
revoke execute on function public.billing_run_overview_v1(uuid) from public, anon;
grant execute on function public.billing_run_overview_v1(uuid) to authenticated;
comment on function public.billing_run_overview_v1(uuid) is
  'The last run of a business and what its runs could not make, with the reason, for whoever issues its invoices.';

-- ── 7. a person's own export carries what could not be issued to them ─────────────────────────────────────────────────
-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('invoices_not_issued', 'billing_refusals', 'member_id', 'member');
-- END PERSONAL EXPORT ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1428);
