-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_till_cards(l bank_statement_lines, p_open jsonb, p_back integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select greatest(l.booking_date, l.value_date) as day,
           p_back is not null and p_open <> '[]'::jsonb and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_status(l) = 'open' and public.bank_line_refunded_cents(l.id) = 0
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  )
  select jsonb_build_object(
    'till_cards', coalesce((
        select jsonb_agg(jsonb_build_object('match_id', m.id, 'till_id', m.till_id, 'till', coalesce(t.name, ''), 'day', m.day, 'kind', m.kind, 'amount_cents', m.amount_cents)
                         order by m.day, m.id)
          from public.till_card_matches m left join public.counter_tills t on t.workspace_id = m.workspace_id and t.id = m.till_id
         where m.line_id = l.id and m.original_match_id is null
           and not exists (select 1 from public.till_card_matches b where b.original_match_id = m.id)), '[]'::jsonb),
    'till_card_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_open) with ordinality d(v, n)
         where line.open and (d.v ->> 'day') collate "C" between (line.day - p_back)::text and line.day::text), '[]'::jsonb));
$function$
