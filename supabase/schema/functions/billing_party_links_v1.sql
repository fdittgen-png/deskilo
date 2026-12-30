-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_links_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', l.id, 'member_id', l.member_id, 'target_workspace_id', l.target_workspace_id, 'state', l.state,
             'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at,
             'business', case when l.state = 'confirmed' then w.name end) || public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)
               || public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)
           order by l.requested_at desc, l.id)
      from public.billing_party_links l left join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
