-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_amount_functional(p_purchase_id uuid, p_amount_cents bigint, p_member_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when d.currency = w.currency_code then p_amount_cents
              else public.money_at_rate(p_amount_cents, d.currency, w.currency_code, x.rate) end
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
   where d.id = p_purchase_id;
$function$
