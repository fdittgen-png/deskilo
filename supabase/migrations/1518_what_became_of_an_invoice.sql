-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- What became of an invoice that was sent to a linked business.
--
--   * At its link with a supplier the buyer switches on that this supplier is told when an invoice is refused, and whether it was
--     opened. Off from the start, set by whoever answers the inbox of bills.
--   * While it is on, a refusal in the inbox writes the day and the reason beside the delivery, at the seller. It is written for
--     whoever refused it in the knowledge that the supplier reads it (refuse_einvoice_v1); a refusal by an app of before, which does
--     not say so, is not told.
--   * What was told stays: after switching off, after the end of the link, and when the buyer is gone.
--   * While it is off every delivered invoice reads "handed_over", refused, opened or not. "unopened" is said only of an invoice that
--     was delivered after the switch was set, so that nothing of before can be concluded.
--   * Nothing says who refused, nor whether an invoice was booked, approved, matched or paid.
--   * Two invoices of one supplier with the same number, date and totals are one only when the due date, the lines and the accounts
--     do not differ either. Otherwise the second gets its own entry, which names what differs, and a person decides.
--
-- Refusals: DKN01 without the right to the inbox of bills, or an assistant; DKQ01 not a link of this business with a supplier; DKQ06 on
-- or off is missing; DKQ22 no_link the link is not confirmed; DK409 what the supplier reads has changed since the person was told.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- audience: all row readers of the side that owns the link (the other side has no access to the row)
alter table public.party_links
  add column tells_refusals_since timestamptz check (tells_refusals_since is null or subject_kind = 'supplier');
comment on column public.party_links.tells_refusals_since is
  'Since when this supplier is told that an invoice was refused, with the reason, and whether it was opened; null while it is told neither.';
-- audience: whoever reads the finances of the business
alter table public.einvoice_inbox
  add column opened_at timestamptz,
  add column same_number_as jsonb check (jsonb_typeof(same_number_as) = 'object');
comment on column public.einvoice_inbox.opened_at is 'When somebody of the business first opened this entry; null while nobody has.';
comment on column public.einvoice_inbox.same_number_as is
  'The earlier entry with the same number, date and totals this one is not a copy of: its issue_date and due_date, and what differs (due_date, lines, pay_to). Null where there is none.';
-- read through invoice_link_deliveries_v1 alone
alter table public.invoice_link_deliveries
  add column refused_on date,
  add column refused_reason text check (char_length(refused_reason) between 1 and 500),
  add constraint invoice_link_deliveries_refused check ((refused_on is null) = (refused_reason is null));
comment on table public.invoice_link_deliveries is
  'Which invoices reached a linked customer, and when: written by deliver_linked_invoice_v1. Of what the customer did it holds a refusal alone, where the customer tells it.';
comment on column public.invoice_link_deliveries.refused_on is 'The day the customer refused it, in the calendar of the seller, where the customer tells it.';
comment on column public.invoice_link_deliveries.refused_reason is 'The reason the customer gave, as plain text.';

-- A refusal is written into the seller's row by a member of the buyer: neither who that was nor the minute stays in it.
create or replace function public.invoice_link_refusal_unsigned() returns trigger language plpgsql set search_path = '' as $fn$
begin
  new.modified_by_user := old.modified_by_user;
  new.modified_datetime := old.modified_datetime;
  return new;
end;
$fn$;
revoke execute on function public.invoice_link_refusal_unsigned() from public, anon, authenticated;
-- by its name it runs after the stamp of the system columns
create trigger zzz_refusal_unsigned before update of refused_on on public.invoice_link_deliveries
  for each row execute function public.invoice_link_refusal_unsigned();

-- ── what the seller is told ─────────────────────────────────────────────────────────────────────────────

-- Since when the supplier of an entry is told of its refusal, or null where it is not: the entry was delivered by a link, that link
-- and the customer's link at the seller still stand, the buyer has it switched on, and the seller is not at rest.
create or replace function public.einvoice_entry_told_since(p_entry public.einvoice_inbox)
returns timestamptz language sql stable security definer set search_path = '' as $fn$
  select l.tells_refusals_since
    from public.party_links l
   where l.id = p_entry.link_id and l.workspace_id = p_entry.workspace_id and l.state = 'confirmed'
     and exists (select 1 from public.invoice_link_deliveries d join public.billing_party_links b on b.id = d.link_id
                  where d.invoice_id = p_entry.source_invoice_id and d.target_workspace_id = p_entry.workspace_id
                    and d.workspace_id = l.target_workspace_id and b.state = 'confirmed')
     and not exists (select 1 from public.businesses_at_rest r where r.workspace_id = l.target_workspace_id);
