-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_revision_confirmed(p_order_id uuid)
 RETURNS customer_order_revisions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.* from public.customer_order_revisions r where r.order_id = p_order_id and r.status = 'confirmed' and r.superseded_at is null
$function$
