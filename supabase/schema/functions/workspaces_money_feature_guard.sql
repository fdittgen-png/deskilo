-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_money_feature_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- Only a direct update by a signed-in user: definer commands (the import,
  -- the assistant's operations) run as the table owner and gate themselves.
  if current_user <> 'authenticated' then
    return new;
  end if;
  if (new.payment_instructions is distinct from old.payment_instructions
      or new.subscription_levels is distinct from old.subscription_levels
      or new.subscription_vat_rate_id is distinct from old.subscription_vat_rate_id)
     and not public.feature_effective(new.id, 'moneyTab') then
    raise exception 'money is switched off in this space' using errcode = '55000';
  end if;
  return new;
end
$function$
