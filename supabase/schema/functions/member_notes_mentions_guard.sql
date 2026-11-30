-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_notes_mentions_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_members uuid[];
begin
  if new.body is null or position('[at:' in new.body) = 0 then return new; end if;
  if new.conversation_id is not null then
    select coalesce(array_agg(member_id), '{}'::uuid[]) into v_members
      from public.conversation_participants
     where conversation_id = new.conversation_id and left_at is null;
  end if;
  new.body := public.message_mentions_within(new.body, v_members);
  return new;
end;
$function$
