-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustment_choices_v1(p_intent_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
      'credit_notes', (
        select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'number', n.number, 'day', n.issued_at, 'cents', n.total_cents,
                 'currency', n.currency) order by n.issued_at desc, n.id), '[]'::jsonb)
          from (select * from public.invoices c where c.workspace_id = p.workspace_id and c.credit_of_invoice_id is not null
                   and c.voided_at is null and public.member_pays_for(p.member_id, c.member_id)
                 order by c.issued_at desc, c.id limit 100) n),
      'refunds', (
        select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'number', n.number, 'day', n.paid_at, 'cents', n.amount_cents,
                 'currency', n.currency) order by n.paid_at desc, n.id), '[]'::jsonb)
          from (select f.id, c.number, f.paid_at, f.amount_cents, c.currency from public.credit_note_refunds f
                  join public.invoices c on c.id = f.invoice_id
                 where f.workspace_id = p.workspace_id and f.status = 'confirmed' and public.member_pays_for(p.member_id, f.member_id)
                 order by f.paid_at desc, f.id limit 100) n))
    from public.payment_intents p
   where p.id = p_intent_id and not public.mcp_is_delegated()
     and p.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'issueInvoices']));
$function$
