-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_price_stored(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.fee_bands where workspace_id = p_workspace_id and (fee_cents > 0 or overage_fee_cents > 0))
      or exists (select 1 from public.packages where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.credit_products where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.guest_pass_offers where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.levels where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.offices where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.desks where workspace_id = p_workspace_id and price_cents > 0)
$function$
