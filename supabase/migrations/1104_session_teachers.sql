-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive

-- #4689 -- the teacher of a class, named to the business's members on Classes. The practitioners stay readable only by
-- whoever manages the services (1065); a member reads the name of each practitioner who agreed to be shown (the consent
-- of the public page) and is not retired -- the name only, nothing else of them. Someone who is not an active member of
-- the business, or an assistant acting for one, reads nothing, as `session_places_v1` answers.
create or replace function public.session_teachers_v1(p_workspace_id uuid)
returns table(practitioner_id uuid, name text)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select p.id, p.display_name
    from public.session_practitioners p
   where p.workspace_id = p_workspace_id
     and p.public_consent
     and p.retired_at is null
     and public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$function$
;
revoke execute on function public.session_teachers_v1(uuid) from public, anon;
grant execute on function public.session_teachers_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1104);
