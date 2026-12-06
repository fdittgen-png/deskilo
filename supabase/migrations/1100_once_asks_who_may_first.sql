-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four functions restated; their signatures, grants, refusals and answers stay)
--
-- #4674 -- a repeated request is answered only to someone allowed to make it. sell_credit_once, buy_package_once,
-- submit_expense_once and distribute_expense_once ask who may (the right to issue invoices for a carnet sold or an
-- expense distributed, an active member for a package bought or an expense filed) before they look up the request; a
-- caller who may not is refused (DKN01, with the command's own words), whatever request id they send.
-- Refusals: DKN01 a caller who may not make the request; the commands' own refusals after it.

-- restates 1087: 4 of 18 lines change
create or replace function public.sell_credit_once(p_workspace_id uuid, p_member_id uuid, p_product_id uuid, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues invoices sells a carnet' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'sell_credit',
    md5(jsonb_build_array(p_member_id, p_product_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.sell_credit(p_workspace_id, p_member_id, p_product_id)));
end;
$fn$;
revoke execute on function public.sell_credit_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.sell_credit_once(uuid, uuid, uuid, uuid) to authenticated;

-- restates 1087: 5 of 19 lines change
create or replace function public.buy_package_once(p_workspace_id uuid, p_package_id uuid, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active') then
    raise exception 'not an active member' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'buy_package',
    md5(jsonb_build_array(auth.uid(), p_package_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.buy_package(p_workspace_id, p_package_id)));
end;
$fn$;
revoke execute on function public.buy_package_once(uuid, uuid, uuid) from public, anon;
grant execute on function public.buy_package_once(uuid, uuid, uuid) to authenticated;

-- restates 1087: 5 of 21 lines change
create or replace function public.submit_expense_once(
  p_workspace_id uuid, p_amount_cents integer, p_category text, p_request_id uuid,
  p_description text default '', p_supply jsonb default null, p_vat jsonb default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active') then
    raise exception 'not an active member' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'submit_expense',
    md5(jsonb_build_array(auth.uid(), p_amount_cents, p_category, p_description, p_supply, p_vat)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('id', public.submit_expense(p_workspace_id, p_amount_cents, p_category, p_description, p_supply, p_vat)));
end;
$fn$;
revoke execute on function public.submit_expense_once(uuid, integer, text, uuid, text, jsonb, jsonb) from public, anon;
grant execute on function public.submit_expense_once(uuid, integer, text, uuid, text, jsonb, jsonb) to authenticated;

-- restates 1087: 2 of 18 lines change
create or replace function public.distribute_expense_once(
  p_workspace_id uuid, p_title text, p_amount_cents integer, p_method text, p_period text, p_shares jsonb,
  p_request_id uuid, p_source_event_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
begin
  -- who may, before the request is looked up
  perform public.issuing_member(p_workspace_id);
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'distribute_expense',
    md5(jsonb_build_array(auth.uid(), p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)::text));
  if v_done is not null then return v_done; end if;
  return public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id',
    public.distribute_expense(p_workspace_id, p_title, p_amount_cents, p_method, p_period, p_shares, p_source_event_id)));
end;
$fn$;
revoke execute on function public.distribute_expense_once(uuid, text, integer, text, text, jsonb, uuid, uuid) from public, anon;
grant execute on function public.distribute_expense_once(uuid, text, integer, text, text, jsonb, uuid, uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1100);
