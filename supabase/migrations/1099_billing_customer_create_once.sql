-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one command added to command_request's list; one new function; billing_customer_create_v1 keeps its signature and body)
--
-- #4641 -- a billing customer created once per request. billing_customer_create_v1 makes a customer on every call, so a
-- create whose answer was lost and that was sent again made a second customer. billing_customer_create_once is that
-- command, unchanged, run once per request id through command_request (1087): the same id again answers the first
-- customer (replayed) and makes nothing; the same id with another party or capacity is refused (DKG30) and makes nothing.
-- The party is compared as it is stored (billing_party_clean), so spaces around a field do not make it another request.
-- Who may: what billing_customer_create_v1 asks (billing_manage_guard; issueInvoices to state the capacity), asked
-- before the request is looked up, so a repeat answers only whoever may make the customer.
-- Refusals: DKG11 no request id; DKG30 a request id that holds another request; the create's own (DKN01, DKU03, 22023).

alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create'));

create or replace function public.billing_customer_create_once(
  p_workspace uuid, p_party jsonb, p_request_id uuid, p_capacity text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_capacity is not null and not public.has_permission(p_workspace, 'issueInvoices') then
    raise exception 'setting the customer capacity needs the right to issue invoices' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace, p_request_id, 'billing_customer_create',
    md5(jsonb_build_array(public.billing_party_clean(p_party), p_capacity)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('id', public.billing_customer_create_v1(p_workspace, p_party, p_capacity)));
end;
$fn$;
revoke execute on function public.billing_customer_create_once(uuid, jsonb, uuid, text) from public, anon;
grant execute on function public.billing_customer_create_once(uuid, jsonb, uuid, text) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1099);
