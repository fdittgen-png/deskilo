-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_lot_vat_after(p_lot_id uuid, p_at timestamp with time zone)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(c.amount_minor + c.price_minor), 0)::bigint
    from public.stock_lot_vat_changes c join public.workspaces w on w.id = c.workspace_id
   where c.lot_id = p_lot_id and c.counts_from::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') >= p_at;
$function$
