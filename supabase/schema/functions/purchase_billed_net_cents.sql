-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_billed_net_cents(p_purchase_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(case when d.id = p_purchase_id then 1 else -1 end
                      * coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))), 0)::bigint
    from public.purchase_documents d
    join public.purchase_lines l on l.purchase_id = d.id
   where d.id = p_purchase_id
      or (d.original_document_id = p_purchase_id and d.kind = 'credit_note' and d.state = 'approved');
$function$
