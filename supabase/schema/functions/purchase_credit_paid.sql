-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_credit_paid(p_credit_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(a.amount_cents), 0)::bigint
    from public.purchase_obligations o
    join public.purchase_settlement_allocations a
      on a.workspace_id = o.workspace_id and a.obligation_id = o.id
   where o.legacy_member_credit_id = p_credit_id;
$function$

CREATE OR REPLACE FUNCTION public.purchase_credit_paid(p_credit_id uuid, p_at timestamp with time zone)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(a.amount_cents), 0)::bigint
    from public.purchase_obligations o
    join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id
   where o.legacy_member_credit_id = p_credit_id and coalesce(a.happened_at, a.created_datetime) < p_at;
$function$
