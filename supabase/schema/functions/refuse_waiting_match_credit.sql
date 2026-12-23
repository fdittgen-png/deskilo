-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_waiting_match_credit(p_ledger_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.match_credit_waits(p_ledger_id) then
    perform public.refuse('DKI12', p_message => 'this credit waits for the approval of its payment: approve or reject that payment first');
  end if;
end
$function$