$fn$;
revoke execute on function public.einvoice_entry_told_since(public.einvoice_inbox) from public, anon, authenticated;

-- Refuses an entry of the inbox for p_reason, as reject_einvoice does. p_supplier_reads is what the person was told before the button:
-- where the supplier is told now and the person was not told so, or the other way round, nothing is refused (DK409).
create or replace function public.refuse_einvoice_v1(p_inbox_id uuid, p_reason text, p_supplier_reads boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_entry public.einvoice_inbox;
  v_told boolean;
begin
  select i.* into v_entry from public.einvoice_inbox i where i.id = p_inbox_id for update;
  if v_entry.id is null or public.mcp_is_delegated() or not public.has_permission(v_entry.workspace_id, 'approveExpenses') then
    raise exception 'unknown inbox document' using errcode = 'DKN01';
  end if;
  -- held to the end: switching off and ending the link come before this refusal or after it
  perform 1 from public.party_links l where l.id = v_entry.link_id for share;
  perform 1 from public.billing_party_links b join public.invoice_link_deliveries d on d.link_id = b.id
    where d.invoice_id = v_entry.source_invoice_id and d.target_workspace_id = v_entry.workspace_id for share of b;
  v_told := public.einvoice_entry_told_since(v_entry) is not null;
  if p_supplier_reads is distinct from v_told and v_entry.status = 'received' then
    raise exception 'whether the supplier reads the reason has changed' using errcode = 'DK409', detail = 'supplier_reads';
  end if;
  perform public.reject_einvoice(p_inbox_id, p_reason);
  if v_told then
    update public.invoice_link_deliveries d
       set refused_reason = btrim(p_reason),
           refused_on = (select (now() at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date from public.workspaces w where w.id = d.workspace_id)
     where d.invoice_id = v_entry.source_invoice_id and d.target_workspace_id = v_entry.workspace_id and d.refused_on is null;
  end if;
  return jsonb_build_object('supplier_reads', v_told);
end;
$fn$;
revoke execute on function public.refuse_einvoice_v1(uuid, text, boolean) from public, anon;
grant execute on function public.refuse_einvoice_v1(uuid, text, boolean) to authenticated;

-- Where each invoice of the business was delivered first and when, and what became of it, for whoever issues invoices; one that is
-- not in the answer was not delivered. state is refused, with the day and the reason, unopened, or handed_over, which says no more
-- than that. A business that is gone is named as the invoice names its customer.
drop function if exists public.invoice_link_deliveries_v1(uuid);
-- restates 1455: what became of it, beside the business
create or replace function public.invoice_link_deliveries_v1(p_workspace_id uuid)
returns table (invoice_id uuid, delivered_at timestamptz, business_id uuid, business text, state text, refused_on date, refused_reason text)
language plpgsql stable security definer set search_path = '' as $fn$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select distinct on (d.invoice_id) d.invoice_id, d.delivered_at, d.target_workspace_id, coalesce(w.name, i.member_name),
         case when d.refused_on is not null then 'refused'
              when exists (select 1 from public.einvoice_inbox e
                            where e.workspace_id = d.target_workspace_id and e.source_invoice_id = d.invoice_id
                              and e.status = 'received' and e.opened_at is null
                              and public.einvoice_entry_told_since(e) <= d.delivered_at) then 'unopened'
              else 'handed_over' end, d.refused_on, d.refused_reason
    from public.invoice_link_deliveries d join public.invoices i on i.id = d.invoice_id
    left join public.workspaces w on w.id = d.target_workspace_id
   where d.workspace_id = p_workspace_id
   order by d.invoice_id, d.delivered_at, d.id;
end;
$fn$;
revoke execute on function public.invoice_link_deliveries_v1(uuid) from public, anon;
grant execute on function public.invoice_link_deliveries_v1(uuid) to authenticated;

-- ── the setting ─────────────────────────────────────────────────────────────────────────────────────────

-- Whether the caller sets what a supplier is told of its invoices: whoever answers the inbox of bills, never an assistant.
create or replace function public.may_tell_supplier_refusals(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select not public.mcp_is_delegated() and coalesce((public.einvoice_inbox_rights(p_workspace_id)).linked, false);
$fn$;
revoke execute on function public.may_tell_supplier_refusals(uuid) from public, anon, authenticated;

-- Switches on or off that the supplier of the own link p_link_id is told when an invoice is refused, and whether it was opened. On
-- again changes nothing. Off is possible whatever became of the link. Answers the setting as the list of links tells it.
create or replace function public.set_supplier_told_of_refusals_v1(p_workspace_id uuid, p_link_id uuid, p_on boolean, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_link public.party_links;
begin
  perform public.interworkspace_request(p_request_id);
  if public.has_permission(p_workspace_id, 'approveExpenses') is not true or not public.may_tell_supplier_refusals(p_workspace_id) then
    raise exception 'what a supplier is told is settled by whoever answers the inbox of bills' using errcode = 'DKN01';
  end if;
  if p_on is null then raise exception 'on or off is required' using errcode = 'DKQ06', detail = 'on'; end if;
  select l.* into v_link from public.party_links l
   where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier' for update;
  if v_link.id is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  if p_on and v_link.state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  update public.party_links l set tells_refusals_since = case when p_on then now() end
   where l.id = p_link_id and (l.tells_refusals_since is not null) <> p_on;
  return jsonb_build_object('link_id', p_link_id, 'tells_refusals', p_on);
end;
$fn$;
revoke execute on function public.set_supplier_told_of_refusals_v1(uuid, uuid, boolean, uuid) from public, anon;
grant execute on function public.set_supplier_told_of_refusals_v1(uuid, uuid, boolean, uuid) to authenticated;

-- ── two invoices with one number ────────────────────────────────────────────────────────────────────────

-- The lines of an invoice as two are compared by: what each costs before tax, its quantity and, of a file, its text; of the file where
-- there is one, else of the lines a linked business sent. Null where there are none or they cannot be read.
create or replace function public.einvoice_lines_compared(p_xml text, p_lines jsonb)
returns jsonb language plpgsql stable set search_path = '' as $fn$
begin
  if p_xml is null then
    return (select jsonb_agg(jsonb_build_object('net', abs((l ->> 'net_cents')::bigint), 'quantity', abs((l ->> 'quantity')::numeric))
                             order by abs((l ->> 'net_cents')::bigint), abs((l ->> 'quantity')::numeric))
              from jsonb_array_elements(p_lines) l);
  end if;
  return (
    select jsonb_agg(jsonb_build_object('net', x.net, 'quantity', x.quantity, 'text', x.said) order by x.net, x.quantity, x.said collate "C")
      from (select abs(round(btrim(t.net)::numeric * 100))::bigint as net, abs(trim_scale(btrim(t.quantity)::numeric)) as quantity,
                   lower(btrim(regexp_replace(t.said, '\s+', ' ', 'g'))) as said
              from xmltable('//*[local-name()="InvoiceLine" or local-name()="CreditNoteLine" or local-name()="IncludedSupplyChainTradeLineItem"]'
                            passing xmlparse(document p_xml) columns
                            net text path 'string((./*[local-name()="LineExtensionAmount"] | .//*[local-name()="LineTotalAmount"])[1])',
                            quantity text path 'string((./*[local-name()="InvoicedQuantity" or local-name()="CreditedQuantity"] | .//*[local-name()="BilledQuantity"])[1])',
                            said text path 'string((./*[local-name()="Item"]/*[local-name()="Name"] | ./*[local-name()="SpecifiedTradeProduct"]/*[local-name()="Name"])[1])') t) x);
exception when data_exception or internal_error then
  return null;
end;
$fn$;
revoke execute on function public.einvoice_lines_compared(text, jsonb) from public, anon, authenticated;

-- Whether two invoices have other lines, each side as einvoice_lines_compared gives it. A side that names none says nothing. The text
-- counts between two files; beside the lines of a linked business it does not, as a file may name them in another language, and there
-- a file that states one piece at the price of all, or a cent of rounding, is the same line.
create or replace function public.einvoice_lines_differ(p_one jsonb, p_other jsonb)
returns boolean language sql immutable set search_path = '' as $fn$
  select coalesce(jsonb_array_length(p_one) <> jsonb_array_length(p_other) or exists (
    select 1 from jsonb_array_elements(p_one) with ordinality a(l, n) join jsonb_array_elements(p_other) with ordinality b(l, n) using (n)
     where case when a.l ? 'text' and b.l ? 'text' then a.l <> b.l
                else abs((a.l ->> 'net')::bigint - (b.l ->> 'net')::bigint) > 1
                     or (a.l ->> 'quantity')::numeric <> (b.l ->> 'quantity')::numeric
                        and 1 <> case when a.l ? 'text' then (a.l ->> 'quantity')::numeric else (b.l ->> 'quantity')::numeric end end), false);
$fn$;
revoke execute on function public.einvoice_lines_differ(jsonb, jsonb) from public, anon, authenticated;

-- What differs between an entry and an invoice that comes with the same number, date and totals: due_date, lines and pay_to, in that
-- order. The invoice is a file (p_xml) or what a linked business sent (p_lines, p_pay_to). What one side does not say is no difference,
-- except with p_whole, which asks whether the two are the same in everything.
create or replace function public.einvoice_inbox_differs(p_entry public.einvoice_inbox, p_due_date date, p_xml text, p_lines jsonb, p_pay_to jsonb,
  p_whole boolean)
returns text[] language sql stable set search_path = '' as $fn$
  select array_remove(array[
      case when p_entry.due_date <> p_due_date or p_whole and p_entry.due_date is distinct from p_due_date then 'due_date' end,
      case when public.einvoice_lines_differ(o.lines, n.lines) or p_whole and (o.lines is null) <> (n.lines is null) then 'lines' end,
      case when o.accounts <> n.accounts and (p_whole or o.accounts <> '{}' and n.accounts <> '{}') then 'pay_to' end], null)
    from (select public.einvoice_lines_compared(p_entry.source_xml, p_entry.lines) as lines, public.einvoice_entry_accounts(p_entry) as accounts) o
   cross join (select public.einvoice_lines_compared(p_xml, p_lines) as lines,
                      case when p_xml is null then public.einvoice_pay_to_accounts(p_pay_to) else public.einvoice_file_accounts(p_xml) end as accounts) n;
$fn$;
revoke execute on function public.einvoice_inbox_differs(public.einvoice_inbox, date, text, jsonb, jsonb, boolean) from public, anon, authenticated;

-- The first entry an invoice has the number, date and totals of without being the same, as einvoice_inbox.same_number_as holds it; null
-- where there is none.
create or replace function public.einvoice_same_number_as(p_workspace_id uuid, p_parsed jsonb, p_supplier_id uuid, p_due_date date, p_xml text,
  p_lines jsonb, p_pay_to jsonb)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('issue_date', e.issue_date, 'due_date', e.due_date, 'differs', to_jsonb(d.differs))
    from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, p_supplier_id) e
   cross join lateral (select public.einvoice_inbox_differs(e, p_due_date, p_xml, p_lines, p_pay_to, false) as differs) d
   where public.einvoice_inbox_same_content(e, p_parsed) and d.differs <> '{}'
   order by e.created_datetime, e.id limit 1;
$fn$;
revoke execute on function public.einvoice_same_number_as(uuid, jsonb, uuid, date, text, jsonb, jsonb) from public, anon, authenticated;

-- Whether a file is a copy of what the inbox has: an entry with its number is the same in everything. True too where the inbox has no
-- entry with that number, as what else is known by it, a bill somebody typed, has nothing more to compare.
create or replace function public.einvoice_file_is_copy(p_workspace_id uuid, p_xml text, p_parsed jsonb)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select coalesce(bool_or(public.einvoice_inbox_same_content(e, p_parsed)
                          and public.einvoice_inbox_differs(e, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null, true) = '{}'), true)
    from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null) e;
$fn$;
revoke execute on function public.einvoice_file_is_copy(uuid, text, jsonb) from public, anon, authenticated;

-- ── who uses it ─────────────────────────────────────────────────────────────────────────────────────────

-- The inbox compares by all of it, an entry that is read counts as opened and says whether its supplier is told, and the list of links
-- says the setting to the side that has it.
do $do$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    (1, 'public.einvoice_inbox_entry_v1(uuid)', $a$ STABLE SECURITY DEFINER$a$, $n$ SECURITY DEFINER$n$),
    (2, 'public.einvoice_inbox_entry_v1(uuid)', $a$  return jsonb_build_object($a$, $n$  -- a business at rest reads and writes nothing
  if v.opened_at is null and not exists (select 1 from public.businesses_at_rest r where r.workspace_id = v.workspace_id) then
    update public.einvoice_inbox i set opened_at = now() where i.id = v.id and i.opened_at is null;
  end if;
  return jsonb_build_object($n$),
    (3, 'public.einvoice_inbox_entry_v1(uuid)', $a$'check_reasons', to_jsonb(v.check_reasons),$a$, $n$'check_reasons', to_jsonb(v.check_reasons),
    'same_number_as', v.same_number_as, 'supplier_reads_refusal', v.status = 'received' and public.einvoice_entry_told_since(v) is not null,$n$),
    (4, 'public.party_links_v1(uuid, text)', $a$public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)$a$,
      $n$public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)
                               || jsonb_build_object('tells_refusals', l.tells_refusals_since is not null,
                                    'can_tell_refusals', public.may_tell_supplier_refusals(p_workspace_id))$n$),
    (5, 'public.einvoice_inbox_put_linked(public.invoices, uuid, uuid)', $a$     and (e.supplier_id = v_supplier.id
$a$, $n$     and not public.einvoice_inbox_differs(e, p_invoice.due_on, null, v_lines, v_pay_to, false) && '{due_date,lines}'
     and (e.supplier_id = v_supplier.id
$n$),
    (6, 'public.einvoice_inbox_put_linked(public.invoices, uuid, uuid)', $a$gross_cents, check_reasons)
  values$a$, $n$gross_cents, same_number_as, check_reasons)
  values$n$),
    (7, 'public.einvoice_inbox_put_linked(public.invoices, uuid, uuid)', $a$v_supplier.id, v_net, v_gross - v_net, v_gross,
$a$, $n$v_supplier.id, v_net, v_gross - v_net, v_gross,
     public.einvoice_same_number_as(p_buyer, v_doc, v_supplier.id, p_invoice.due_on, null, v_lines, v_pay_to),
$n$),
    (8, 'public.einvoice_inbox_take(uuid, text, text, jsonb, boolean)', $a$public.einvoice_inbox_same_content(e, p_parsed)
$a$, $n$public.einvoice_inbox_same_content(e, p_parsed)
     and not public.einvoice_inbox_differs(e, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null, false) && '{due_date,lines}'
$n$),
    (9, 'public.einvoice_inbox_take(uuid, text, text, jsonb, boolean)', $a$    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
$a$, $n$    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
    -- the same number alone makes no copy: what differs in anything waits for a person
    if outcome = 'already_here' and not public.einvoice_file_is_copy(p_workspace_id, p_xml, p_parsed) then outcome := null; end if;
$n$),
    (10, 'public.einvoice_inbox_take(uuid, text, text, jsonb, boolean)', $a$net_cents, tax_cents, gross_cents, check_reasons)$a$,
      $n$net_cents, tax_cents, gross_cents, same_number_as, check_reasons)$n$),
    (11, 'public.einvoice_inbox_take(uuid, text, text, jsonb, boolean)', $a$(p_parsed ->> 'gross_cents')::bigint,
     array_remove($a$, $n$(p_parsed ->> 'gross_cents')::bigint,
     public.einvoice_same_number_as(p_workspace_id, p_parsed, null, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null),
     array_remove($n$)) x(n, fn, old, new) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(r.fn::regprocedure), r.old, r.new);
    if v_def is null then raise exception '% has no such place (%)', r.fn, r.n using errcode = 'DKX01'; end if;
    execute v_def;
  end loop;
end
$do$;

select public.set_deskilo_schema_version(1518);
