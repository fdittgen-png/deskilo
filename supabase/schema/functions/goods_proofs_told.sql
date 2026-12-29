-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proofs_told(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('may', public.has_permission(p_invoice.workspace_id, 'issueInvoices'), 'asks', public.goods_proofs_asked(p_invoice),
    'ways', public.goods_proof_ways(p_invoice),
    'records', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'to', r.country_to, 'kind', r.kind, 'issuer', r.issuer, 'reference', r.reference,
                  'paper_on', r.paper_on, 'note', r.note, 'by', public.goods_proof_member_name(r.recorded_by_member_id), 'on', r.recorded_on,
                  'withdrawn_by', public.goods_proof_member_name(r.withdrawn_by_member_id), 'withdrawn_on', r.withdrawn_on,
                  'withdrawn_reason', r.withdrawn_reason) order by r.recorded_at, r.id), '[]'::jsonb)
                  from public.goods_proof_records r where r.invoice_id = p_invoice.id));
$function$
