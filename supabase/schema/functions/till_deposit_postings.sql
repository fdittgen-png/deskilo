-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_deposit_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_currency text, p_unassigned boolean)
 RETURNS TABLE(day date, loose boolean, entry jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with arrived as (
    select m.received_on, m.created_datetime, -- real time: the order in which they were written
           m.original_match_id is not null as back, m.id, m.line_id, m.amount_cents,
           'till_deposit' as kind, 'clearing' as role, 'cash_deposit' as qualifier, c.number, c.business_date as till_day, s.till_id
      from public.till_deposit_matches m
      join public.counter_till_sessions s on s.id = m.session_id
      join public.counter_day_closes c on c.id = s.day_close_id
     where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
    union all
    -- the whole takings leave the card receipts; the charge the bank kept is an entry of its own (bank_line_entries)
    select m.received_on, m.created_datetime, -- real time: the order in which they were written
           m.original_match_id is not null, m.id, m.line_id, m.amount_cents,
           'till_cards', 'card_receipts', case when m.kind = 'meal_voucher' then m.kind end,
           coalesce((select c.number from public.counter_till_sessions s
                       join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
                      where s.workspace_id = m.workspace_id and s.till_id = m.till_id and c.business_date = m.day
                      order by public.document_number_key(c.number) collate "C" limit 1), m.day::text), m.day, m.till_id
      from public.till_card_matches m
     where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
  )
  select a.received_on, t.site_id is null,
         (public.posting_entry('bank', a.kind, a.received_on, a.id, a.number, p_currency,
            public.posting_line(p_issuer_site_id, 'bank', null, a.received_on, a.amount_cents, true)
            || public.posting_line(p_issuer_site_id, a.role, a.qualifier, a.received_on, a.amount_cents, false)) -> 0)
         || jsonb_build_object('value_date', a.received_on)
         || case when bl.reference <> '' then jsonb_build_object('bank_reference', bl.reference) else '{}'::jsonb end
    from arrived a
    join public.bank_statement_lines bl on bl.id = a.line_id
    left join public.counter_tills t on t.workspace_id = p_workspace_id and t.id = a.till_id
   where not public.till_day_left_out(p_workspace_id, a.till_day)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
   order by a.received_on, a.created_datetime, a.back, a.number collate "C", a.id;
$function$
