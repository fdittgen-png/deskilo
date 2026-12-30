-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_links_v1(p_workspace_id uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or public.party_link_right(p_kind) is null
     or not public.has_permission(p_workspace_id, public.party_link_right(p_kind)) then
    raise exception 'only whoever manages the teachers or the suppliers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.party_link_answer(l, false) - 'replayed'
                     || jsonb_build_object('business', case when l.state = 'confirmed' then w.name end,
                                           'hours_shared', l.hours_shared_at is not null)
                     || case when l.subject_kind = 'supplier' then public.interworkspace_auto_said(l.auto_accept, l.auto_accept_since, l.auto_accept_by)
                               || public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)
                               || jsonb_build_object('tells_refusals', l.tells_refusals_since is not null,
                                    'can_tell_refusals', public.may_tell_supplier_refusals(p_workspace_id))
                             else jsonb_build_object('hours_shared_from', public.party_link_hours_from(l), 'hours_missing', public.party_link_hours_missing(l)) end
                     order by l.requested_at desc, l.id)
      from public.party_links l left join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id and l.subject_kind = p_kind), '[]'::jsonb);
end;
$function$
