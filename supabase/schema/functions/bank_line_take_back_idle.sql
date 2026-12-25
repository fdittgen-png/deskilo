-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_take_back_idle(p_ws uuid, p_me uuid, p_line_id uuid, p_payments uuid[], p_reason text, p_request_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ledger uuid;
begin
  for v_ledger in
    select r.ledger_id from public.bank_statement_lines l cross join lateral public.bank_line_receipts_of(l) r
     where l.id = p_line_id and public.bank_line_is_spread(l) and r.ledger_id = any (p_payments)
       and not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = r.ledger_id)
       and not exists (select 1 from public.bank_line_links k
                        where k.line_id = l.id and k.kind = 'declared' and k.payment_ledger_id = r.ledger_id
                          and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id))
     order by r.is_first, r.ledger_id
  loop
    perform public.bank_line_take_back(p_ws, p_me, p_line_id, v_ledger, p_reason,
      md5(p_request_id::text || v_ledger::text)::uuid);
  end loop;
end;
$function$
