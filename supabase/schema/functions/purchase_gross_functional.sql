-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_gross_functional(p_purchase_id uuid, p_member_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.purchase_amount_functional(p_purchase_id,
    (select coalesce(sum(l.gross_cents), 0)::bigint from public.purchase_lines l where l.purchase_id = p_purchase_id), p_member_id);
$function$
