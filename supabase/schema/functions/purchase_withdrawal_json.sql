-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_withdrawal_json(p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', w.id, 'date', w.original_date, 'bill_id', w.original_document_id,
                            'invoice_id', i.id, 'invoice_reference', i.original_reference)
    from public.purchase_documents w join public.purchase_documents i on i.id = w.gives_way_to
   where (w.original_document_id = p_purchase_id or w.id = p_purchase_id) and w.gives_way_to is not null;
$function$
