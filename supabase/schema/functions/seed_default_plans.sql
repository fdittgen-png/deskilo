-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.seed_default_plans()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values
    (new.id, 0, 25, 0, 1500),
    (new.id, 25, 50, 15000, 800),
    (new.id, 50, 100, 25000, 0);
  return new;
end;
$function$
