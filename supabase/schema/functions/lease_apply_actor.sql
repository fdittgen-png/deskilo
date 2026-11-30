-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_apply_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_event uuid;
begin
  if pg_trigger_depth() = 0 then return null; end if;
  begin
    v_event := nullif(current_setting('deskilo.lease_apply', true), '')::uuid;
  exception when others then
    return null;
  end;
  if v_event is null then return null; end if;
  return (select e.actor_member_id from public.events e
            join public.members m on m.id = e.actor_member_id and m.workspace_id = e.workspace_id
                                 and m.status = 'active'
           where e.id = v_event and e.type = 'lease_change' and e.status = 'confirmed'
             and e.workspace_id = p_workspace_id);
end;
$function$
