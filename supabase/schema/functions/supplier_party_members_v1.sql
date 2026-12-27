-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_party_members_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_customers boolean;
begin
  if public.mcp_is_delegated() or p_workspace_id not in
     (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])) then
    raise exception 'the suppliers are not yours to read' using errcode = 'DKN01';
  end if;
  v_customers := public.billing_customers_readable(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('supplier', s.id, 'person', s.person_id, 'member', public.member_record_kept(m.id))
                     order by s.id, m.status <> 'active', m.joined_at, m.id)
      from public.suppliers s
      -- the statuses supplier_party_link_v1 accepts
      left join public.members m on m.workspace_id = s.workspace_id
        and (m.joined_into is null or not exists (select 1 from public.members k where k.id = public.member_record_kept(m.id)
                                                       and public.directory_person_canonical(k.person_id) = public.directory_person_canonical(s.person_id)))
        and (m.status in ('active', 'paused', 'pending', 'customer') or public.former_member_is_customer(m))
        and public.directory_person_canonical(m.person_id) = public.directory_person_canonical(s.person_id)
     where s.workspace_id = p_workspace_id and s.person_id is not null
       -- after the join, so that a customer the reader may not read drops its row instead of emptying it
       and (coalesce(m.status, '') not in ('customer', 'exited') or v_customers)), '[]'::jsonb);
end;
$function$
