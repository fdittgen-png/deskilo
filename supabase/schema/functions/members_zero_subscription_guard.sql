-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_zero_subscription_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.subscription_pct = 0 and new.overage_policy = 'payg' then
    raise exception 'a member without a subscription cannot pay as they go — choose blocked or a package first'
      using errcode = '23514';
  end if;
  return new;
end;
$function$
