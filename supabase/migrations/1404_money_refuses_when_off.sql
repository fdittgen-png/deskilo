-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release hides these pages while the function is off, so it does not call them)
--
-- A function that is switched off is refused by the server, not only hidden by the app: tax, money, services and
-- customers. Each function below asks after the right, so somebody without the right hears that first. Refused is what
-- is new; reading, correcting, closing and ending what is there goes on.
-- supabase/tests/database/1404_money_refuses_when_off.sql names every function and its reason, also those that are not
-- patched here because the app offers them while the switch is off: record_invoice_reminder and place_dunning_hold (a
-- reminder sent by hand and its hold), buy_package (a package is no carnet) and match_invoice (it closes what is open).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
-- Installations hold older functions with other line breaks and comments than these files, so a place is named by the
-- words of its code.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- set_vat_rates: the rates of a business that has some; the first ones go on, because the setup and the page of the legal
-- identity write them whatever is off, and so does an empty list, which ends every rate
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_vat_rates(uuid, jsonb)'::regprocedure),
    $p$if\s+jsonb_array_length\(\s*p_rates\s*\)\s+>\s+0\s+and\s+v_defaults\s+<>\s+1\s+then\M$p$,
    $n$if jsonb_array_length(p_rates) > 0
     and p_workspace_id::text is distinct from current_setting('deskilo.first_vat_rates', true)
     and exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id) then
    perform public.require_feature(p_workspace_id, 'vatManagement');
  end if;
  if jsonb_array_length(p_rates) > 0 and v_defaults <> 1 then$n$);
  if v_def is null then
    raise exception '1404: the set_vat_rates place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- create_business_v1: the rates a new business starts with, also where its template brought some; named for this call only
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_business_v1(uuid, text, text, text, text, text, boolean, uuid, jsonb, jsonb, jsonb, jsonb)'::regprocedure),
    $o$        perform public.set_vat_rates(v_ws, p_tax -> 'rates');$o$,
    $n$        perform set_config('deskilo.first_vat_rates', v_ws::text, true);
        perform public.set_vat_rates(v_ws, p_tax -> 'rates');
        perform set_config('deskilo.first_vat_rates', '', true);$n$);
  if v_def is null then
    raise exception '1404: the create_business_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_member_vat_treatment: a treatment of its own for one member; 'auto' takes it away
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_member_vat_treatment(uuid, text, text)'::regprocedure),
    $p$if\s+p_treatment\s+not\s+in\s+\(\s*'auto',\s*'domestic',\s*'reverse_charge',\s*'export',\s*'exempt'\s*\)\s+then\M$p$,
    $n$if p_treatment is distinct from 'auto' then
    perform public.require_feature(v_target.workspace_id, 'vatCounterparty');
  end if;
  if p_treatment not in ('auto', 'domestic', 'reverse_charge', 'export', 'exempt') then$n$);
  if v_def is null then
    raise exception '1404: the set_member_vat_treatment place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_tax_exemption_certificate: a new certificate; end_tax_exemption_certificate ends one
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_tax_exemption_certificate(uuid, uuid, text, text, text, date, date, text)'::regprocedure),
    $p$if\s+not\s+exists\s+\(\s*select\s+1\s+from\s+public\.members\s+m\M$p$,
    $n$perform public.require_feature(p_workspace_id, 'salesTax');
  if not exists (select 1 from public.members m$n$);
  if v_def is null then
    raise exception '1404: the set_tax_exemption_certificate place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_number_sequence: how the documents are numbered, also for the assistant (mcp_op_set_number_sequence); the numbering itself
-- (next_document_number) goes on as it is stored
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_number_sequence(uuid, text, text, text, text, integer, text, bigint)'::regprocedure),
    $p$insert\s+into\s+public\.number_sequences\s+\(\s*workspace_id,\s*journal\s*\)$p$,
    $n$perform public.require_feature(p_workspace_id, 'numberSequences');
  insert into public.number_sequences (workspace_id, journal)$n$);
  if v_def is null then
    raise exception '1404: the set_number_sequence place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- save_vat_declaration: a return; one that is saved is still filed
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.save_vat_declaration(uuid, date, date, jsonb, integer, integer, text, integer)'::regprocedure),
    $o$  if not public.workspace_charges_vat(p_workspace_id) then$o$,
    $n$  perform public.require_feature(p_workspace_id, 'vatDeclarations');
  if not public.workspace_charges_vat(p_workspace_id) then$n$);
  if v_def is null then
    raise exception '1404: the save_vat_declaration anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- billing_customer_make: the writing of a new customer, for the functions of the server only. It asks for the right and
