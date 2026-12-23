-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_bill(p_purchase_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('purchase_id', d.id, 'state', d.state, 'revision', d.revision, 'reference', d.original_reference,
                            'date', d.original_date, 'currency', d.currency,
                            'gross_minor', (select coalesce(sum(l.gross_cents), 0) from public.purchase_lines l where l.purchase_id = d.id))
    from public.purchase_documents d where d.id = p_purchase_id;
$function$
