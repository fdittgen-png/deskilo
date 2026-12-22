-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one reader restated, same signature and keys; nothing stored moves)
--
-- The reader of the suppliers' links answers every subject a link accepts.
--
-- supplier_party_link_v1 (1107) links a supplier to a present subject: an active, paused or pending member, or a billing
-- customer. supplier_party_members_v1 named active members only, so a supplier linked to a customer or to a paused
-- member was answered without one, and its record said that no member is linked.
--   * One row per supplier and subject: a person who stands for two billing customers is answered twice. The active
--     member comes first, which is the one an app of the last release shows (it reads the first row of a supplier).
--   * A link whose person has left keeps its one row without a member, as before.
--   * A billing customer is answered only to who may read the billing customers, as members_select rules its row: a
--     link grants no right. To anyone else a supplier linked to a customer alone is no row at all, so nothing says that
--     something is hidden.

-- Which present subjects each linked supplier of [p_workspace_id] is, with the link's person (the commands' expected
-- link): for those who read the suppliers. A person id leaves the server only beside its supplier, never alone.
-- restates 1107
create or replace function public.supplier_party_members_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_customers boolean;
begin
  if public.mcp_is_delegated() or p_workspace_id not in
     (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])) then
    raise exception 'the suppliers are not yours to read' using errcode = 'DKN01';
  end if;
  v_customers := public.billing_customers_readable(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('supplier', s.id, 'person', s.person_id, 'member', m.id)
                     order by s.id, m.status <> 'active', m.joined_at, m.id)
      from public.suppliers s
      -- the statuses supplier_party_link_v1 accepts
      left join public.members m on m.workspace_id = s.workspace_id
        and m.status in ('active', 'paused', 'pending', 'customer')
        and public.directory_person_canonical(m.person_id) = public.directory_person_canonical(s.person_id)
     where s.workspace_id = p_workspace_id and s.person_id is not null
       -- after the join, so that a customer the reader may not read drops its row instead of emptying it
       and (m.status is distinct from 'customer' or v_customers)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.supplier_party_members_v1(uuid) from public, anon;
grant execute on function public.supplier_party_members_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1281);
