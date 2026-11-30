-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_messages_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_users uuid[];
begin
  if new.notice is null and new.author_id is not null
     and exists (select 1 from public.account_groups g where g.id = new.group_id and g.announce_only)
     and not exists (select 1 from public.account_group_members m
                      where m.group_id = new.group_id and m.user_id = new.author_id
                        and m.is_admin and m.left_at is null) then
    raise exception 'only admins post in this group';
  end if;
  if new.body is null or position('[' in new.body) = 0 then return new; end if;
  select coalesce(array_agg(user_id), '{}') into v_users
    from public.account_group_members where group_id = new.group_id and left_at is null;
  if not public.message_refs_allowed(new.body, v_users) then
    raise exception 'references are only shared with members of the same workspace';
  end if;
  return new;
end;
$function$
