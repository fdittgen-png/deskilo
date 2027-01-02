-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_profile_purposes(p_workspace uuid, p_subject uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_purposes text[] := '{}';
begin
  if v_me is null or p_subject is null then return v_purposes; end if;
  if p_subject = v_me then return array['community', 'operational', 'birthday']; end if;
  if p_workspace is null then return v_purposes; end if;
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace and m.user_id = v_me
                    and m.status in ('active', 'paused')) then
    return v_purposes;
  end if;
  -- A pending request: who asks, for whoever decides the requests.
  if exists (select 1 from public.members m
              where m.workspace_id = p_workspace and m.user_id = p_subject
                and m.status = 'pending')
     and not exists (select 1 from public.members m
                      where m.workspace_id = p_workspace and m.user_id = p_subject
                        and m.status in ('active', 'paused')) then
    if public.has_permission(p_workspace, 'manageMembers') then
      return array['community'];
    end if;
    return v_purposes;
  end if;
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace and m.user_id = p_subject
                    and m.status in ('active', 'paused')) then
    -- who has left and was not erased keeps a name, and only that, for whoever manages the members
    if exists (select 1 from public.members m
                where m.workspace_id = p_workspace and m.user_id = p_subject
                  and m.status = 'exited')
       -- after an erasure no name is read, also in the twin of the business
       and not exists (select 1 from public.members m
                        where m.user_id = p_subject and m.workspace_id in (p_workspace, public.workspace_twin_id(p_workspace))
                          and public.member_profile_closed(m.id))
       and public.has_permission(p_workspace, 'manageMembers') then
      return array['name'];
    end if;
    return v_purposes;
  end if;
  v_purposes := array['community'];
  if public.has_permission(p_workspace, 'viewPersonalData')
     or public.has_permission(p_workspace, 'issueInvoices') then
    v_purposes := array_append(v_purposes, 'operational');
  end if;
  -- #3278: the birthday is for the person, personal-data readers and the
  -- privacy admin, not for whoever only issues invoices.
  if public.has_permission(p_workspace, 'viewPersonalData')
     or public.has_permission(p_workspace, 'managePrivacy') then
    v_purposes := array_append(v_purposes, 'birthday');
  end if;
  return v_purposes;
end;
$function$
