-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_notes_announce_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.conversation_id is null or new.notice is not null then return new; end if;
  if exists (select 1 from public.conversations c
              where c.id = new.conversation_id and c.announce_only)
     and not exists (select 1 from public.conversation_participants p
                      where p.conversation_id = new.conversation_id
                        and p.member_id = new.from_member_id and p.is_admin
                        and p.left_at is null) then
    raise exception 'only admins post in this group';
  end if;
  return new;
end;
$function$
