-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_refund_answer(p_line_id uuid, p_credit_ids uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l),
           'remaining_cents', l.amount_cents - public.bank_line_refunded_cents(l.id), 'replayed', false,
           'credits', coalesce((select jsonb_agg(public.purchase_credit_note_json(c.credit_document_id) order by c.created_datetime, c.id)
                                  from public.purchase_supplier_credits c where c.id = any(p_credit_ids)), '[]'::jsonb))
    from public.bank_statement_lines l where l.id = p_line_id;
$function$