-- not for the switch: a file and the counterpart of a link that another business asked for go on while the customers are
-- off, so that what waits can be finished.
create or replace function public.billing_customer_make(p_workspace uuid, p_party jsonb, p_capacity text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_party jsonb;
  v_id uuid;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_capacity is not null and p_capacity not in ('business', 'consumer') then
    perform public.refuse('DKG11', '{"field": "capacity", "reason": "unknown"}'::jsonb, 'unknown customer capacity');
  end if;
  -- The capacity decides the tax treatment of what is billed: it stays with the right that already sets it
  -- (set_member_customer_capacity).
  if p_capacity is not null and not public.has_permission(p_workspace, 'issueInvoices') then
    raise exception 'setting the customer capacity needs the right to issue invoices' using errcode = 'DKN01';
  end if;
  v_party := public.billing_party_clean(p_party);
  if coalesce(v_party ->> 'company', '') = '' and coalesce(v_party ->> 'first_name', '') = ''
     and coalesce(v_party ->> 'last_name', '') = '' then
    raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
  end if;
  insert into public.members (workspace_id, user_id, is_admin, status, origin, subscription_pct,
                              overage_policy, customer_capacity)
  values (p_workspace, null, false, 'customer', 'delegated', 0, 'blocked', p_capacity)
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace, 'member')
   where id = v_id and member_number = '';
  insert into public.billing_parties (member_id, workspace_id, courtesy, first_name, last_name, company,
                                      street, postal_code, city, subdivision, country_code, vat_id,
                                      legal_id, email, phone)
  select v_id, p_workspace, coalesce(v_party ->> 'courtesy', ''), coalesce(v_party ->> 'first_name', ''),
         coalesce(v_party ->> 'last_name', ''), coalesce(v_party ->> 'company', ''),
         coalesce(v_party ->> 'street', ''), coalesce(v_party ->> 'postal_code', ''),
         coalesce(v_party ->> 'city', ''), coalesce(v_party ->> 'subdivision', ''),
         upper(coalesce(v_party ->> 'country_code', '')), coalesce(v_party ->> 'vat_id', ''),
         coalesce(v_party ->> 'legal_id', ''), coalesce(v_party ->> 'email', ''),
         coalesce(v_party ->> 'phone', '');
  return v_id;
end
$function$;
revoke execute on function public.billing_customer_make(uuid, jsonb, text) from public, anon, authenticated;

-- billing_customer_create_v1: the way of the apps before 6 December 2026, and of a new customer from the code of another
-- business (link_new_record_by_code_v1). It asks for the switch like the newer one.
-- restates 0821
create or replace function public.billing_customer_create_v1(p_workspace uuid, p_party jsonb, p_capacity text default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.billing_manage_guard(p_workspace);
  perform public.require_feature(p_workspace, 'billingCustomers');
  return public.billing_customer_make(p_workspace, p_party, p_capacity);
end
$function$;
revoke execute on function public.billing_customer_create_v1(uuid, jsonb, text) from public, anon;

-- The newer way, which has asked by then, and the counterpart of a link take the inner one.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.billing_customer_create_once(uuid, jsonb, uuid, text)'::regprocedure),
    'public\.billing_customer_create_v1\(', 'public.billing_customer_make(');
  if v_def is null then
    raise exception '1404: billing_customer_create_once does not make its customer at exactly one place' using errcode = 'P0001';
  end if;
  execute v_def;
  v_def := pg_temp.place_replace(pg_get_functiondef('public.business_link_mirror(text, uuid, uuid, uuid, uuid, uuid, timestamptz, text, boolean)'::regprocedure),
    'public\.billing_customer_create_v1\(', 'public.billing_customer_make(');
  if v_def is null then
    raise exception '1404: business_link_mirror does not make its customer at exactly one place' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- billing_customer_create_once: a new customer, once the request is known not to be a repeated one. An order writes one only where the orders
