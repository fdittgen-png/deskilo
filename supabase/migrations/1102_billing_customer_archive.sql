-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column; one new function; billing_customers_v1 restated with one key more)
--
-- #4642 -- a billing customer added by mistake is archived, never deleted. An archived customer is no longer offered
-- for a new quote, engagement or invoice; the documents already made for it keep naming it, and it can be taken back.
--   * billing_parties.archived_at: when the customer was archived; null while it is offered.
--   * billing_customer_archive_v1: archives (p_archived true) or takes back (false) one billing customer over the
--     revision read; a member's own billing identity is not archived here.
--   * billing_customers_v1: each customer with `archived`, so the pickers leave the archived ones out and the list
--     marks them.
-- Who may: archiving, whoever manages the billing customers (billing_manage_guard); reading, as before.
-- Refusals: DKN01 a caller without the right; DKU04 no such billing customer (a member is answered as an unknown id);
-- DKU05 the customer changed since it was read.

-- audience: all row readers -- the date a customer was archived, no more than the row already says
alter table public.billing_parties add column if not exists archived_at timestamptz;

create or replace function public.billing_customer_archive_v1(
  p_workspace uuid, p_subject uuid, p_archived boolean, p_expected_revision integer)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_party public.billing_parties;
begin
  perform public.billing_manage_guard(p_workspace);
  select b.* into v_party
    from public.billing_parties b join public.members m on m.id = b.member_id
   where b.member_id = p_subject and b.workspace_id = p_workspace and m.status = 'customer'
   for update of b;
  if v_party.member_id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_party.revision is distinct from p_expected_revision then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = v_party.revision::text;
  end if;
  update public.billing_parties
     set archived_at = case when p_archived then coalesce(archived_at, now()) end,
         revision = revision + 1
   where member_id = p_subject
  returning * into v_party;
  return jsonb_build_object('subject_id', v_party.member_id, 'revision', v_party.revision,
                            'archived', v_party.archived_at is not null);
end;
$fn$;
revoke execute on function public.billing_customer_archive_v1(uuid, uuid, boolean, integer) from public, anon;
grant execute on function public.billing_customer_archive_v1(uuid, uuid, boolean, integer) to authenticated;

-- restates 0821: 1 of 18 lines change
CREATE OR REPLACE FUNCTION public.billing_customers_v1(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.billing_party_json(b)
                     || jsonb_build_object('status', m.status, 'capacity', m.customer_capacity,
                                           'customer_only', m.status = 'customer',
                                           'archived', b.archived_at is not null)
                     order by lower(b.company), lower(b.last_name), b.member_id)
      from public.billing_parties b join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace), '[]'::jsonb);
end
$function$;
revoke execute on function public.billing_customers_v1(uuid) from public, anon;
grant execute on function public.billing_customers_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1102);
