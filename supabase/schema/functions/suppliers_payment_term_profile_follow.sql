-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.suppliers_payment_term_profile_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.payment_term_days is null then
    return new;
  end if;
  if new.payment_term_profile_id is null
     or (tg_op = 'UPDATE'
         and new.payment_term_days is distinct from old.payment_term_days
         and new.payment_term_profile_id is not distinct from old.payment_term_profile_id
         and exists (select 1 from public.payment_term_profiles p
                      where p.id = old.payment_term_profile_id and p.built_in and p.code like 'net\_%')) then
    new.payment_term_profile_id := public.payment_term_net_profile(new.workspace_id, new.payment_term_days);
  end if;
  return new;
end;
$function$
