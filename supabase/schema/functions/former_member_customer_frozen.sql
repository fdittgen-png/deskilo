-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_customer_frozen()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'exited' and new.status = 'exited'
     and ((new.user_id is not null and new.user_id is distinct from old.user_id)
          or (new.is_admin and not old.is_admin) or (new.is_owner and not old.is_owner) or (new.is_kiosk and not old.is_kiosk)
          or (new.co_owner <> 'none' and new.co_owner is distinct from old.co_owner)
          or (new.plan_id is not null and new.plan_id is distinct from old.plan_id)
          or coalesce(new.subscription_pct, 0) > coalesce(old.subscription_pct, 0))
     and public.former_member_is_customer(old) then
    raise exception 'a customer who left as a member holds no login, role, door or plan' using errcode = 'DKU01';
  end if;
  return new;
end
$function$