-- are on, which rest on this switch; a file has a switch of its own (dataTakeOn) and names the request of its line
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.billing_customer_create_once(uuid, jsonb, uuid, text)'::regprocedure),
    $o$  if v_done is not null then return v_done; end if;$o$,
    $n$  if v_done is not null then return v_done; end if;
  if p_request_id::text is distinct from current_setting('deskilo.customer_from_file', true) then
    perform public.require_feature(p_workspace, 'billingCustomers');
  end if;$n$);
  if v_def is null then
    raise exception '1404: the billing_customer_create_once anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- take_on_write: the customer of one line of a file, named for this call only
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.take_on_write(public.take_on_rows)'::regprocedure),
    $o$      return (public.billing_customer_create_once(p_row.workspace_id, d, public.take_on_request(p_row), nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;$o$,
    $n$      perform set_config('deskilo.customer_from_file', public.take_on_request(p_row)::text, true);
      v_id := (public.billing_customer_create_once(p_row.workspace_id, d, public.take_on_request(p_row), nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;
      perform set_config('deskilo.customer_from_file', '', true);
      return v_id;$n$);
  if v_def is null then
    raise exception '1404: the take_on_write anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- save_customer_group_v1: a new group; the one that is there is still corrected
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.save_customer_group_v1(uuid, uuid, jsonb)'::regprocedure),
    $o$  v_code := btrim(coalesce(p_group ->> 'code', ''));$o$,
    $n$  if v_id is null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  v_code := btrim(coalesce(p_group ->> 'code', ''));$n$);
  if v_def is null then
    raise exception '1404: the save_customer_group_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_customer_group_v1: putting a customer into a group; taking them out goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_customer_group_v1(uuid, uuid, uuid)'::regprocedure),
    $o$  select * into v_member from public.members m$o$,
    $n$  if p_group_id is not null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  select * into v_member from public.members m$n$);
  if v_def is null then
    raise exception '1404: the set_customer_group_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- save_customer_address_v1: a new address; the one that is there is still corrected
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.save_customer_address_v1(uuid, uuid, uuid, jsonb)'::regprocedure),
    $o$  -- the customer is held until the end, so two saves of its addresses follow each other and the later default wins$o$,
    $n$  if nullif(p_address ->> 'id', '') is null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  -- the customer is held until the end, so two saves of its addresses follow each other and the later default wins$n$);
  if v_def is null then
    raise exception '1404: the save_customer_address_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_payment_credentials: the keys of a payment provider; clear_payment_provider takes them away
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_payment_credentials(uuid, text, jsonb)'::regprocedure),
    $o$  if v_clean = '{}'::jsonb then return; end if;$o$,
    $n$  if v_clean = '{}'::jsonb then return; end if;
  perform public.require_feature(p_workspace_id, 'onlinePayments');$n$);
  if v_def is null then
    raise exception '1404: the set_payment_credentials anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_dunning_rules: rules of its own for the reminders; going back to the usual ones goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_dunning_rules(uuid, jsonb)'::regprocedure),
    $p$update\s+public\.workspaces\s+set\s+dunning_rules\s+=\s+coalesce\(\s*p_rules,\s*'\{\}'::jsonb\s*\)$p$,
    $n$if coalesce(p_rules, '{}'::jsonb) <> '{}'::jsonb then
    perform public.require_feature(p_workspace_id, 'dunning');
  end if;
  update public.workspaces set dunning_rules = coalesce(p_rules, '{}'::jsonb)$n$);
  if v_def is null then
    raise exception '1404: the set_dunning_rules place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_invoice_pdf_template: words that are not stored yet, in whichever document or language. The value holds the place of the address
-- beside them, which the page of the legal identity writes under another switch and sends with the words as they are
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.set_invoice_pdf_template(uuid, jsonb)'::regprocedure),
    $p$update\s+public\.workspaces\s+set\s+invoice_pdf_template\s+=\s+p_template\s+where\s+id\s+=\s+p_workspace_id;$p$,
    $n$if not jsonb_path_query_array(p_template - 'address_window', 'strict $.** ? (@.type() == "string" && @ != "")')
         <@ (select jsonb_path_query_array(coalesce(w.invoice_pdf_template, '{}'::jsonb), 'strict $.** ? (@.type() == "string" && @ != "")')
               from public.workspaces w where w.id = p_workspace_id) then
    perform public.require_feature(p_workspace_id, 'invoicePdfTemplate');
  end if;
  update public.workspaces set invoice_pdf_template = p_template where id = p_workspace_id;$n$);
  if v_def is null then
    raise exception '1404: the set_invoice_pdf_template place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- request_payment_terms_change: terms of its own for one member; going back to the usual ones goes on, and a request that waits is decided
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.request_payment_terms_change(uuid, jsonb, text)'::regprocedure),
    $p$v_before\s+:=\s+public\.effective_payment_terms\(\s*p_member_id\s*\)\s+-\s+'source';$p$,
    $n$if v_after <> '{}'::jsonb then
    perform public.require_feature(v_member.workspace_id, 'memberPaymentTerms');
  end if;
  v_before := public.effective_payment_terms(p_member_id) - 'source';$n$);
  if v_def is null then
    raise exception '1404: the request_payment_terms_change place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- create_service_v1: a new service. A first class and a stock item rest on this switch themselves; an order to a supplier does not,
