-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions; the tables, their policies and the commands stay)
--
-- #4640 -- a billing customer's accesses and links say who they are. The seller read the grants and the links from
-- their tables, which hold an account id and a business id, never a name the seller may read.
--   * billing_access_grants_v1: the grants of one billing customer, each with `account`: the display name of the
--     account that accepted it (the company, else the person's name), once accepted; nothing before.
--   * billing_party_links_v1: the business's links, each with `business`: the name of the business the customer is
--     linked to, once that business confirmed it; nothing while asked, refused or revoked before a confirmation.
-- Nothing else of the account or the business is returned (no email, no address).
-- Who may: whoever reads the business's billing customers (billing_customers_readable: manageBillingCustomers,
-- issueInvoices or viewFinances; never an assistant), asked first, as the tables' select policies ask.
-- Refusals: DKN01 a caller who may not read the business's customers.

create or replace function public.billing_access_grants_v1(p_workspace_id uuid, p_subject_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads their access' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', g.id, 'financial_subject_id', g.financial_subject_id, 'invited_at', g.invited_at,
             'expires_at', g.expires_at, 'accepted_at', g.accepted_at, 'revoked_at', g.revoked_at,
             'revoke_reason', g.revoke_reason,
             'account', case when g.accepted_at is not null then
                          (select nullif(public.profile_full_name(p), '') from public.profiles p where p.id = g.principal_user_id)
                        end)
           order by g.invited_at desc, g.id)
      from public.billing_access_grants g
     where g.workspace_id = p_workspace_id and g.financial_subject_id = p_subject_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.billing_access_grants_v1(uuid, uuid) from public, anon;
grant execute on function public.billing_access_grants_v1(uuid, uuid) to authenticated;

create or replace function public.billing_party_links_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'only whoever reads the business''s customers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', l.id, 'member_id', l.member_id, 'target_workspace_id', l.target_workspace_id, 'state', l.state,
             'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at,
             'business', case when l.state = 'confirmed' then w.name end)
           order by l.requested_at desc, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.billing_party_links_v1(uuid) from public, anon;
grant execute on function public.billing_party_links_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1101);
