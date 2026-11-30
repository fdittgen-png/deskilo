-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_items_keyed(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(i.currency || '|' || i.kind || '|' || i.item_id, jsonb_build_object(
           'currency', i.currency, 'kind', i.kind, 'item_id', i.item_id,
           'amount_cents', i.amount_cents, 'line', i.line)), '{}'::jsonb)
    from public.customer_statement_items(p_workspace_id, p_member_id, p_cutoff) i;
$function$
