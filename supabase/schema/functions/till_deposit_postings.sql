-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_deposit_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_currency text, p_unassigned boolean)
 RETURNS TABLE(day date, loose boolean, entry jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.received_on, t.site_id is null,
         (public.posting_entry('bank', 'till_deposit', m.received_on, m.id, c.number, p_currency,
            public.posting_line(p_issuer_site_id, 'bank', null, m.received_on, m.amount_cents, true)
            || public.posting_line(p_issuer_site_id, 'clearing', 'cash_deposit', m.received_on, m.amount_cents, false)) -> 0)
         || jsonb_build_object('value_date', m.received_on)
         || case when bl.reference <> '' then jsonb_build_object('bank_reference', bl.reference) else '{}'::jsonb end
    from public.till_deposit_matches m
    join public.bank_statement_lines bl on bl.id = m.line_id
    join public.counter_till_sessions s on s.id = m.session_id
    join public.counter_tills t on t.id = s.till_id
    join public.counter_day_closes c on c.id = s.day_close_id
   where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
     and not public.till_day_left_out(p_workspace_id, c.business_date)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
   order by m.received_on, m.created_datetime, m.original_match_id is not null, c.number collate "C", m.id;
$function$
