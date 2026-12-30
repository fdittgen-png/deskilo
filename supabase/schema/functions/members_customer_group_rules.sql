-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_customer_group_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status = 'customer' or old.customer_group_id is not null then
    if current_user in ('authenticated', 'anon') and new.customer_group_id is distinct from old.customer_group_id then
      raise exception 'the group of a customer changes through its command' using errcode = 'DKN01';
    end if;
  end if;
  -- judged by the row as it will be: the table still holds the status of before
  if new.customer_group_id is not null and new.status <> 'customer'
     and (current_user in ('authenticated', 'anon') and old.customer_group_id is null
          or not ((new.status in ('active', 'paused', 'exited') or (old.status = 'exited' and new.status = 'pending'))
                  and exists (select 1 from public.billing_parties b where b.member_id = new.id))) then
    new.customer_group_id := null;
  end if;
  return new;
end;
$function$
