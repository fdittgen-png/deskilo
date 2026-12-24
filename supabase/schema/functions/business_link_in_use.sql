-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_in_use(p_link_id uuid)
 RETURNS TABLE(workspace_id uuid, target_workspace_id uuid, decided_by uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is not null and not public.mcp_is_delegated() then
    return query
      select l.workspace_id, l.target_workspace_id, d.decided_by
        from public.billing_party_links l left join public.billing_party_link_decisions d on d.link_id = l.id
       where l.id = p_link_id and l.state = 'confirmed' and public.billing_customers_readable(l.workspace_id)
      union all
      select l.workspace_id, l.target_workspace_id, d.decided_by
        from public.party_links l left join public.party_link_decisions d on d.link_id = l.id
       where l.id = p_link_id and l.state = 'confirmed'
         and public.has_permission(l.workspace_id, public.party_link_right(l.subject_kind));
    if found then
      return;
    end if;
  end if;
  raise exception 'unknown link subject' using errcode = 'DKU04';
end;
$function$
