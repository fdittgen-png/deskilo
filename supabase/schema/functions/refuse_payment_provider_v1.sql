-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_payment_provider_v1(p_workspace_id uuid, p_provider text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.payment_provider_open(p_workspace_id, p_provider) then
    perform public.refuse_outside_with_chosen_date(p_workspace_id, 'payment_provider');
  end if;
end
$function$
