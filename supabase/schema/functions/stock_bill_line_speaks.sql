-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_bill_line_speaks(l purchase_lines)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.recognition_kind not in ('prepayment', 'deposit')
     and coalesce(l.tax_cents = 0 or l.recoverable_tax_cents is not null, false)
     and (select coalesce(sum(n.gross_cents), 0) from public.purchase_documents k join public.purchase_lines n on n.purchase_id = k.id
           where k.workspace_id = l.workspace_id and k.original_document_id = l.purchase_id and k.kind = 'credit_note' and k.state = 'approved')
         < (select sum(n.gross_cents) from public.purchase_lines n where n.purchase_id = l.purchase_id);
$function$