-- and makes its items where it is written
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_service_v1(uuid, uuid, jsonb)'::regprocedure),
    $o$  insert into public.services (workspace_id, name, price_cents, vat_rate_id, supply_class, description,$o$,
    $n$  if not public.feature_effective(p_workspace_id, 'purchaseOrders') then
    perform public.require_feature(p_workspace_id, 'services');
  end if;
  insert into public.services (workspace_id, name, price_cents, vat_rate_id, supply_class, description,$n$);
  if v_def is null then
    raise exception '1404: the create_service_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- record_service_charge_v1: what a member consumed, before its price is looked at
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.record_service_charge_v1(uuid, uuid, uuid, uuid, integer, text, integer)'::regprocedure),
    $o$  if v_done is not null then return v_done; end if;$o$,
    $n$  if v_done is not null then return v_done; end if;
  perform public.require_feature(p_workspace_id, 'services');$n$);
  if v_def is null then
    raise exception '1404: the record_service_charge_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- record_service_charge: the same for an app that calls it directly. Stated whole, because two patches stand on it: its
-- refusals keep their words and get the codes the app reads, and the rate is the one of the business's own day.
-- restates 0362: 16 of 77 lines change
CREATE OR REPLACE FUNCTION public.record_service_charge(p_workspace_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer, p_period text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_service public.services;
  v_unit int;
  v_period text;
  v_event_id uuid;
  v_vat numeric;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- #2137 -- or whoever holds manageServices, through a role.
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'services');
  if not exists (
    select 1 from public.members
    where id = p_subject_member_id and workspace_id = p_workspace_id and status = 'active'
  ) then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;

  select * into v_service from public.services
    where id = p_service_id and workspace_id = p_workspace_id;
  if v_service.id is null then
    perform public.refuse('DKG11', '{"field": "service", "reason": "unknown"}'::jsonb, 'unknown service');
  end if;
  if not v_service.active then
    perform public.refuse('DKG11', '{"field": "service", "reason": "archived"}'::jsonb, 'service is inactive');
  end if;
  if v_service.stock is not null and v_service.stock < p_quantity then
    perform public.refuse('DKG03', public.stock_short_facts(v_service.id, null, v_service.stock, p_quantity),
      format('out of stock: %s left', v_service.stock));
  end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > 999 then
    perform public.refuse('DKG11', '{"field": "quantity", "reason": "out_of_range"}'::jsonb, 'quantity must be between 1 and 999');
  end if;
  v_unit := coalesce(public.negotiated_item_price(p_subject_member_id, 'services', v_service.id), v_service.price_cents);
  v_period := coalesce(p_period, to_char(now(), 'YYYY-MM'));
  if v_period !~ '^\d{4}-\d{2}$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be YYYY-MM');
  end if;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(coalesce(v_service.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_service.id, 'vat_rate_id')), public.workspace_today(p_workspace_id)),
        public.workspace_default_vat_percent(p_workspace_id))
      into v_vat;
  else
    v_vat := 0;
  end if;

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'service_charge', 'submitted', v_actor.id, p_subject_member_id,
    jsonb_build_object(
      'service_id', v_service.id,
      'name', v_service.name,
      'price_cents', v_unit,
      'catalogue_price_cents', v_service.price_cents,
      'quantity', p_quantity,
      'amount_cents', v_unit * p_quantity,
      'vat_percent', v_vat,
      'period', v_period
    ),
    'pending'
  ) returning id into v_event_id;
  return v_event_id;
end;
$function$;
revoke execute on function public.record_service_charge(uuid, uuid, uuid, integer, text) from public, anon;

-- einvoice_require_own_account: a change of the customer's own service. set_einvoice_credentials calls it with what it is
-- about to store, after the right. The platform of the authority uses the same row without this switch, and the page sends
-- the customer's service back with it as it is stored.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.einvoice_require_own_account(uuid, text, jsonb)'::regprocedure),
    $o$  if coalesce(p_provider, v_provider) is distinct from 'fr_pa' then return; end if;$o$,
    $n$  if exists (select 1 from jsonb_each(p_config) n
              where starts_with(n.key, 'customer_') and n.value is distinct from v_old -> n.key) then
    perform public.require_feature(p_workspace_id, 'einvoiceCustomerDelivery');
  end if;
  if coalesce(p_provider, v_provider) is distinct from 'fr_pa' then return; end if;$n$);
  if v_def is null then
    raise exception '1404: the einvoice_require_own_account anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1404);
