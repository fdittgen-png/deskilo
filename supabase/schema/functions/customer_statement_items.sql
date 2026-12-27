-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_items(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS TABLE(currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamp with time zone, sort_key text, line jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.currency, x.kind, x.item_id, x.amount_cents, x.sort_at, x.sort_key, x.line
    from public.customer_statement_items_of(p_workspace_id, public.member_records(p_member_id), p_cutoff) x;
$function$
