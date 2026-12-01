-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_workspace_application_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_event public.events;
begin
  select * into v_event from public.events where id=new.event_id and type='member_join';
  if v_event.id is not null then
    insert into public.workspace_application_messages(workspace_id,event_id,author_user_id,kind)
      select v_event.workspace_id,v_event.id,user_id,
        case when new.decision='accept' then 'accepted' else 'refused' end
      from public.members where id=new.member_id;
  end if;
  return new;
end;
$function$
