-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statements_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', s.id, 'format', s.format, 'account', s.account, 'currency', s.currency,
      'statement_ref', s.statement_ref, 'file_name', s.file_name,
      'source_sha256', s.source_sha256,
      'period_from', s.period_from, 'period_to', s.period_to,
      'opening_cents', s.opening_cents, 'closing_cents', s.closing_cents,
      'imported_at', s.imported_at,
      'lines', (select count(*) from public.bank_statement_lines l where l.statement_id = s.id),
      -- #5136 decision 7: a customer's payment with no invoice ('recorded') waits in /invoices "To do".
      'open', (select count(*) from public.bank_statement_lines l
                where l.statement_id = s.id
                  and (public.bank_line_status(l) in ('open', 'review')
                       -- what several customers left over of a movement is nobody's: it is still to do here
                       or (l.payment_ledger_id is not null and public.bank_line_left_cents(l) > 0))))
      order by s.period_to desc, s.imported_at desc)
      from public.bank_statements s where s.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
