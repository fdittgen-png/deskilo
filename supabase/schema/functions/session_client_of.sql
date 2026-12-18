-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_client_of(p_workspace_id uuid, p_member_id uuid, p_client jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_member_id is not null then
    if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                    and m.status = 'active')
       or not (public.session_books_for_anyone(p_workspace_id)
               or public.session_may_act_for(p_workspace_id, p_member_id)
               or public.session_client_is_mine(p_workspace_id, p_member_id)) then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
    return p_member_id;
  end if;
  if p_client is null then
    perform public.refuse('DKO08', '{"reason": "client_name"}'::jsonb, 'a client or a new client''s name is needed');
  end if;
  return public.session_client_create(p_workspace_id, p_client);
end;
$function$
