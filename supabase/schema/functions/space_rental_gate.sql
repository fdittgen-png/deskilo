-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_gate(p_workspace_id uuid, p_unit text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  -- a rent is money: with the pages of money switched off nobody would see it or invoice it
  if not public.feature_effective(p_workspace_id, 'spaceRental') or not public.feature_effective(p_workspace_id, 'moneyTab') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_unit is not null and not public.price_unit_known(p_unit) then
    raise exception 'a price unit nobody knows' using errcode = 'DKK41', detail = 'price_unit_unknown';
  end if;
end $function$
