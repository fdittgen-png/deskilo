-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_party_members_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or p_workspace_id not in
     (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])) then
    raise exception 'the suppliers are not yours to read' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('supplier', s.id, 'person', s.person_id, 'member', m.id) order by s.id)
      from public.suppliers s
      left join lateral (select m.id from public.members m
                          where m.workspace_id = s.workspace_id and m.status = 'active'
                            and public.directory_person_canonical(m.person_id)
                                = public.directory_person_canonical(s.person_id)
                          order by m.joined_at, m.id limit 1) m on true
     where s.workspace_id = p_workspace_id and s.person_id is not null), '[]'::jsonb);
end;
$function$
