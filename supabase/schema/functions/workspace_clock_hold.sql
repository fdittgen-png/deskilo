-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_hold(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- The order every run keeps: the lock of the invoices of the business, then its clock, then rows.
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform pg_advisory_xact_lock(public.business_clock_key(p_workspace_id));
  perform set_config('deskilo.clock', '', true);
end
$function$
