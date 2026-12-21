-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_revision_currency(p_rev customer_order_revisions)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_rev.header ->> 'currency', p_rev.frozen #>> '{totals,currency}',
                  (select w.currency_code from public.workspaces w where w.id = p_rev.workspace_id));
$function$
