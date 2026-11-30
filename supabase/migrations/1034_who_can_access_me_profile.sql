-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (who_can_access_me restated whole; no table, column or grant changes)
--
-- who_can_access_me answers a signed-in member which other members can reach their data, per category. Its profile list names the
-- business's active owners, co-owners and admins other than the caller, for every member, the same rule as its finances and
-- members_admin lists. The function is restated whole, as one body, so a fresh installation and every existing one hold the same text;
-- each of its reads of members names status = 'active'.

-- restates 0133 (with the anchored patches of 0137, 0139 and 0161 as dev holds them)
CREATE OR REPLACE FUNCTION public.who_can_access_me(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_active_member(p_workspace_id);
  return jsonb_build_object(
    'finances', (
      select coalesce(jsonb_agg(m.id), '[]'::jsonb) from public.members m
       where m.workspace_id = p_workspace_id and m.status = 'active' and m.id <> v_me.id
         and (m.is_owner or m.co_owner = 'active' or m.is_admin)
    ),
    'members_admin', (
      select coalesce(jsonb_agg(m.id), '[]'::jsonb) from public.members m
       where m.workspace_id = p_workspace_id and m.status = 'active' and m.id <> v_me.id
         and (m.is_owner or m.co_owner = 'active' or m.is_admin)
    ),
    'negotiations', (
      select coalesce(jsonb_agg(m.id), '[]'::jsonb) from public.members m
       where m.workspace_id = p_workspace_id and m.status = 'active' and m.id <> v_me.id
         and (public.member_has_permission(m.id, 'viewNegotiations')
              or public.member_has_permission(m.id, 'manageNegotiations'))
    ),
    'profile', (
      select coalesce(jsonb_agg(m.id), '[]'::jsonb) from public.members m
       where m.workspace_id = p_workspace_id and m.status = 'active'
         and m.id <> v_me.id and (m.is_owner or m.co_owner = 'active' or m.is_admin)
    ),
    'reservations', 'all_members',
    'messages', 'participants_only'
  );
end;
$function$;
revoke execute on function public.who_can_access_me(uuid) from public, anon;
grant execute on function public.who_can_access_me(uuid) to authenticated;

select public.set_deskilo_schema_version(1034);
