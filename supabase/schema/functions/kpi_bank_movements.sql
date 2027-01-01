-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_bank_movements(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_accounts jsonb; v_months jsonb; v_partial boolean; v_currencies jsonb;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  if not public.kpi_readable(p_workspace_id, 'cash.bank_inflows') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'you may not read the bank figures');
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + make_interval(months => 23) then
    perform public.refuse('DKB02', '{"reason": "months"}'::jsonb,
      'the months must be YYYY-MM, from <= to, at most 24 months');
  end if;

  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date - 1;

  with cover as (
    select s.account, s.currency, min(s.period_from) as first_day, max(s.period_to) as last_day,
           bool_or(s.period_to >= v_start and s.period_from <= v_cut) as touches
      from public.bank_statements s
     where s.workspace_id = p_workspace_id
     group by 1, 2
  ), covered as (
    -- every day of the months lies in a statement of the account
    select c.*, not exists (
             select 1 from generate_series(v_start, v_cut, make_interval(days => 1)) d(day)
              where not exists (select 1 from public.bank_statements s
                                 where s.workspace_id = p_workspace_id and s.account = c.account
                                   and s.currency = c.currency
                                   and d.day::date between s.period_from and s.period_to)) as covers
      from cover c
  ), owned as materialized (
    -- the own money that stands on a movement
    select e.line_id, sum(e.amount_cents)::bigint as cents
      from public.bank_line_entries e
     where e.workspace_id = p_workspace_id and e.direction = 'own' and e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
     group by e.line_id
  ), lines as (
    select l.account, l.currency, to_char(l.booking_date, 'YYYY-MM') as month, l.amount_cents::bigint as amount,
           x.status,
           exists (select 1 from public.bank_line_closures c
                    where c.id = l.closure_id and c.ending = 'set_aside' and c.kind = 'own_transfer') as own_transfer,
           least(x.left_cents, abs(l.amount_cents)) as left_cents,
           least(coalesce(o.cents, 0), abs(l.amount_cents)) as own_cents
      from public.bank_lines_standing(p_workspace_id, v_start, v_cut) x
      join public.bank_statement_lines l on l.id = x.line_id
      left join owned o on o.line_id = l.id
  ), per_month as (
    select x.account, x.currency, x.month,
           coalesce(sum(x.amount - x.own_cents) filter (where x.amount > 0), 0) as in_c,
           coalesce(-sum(x.amount + x.own_cents) filter (where x.amount < 0), 0) as out_c,
           coalesce(sum(x.own_cents) filter (where x.amount > 0), 0) as om_in,
           coalesce(sum(x.own_cents) filter (where x.amount < 0), 0) as om_out,
           coalesce(sum(x.left_cents) filter (where x.amount > 0 and x.status in ('open', 'review', 'recorded', 'pending')), 0) as un_in,
           coalesce(sum(x.left_cents) filter (where x.amount < 0 and x.status in ('open', 'review')), 0) as un_out,
           coalesce(sum(x.amount - x.left_cents - x.own_cents) filter (where x.amount > 0 and x.status = 'recorded'), 0) as rec_in,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside'), 0) as sa_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside'), 0) as sa_out,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside' and x.own_transfer), 0) as own_out,
           count(*) as n
      from lines x
     where x.status <> 'duplicate'
     group by 1, 2, 3
  ), per_account as (
    select m.account, m.currency, sum(m.in_c) as in_c, sum(m.out_c) as out_c, sum(m.un_in) as un_in,
           sum(m.un_out) as un_out, sum(m.rec_in) as rec_in, sum(m.sa_in) as sa_in, sum(m.sa_out) as sa_out,
           sum(m.own_in) as own_in, sum(m.own_out) as own_out, sum(m.om_in) as om_in, sum(m.om_out) as om_out,
           sum(m.n) as n
      from per_month m
     group by 1, 2
  ), accounts as (
    select coalesce(c.account, a.account) as account, coalesce(c.currency, a.currency) as currency,
           c.first_day, c.last_day, coalesce(c.covers, false) as covers,
           coalesce(a.in_c, 0) as in_c, coalesce(a.out_c, 0) as out_c, coalesce(a.un_in, 0) as un_in,
           coalesce(a.un_out, 0) as un_out, coalesce(a.rec_in, 0) as rec_in, coalesce(a.sa_in, 0) as sa_in,
           coalesce(a.sa_out, 0) as sa_out, coalesce(a.n, 0) as n,
           coalesce(a.own_in, 0) as own_in, coalesce(a.own_out, 0) as own_out,
           coalesce(a.om_in, 0) as om_in, coalesce(a.om_out, 0) as om_out
      from covered c
      full join per_account a on a.account = c.account and a.currency = c.currency
     -- an account none of whose statements reaches into the months is not part of the answer
     where coalesce(c.touches, false) or a.account is not null
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'account', a.account, 'currency', a.currency, 'first_day', a.first_day, 'last_day', a.last_day,
           'covers_period', a.covers,
           'in_minor', a.in_c::text, 'out_minor', a.out_c::text,
           'unexplained_in_minor', a.un_in::text, 'unexplained_out_minor', a.un_out::text,
           'recorded_in_minor', a.rec_in::text,
           'set_aside_in_minor', a.sa_in::text, 'set_aside_out_minor', a.sa_out::text,
           'own_transfer_in_minor', a.own_in::text, 'own_transfer_out_minor', a.own_out::text,
           'own_money_in_minor', a.om_in::text, 'own_money_out_minor', a.om_out::text,
           'lines', a.n) order by a.account, a.currency), '[]'::jsonb),
         coalesce(bool_or(not a.covers), false),
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'month', m.month, 'account', m.account, 'currency', m.currency,
                   'in_minor', m.in_c::text, 'out_minor', m.out_c::text,
                   'unexplained_in_minor', m.un_in::text, 'unexplained_out_minor', m.un_out::text,
                   'recorded_in_minor', m.rec_in::text,
                   'set_aside_in_minor', m.sa_in::text, 'set_aside_out_minor', m.sa_out::text,
                   'lines', m.n) order by m.month, m.account, m.currency), '[]'::jsonb)
            from per_month m),
         -- One sum per currency. Several accounts leave out what only moved between them, on both sides; one account
         -- alone keeps every line it has.
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'currency', s.currency, 'accounts', s.accounts, 'covers_period', s.covers,
                   'own_transfers_left_out', s.accounts > 1,
                   'in_minor', (s.in_c - case when s.accounts > 1 then s.own_in else 0 end)::text,
                   'out_minor', (s.out_c - case when s.accounts > 1 then s.own_out else 0 end)::text,
                   'unexplained_in_minor', s.un_in::text, 'unexplained_out_minor', s.un_out::text)
                   order by s.currency), '[]'::jsonb)
            from (select b.currency, count(*) as accounts, bool_and(b.covers) as covers, sum(b.in_c) as in_c,
                         sum(b.out_c) as out_c, sum(b.own_in) as own_in, sum(b.own_out) as own_out,
                         sum(b.un_in) as un_in, sum(b.un_out) as un_out
                    from accounts b group by b.currency) s)
    into v_accounts, v_partial, v_months, v_currencies
    from accounts a;

  if jsonb_array_length(v_accounts) = 0 then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'no_statements'::text;
  elsif v_partial then
    v_reasons := v_reasons || 'coverage_partial'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'cash.bank_movements', 'version', 1,
    'from', p_from, 'to', p_to, 'cutoff', v_cut,
    'accounts', v_accounts,
    'months', v_months,
    'currencies', v_currencies,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id));
end
$function$
