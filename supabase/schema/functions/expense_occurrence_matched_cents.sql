-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_occurrence_matched_cents(p_occurrence_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(x.allocated_cents), 0)::bigint
    from public.purchase_commitment_matches x where x.occurrence_id = p_occurrence_id;
$function$
