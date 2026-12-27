-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_customer_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
begin
  if new.status is not distinct from old.status or new.status <> 'confirmed' or new.type <> 'member_status_change'
     or new.payload ->> 'after' is distinct from 'exited' or new.payload -> 'stays_customer' is distinct from 'true'::jsonb then
    return new;
  end if;
  select * into v_member from public.members m
   where m.id = new.subject_member_id and m.workspace_id = new.workspace_id and m.status = 'exited' for update;
  if v_member.id is not null and not public.member_erased(v_member.id) then
    perform public.former_member_party_make(v_member);
  end if;
  return new;
end
$function$
