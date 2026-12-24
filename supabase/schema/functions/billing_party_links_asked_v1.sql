-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_links_asked_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business reads the links asked of it' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'seller', w.name,
                                        'customer', public.billing_party_display_name(l.member_id), 'state', l.state,
                                        'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at)
                     || case when f.match is null then '{}'::jsonb else jsonb_build_object('match', f.match) end
                     order by l.requested_at desc, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
      left join lateral (select public.business_link_match('supplier', p_workspace_id, l.workspace_id) as match
                          where l.state in ('requested', 'confirmed')
                            and public.business_link_asker_agrees(l.requested_by, l.workspace_id)) f on true
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
