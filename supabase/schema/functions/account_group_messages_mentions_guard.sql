-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_messages_mentions_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_users uuid[];
begin
  if new.body is null or position('[at:' in new.body) = 0 then return new; end if;
  select coalesce(array_agg(user_id), '{}'::uuid[]) into v_users
    from public.account_group_members
   where group_id = new.group_id and left_at is null;
  new.body := public.message_mentions_within(new.body, v_users);
  return new;
end;
$function$
