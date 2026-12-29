-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_till_money(l bank_statement_lines, p_open jsonb, p_matches boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select public.bank_line_left_cents(l) as left_cents,
           p_matches and p_open <> '[]'::jsonb and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_status(l) = 'open' and public.bank_line_refunded_cents(l.id) = 0
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  ), offered as (
    select d.*, line.left_cents as line_left, d.left_cents = line.left_cents as same,
           count(*) filter (where d.left_cents = line.left_cents) over () as twins
      from line, jsonb_to_recordset(p_open) as d(session_id uuid, till text, day date, left_cents bigint) where line.open
  )
  select jsonb_build_object(
    'till_deposits', coalesce((
        select jsonb_agg(jsonb_build_object('match_id', m.id, 'session_id', s.id, 'till', t.name, 'day', c.business_date, 'amount_cents', m.amount_cents)
                         order by c.business_date, m.id)
          from public.till_deposit_matches m
          join public.counter_till_sessions s on s.id = m.session_id
          join public.counter_tills t on t.id = s.till_id
          join public.counter_day_closes c on c.id = s.day_close_id
         where m.line_id = l.id and m.original_match_id is null
           and not exists (select 1 from public.till_deposit_matches b where b.original_match_id = m.id)), '[]'::jsonb),
    'till_deposit_candidates', coalesce((
        select jsonb_agg(jsonb_build_object('session_id', o.session_id, 'till', o.till, 'day', o.day, 'left_cents', o.left_cents,
                         'amount_cents', least(o.left_cents, o.line_left), 'suggested', o.same and o.twins = 1 and o.day <= l.value_date)
                         order by o.same desc, o.day desc, o.till collate "C", o.session_id)
          from offered o), '[]'::jsonb));
$function$
