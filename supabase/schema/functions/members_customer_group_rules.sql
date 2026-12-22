-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_customer_group_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status <> 'customer' then
    new.customer_group_id := null;
  elsif current_user in ('authenticated', 'anon') and new.customer_group_id is distinct from old.customer_group_id then
    raise exception 'the group of a customer changes through its command' using errcode = 'DKN01';
  end if;
  return new;
end;
$function$
