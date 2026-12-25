-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new columns, one new table, new functions; an app of the last release lists a delivered invoice like any other entry)
--
-- An invoice reaches a customer that is a linked business of this installation as an entry of its inbox.
--
--   * einvoice_inbox takes the origin 'linked': the invoice as issued, with its lines, and no file.
--   * deliver_linked_invoice_v1 delivers one issued invoice. It answers {state: 'delivered'}, or {state: 'not_delivered',
--     reason}: 'no_link' (the two are not linked both ways), 'no_purchases' (the buyer takes no invoices here), 'copy' (a copy
--     of a business delivers nothing to a live one).
--   * invoice_link_deliveries keeps at the seller what was delivered; invoice_link_deliveries_v1 reads it.
--   * One invoice that comes from the seller and as a file is one entry, whichever is first.
--   * einvoice_inbox_entry_v1 reads one entry with what a purchase of it needs: the supplier, the order it names, the bill a
--     credit note lowers, and whether the account to pay to is the one of this supplier's last bill.
--   * take_over_einvoice_v1 makes one draft of an entry and links it, however many ask. A delivered entry in a
--     draft or waiting purchase is not rejected or matched otherwise; the approval matches those that were in it when it was
--     handed in. my_waiting_v1 counts the delivered entries for whoever may see and decide them.
--
-- Nothing is posted, approved or paid here: a person of the buyer decides.

-- ── the entry ───────────────────────────────────────────────────────────────────────────────────────────

-- audience: all row readers
alter table public.einvoice_inbox
  add column origin text not null default 'file' check (origin in ('file', 'linked')),
  add column source_invoice_id uuid,
  add column link_id uuid,
  add column lines jsonb check (jsonb_typeof(lines) = 'array'),
  add column pay_to jsonb check (jsonb_typeof(pay_to) = 'object'),
  add column credited_number text check (char_length(credited_number) <= 200),
  add column credited_invoice_id uuid,
  add column order_reference text check (char_length(order_reference) <= 120),
  add column check_reasons text[] not null default '{}' check (check_reasons <@ array['same_number', 'tax_number', 'pay_to']);
alter table public.einvoice_inbox alter column source_xml drop not null;
alter table public.einvoice_inbox alter column syntax drop not null;
alter table public.einvoice_inbox alter column document_hash drop not null;
alter table public.einvoice_inbox
  add constraint einvoice_inbox_file_has_original
    check (origin <> 'file' or (source_xml is not null and syntax is not null and document_hash is not null)),
  -- the original, its syntax and its hash come together
  add constraint einvoice_inbox_original_whole
    check ((source_xml is null) = (document_hash is null) and (source_xml is null) = (syntax is null)),
  add constraint einvoice_inbox_linked_has_source
    check (origin <> 'linked' or (source_invoice_id is not null and link_id is not null and lines is not null));
-- a delivered entry is matched by an expense or by an approved bill it is in; one that came as a file by an expense alone
alter table public.einvoice_inbox
  drop constraint einvoice_inbox_check,
  add constraint einvoice_inbox_matched_by
    check ((matched_event_id is null or status = 'matched')
           and (status <> 'matched' or matched_event_id is not null or source_invoice_id is not null));
create unique index einvoice_inbox_one_per_source on public.einvoice_inbox (workspace_id, source_invoice_id)
  where source_invoice_id is not null;

comment on column public.einvoice_inbox.origin is
  'How the entry came first: ''file'' (uploaded, or from the platform) or ''linked'' (from a linked business). With a source_invoice_id and an original it came both ways.';
comment on column public.einvoice_inbox.source_invoice_id is 'The invoice at the seller. No foreign key: the seller''s rows live and go without this one.';
comment on column public.einvoice_inbox.link_id is 'The link of this business''s supplier to the seller (party_links) at the delivery. No foreign key, for the same reason.';
comment on column public.einvoice_inbox.lines is
  'The lines as issued: kind, text, item_code, quantity, unit, unit_price (net), discount, vat_percent, net_cents, tax_cents, supply (''goods'' or ''service'').';
comment on column public.einvoice_inbox.pay_to is 'The account the invoice asks to pay to, as it was issued.';
comment on column public.einvoice_inbox.credited_number is 'Of a credit note: the number of the invoice it lowers.';
comment on column public.einvoice_inbox.credited_invoice_id is 'Of a credit note: that invoice at the seller, the source_invoice_id of its entry here.';
comment on column public.einvoice_inbox.order_reference is 'The order or the reference of the buyer that the invoice states.';
comment on column public.einvoice_inbox.check_reasons is
  'What a person has to look at: ''same_number'' (an earlier entry has the number, and it is not known to be the same invoice), ''tax_number'' (the invoice states another tax number than the supplier''s record), ''pay_to'' (the file and the invoice of the linked business do not name the same account).';

-- ── what was delivered, at the seller ───────────────────────────────────────────────────────────────────

create table public.invoice_link_deliveries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  invoice_id uuid not null references public.invoices(id) on delete cascade,
  link_id uuid not null,
  request_id uuid not null,
  delivered_at timestamptz not null default now(),
  unique (invoice_id, link_id),
  unique (workspace_id, request_id)
);
select public.ensure_system_columns('invoice_link_deliveries');
select public.ensure_table_guards('public.invoice_link_deliveries', array['issueInvoices']);
-- read through invoice_link_deliveries_v1 alone
revoke all on public.invoice_link_deliveries from public, anon, authenticated;
comment on table public.invoice_link_deliveries is
  'Which invoices reached a linked customer, and when: written by deliver_linked_invoice_v1, says nothing of what the customer did.';
comment on column public.invoice_link_deliveries.link_id is 'The customer''s link (billing_party_links) it was delivered by.';

-- When each invoice of the business was delivered to its linked customer, for whoever issues invoices; one that is
-- not in the answer was not delivered.
create or replace function public.invoice_link_deliveries_v1(p_workspace_id uuid)
returns table (invoice_id uuid, delivered_at timestamptz)
language plpgsql stable security definer set search_path = '' as $fn$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select d.invoice_id, max(d.delivered_at) from public.invoice_link_deliveries d
   where d.workspace_id = p_workspace_id group by d.invoice_id;
end;
$fn$;
revoke execute on function public.invoice_link_deliveries_v1(uuid) from public, anon;
grant execute on function public.invoice_link_deliveries_v1(uuid) to authenticated;

-- ── one invoice, one entry ──────────────────────────────────────────────────────────────────────────────

-- The entries of a business that have the number of this document and may be of the same supplier: by its record, or by a
-- tax number the document, the entry or the record states. A name never counts. Whether two are one invoice is asked apart.
create or replace function public.einvoice_inbox_same_number(p_workspace_id uuid, p_parsed jsonb, p_supplier_id uuid)
returns setof public.einvoice_inbox language sql stable security definer set search_path = '' as $fn$
  select i.*
    from public.einvoice_inbox i
    left join public.suppliers s on s.id = i.supplier_id
    left join public.suppliers own on own.id = p_supplier_id and own.workspace_id = p_workspace_id
   where i.workspace_id = p_workspace_id
     and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = upper(regexp_replace(p_parsed ->> 'number', '\s', '', 'g'))
     and (i.supplier_id = p_supplier_id
          or public.einvoice_company_keys(array[i.supplier_vat_id, s.tax_id_entered, s.tax_identifier], '{}')
             && public.einvoice_company_keys(array[p_parsed ->> 'supplier_vat_id', own.tax_id_entered, own.tax_identifier], '{}'));
$fn$;
revoke execute on function public.einvoice_inbox_same_number(uuid, jsonb, uuid) from public, anon, authenticated;

-- Whether this VAT number is the tax identifier on the business's own record of this supplier, and on no other of its records.
create or replace function public.supplier_record_has_tax_number(p_workspace_id uuid, p_supplier_id uuid, p_vat_id text)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select count(*) filter (where s.id = p_supplier_id) = 1 and count(*) = 1
    from public.suppliers s
   where s.workspace_id = p_workspace_id and s.tax_identifier <> ''
     and s.tax_identifier = public.supplier_tax_identifier(p_vat_id) ->> 'value';
$fn$;
revoke execute on function public.supplier_record_has_tax_number(uuid, uuid, text) from public, anon, authenticated;

-- One account to pay to in the form in which two are compared: capitals without spaces; an IBAN alone, any other number
-- followed by a space and the code of its bank when one is named. Null without a number.
create or replace function public.einvoice_account_form(p_number text, p_bank text)
returns text language sql immutable set search_path = '' as $fn$
  select case when a.iban ~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$' then a.iban
              when a.number <> '' then concat_ws(' ', a.number, nullif(a.bank, '')) end
    from (select upper(regexp_replace(p_number, '[\s-]', '', 'g')) as iban, upper(regexp_replace(p_number, '\s', '', 'g')) as number,
                 upper(regexp_replace(p_bank, '[\s-]', '', 'g')) as bank) a;
$fn$;
revoke execute on function public.einvoice_account_form(text, text) from public, anon, authenticated;

-- The accounts to pay to that a file names in their own elements, UBL's PayeeFinancialAccount or CII's
-- PayeePartyCreditorFinancialAccount, each with the bank named beside it, as einvoice_account_form writes them. Where CII
-- names a bank by its BIC and by a clearing number, the number counts. None is an empty list, null a file that cannot be read.
create or replace function public.einvoice_file_accounts(p_xml text)
returns text[] language plpgsql stable set search_path = '' as $fn$
begin
  return (
    select coalesce(array_agg(distinct a.said collate "C") filter (where a.said is not null), '{}')
      from (select public.einvoice_account_form(x.id, coalesce(nullif(x.branch, ''), nullif(x.institution, ''), nullif(x.clearing, ''), x.bic)) as said
              from xmltable('//*[local-name()="PayeeFinancialAccount"]/*[local-name()="ID"]
                             | //*[local-name()="PayeePartyCreditorFinancialAccount"]/*[local-name()="IBANID" or local-name()="ProprietaryID"]'
                            passing xmlparse(document p_xml) columns id text path 'string(.)',
                            branch text path 'string(../*[local-name()="FinancialInstitutionBranch"]/*[local-name()="ID"])',
                            institution text path 'string(../*[local-name()="FinancialInstitutionBranch"]/*[local-name()="FinancialInstitution"]/*[local-name()="ID"])',
                            clearing text path 'string(../../*[local-name()="PayeeSpecifiedCreditorFinancialInstitution"]/*[local-name()!="BICID" and substring(local-name(), string-length(local-name()) - 1)="ID"])',
                            bic text path 'string(../../*[local-name()="PayeeSpecifiedCreditorFinancialInstitution"]/*[local-name()="BICID"])') x) a);
exception when data_exception or internal_error then
  return null;
end;
$fn$;
revoke execute on function public.einvoice_file_accounts(text) from public, anon, authenticated;

-- The accounts an invoice as issued asks to pay to, in the same form: the bank is its bank code, or its BIC when it states
-- no code. None is an empty list.
create or replace function public.einvoice_pay_to_accounts(p_pay_to jsonb)
returns text[] language sql immutable set search_path = '' as $fn$
  select coalesce(array_agg(distinct a.said collate "C") filter (where a.said is not null), '{}')
    from (select public.einvoice_account_form(p_pay_to ->> k, coalesce(nullif(p_pay_to ->> 'bank_code', ''), p_pay_to ->> 'bic')) as said
            from unnest(array['iban', 'qr_iban', 'account_number']) k) a;
$fn$;
revoke execute on function public.einvoice_pay_to_accounts(jsonb) from public, anon, authenticated;

-- Whether a file and an invoice agree on the account to pay to: neither names one, or every account of the file is one of
-- the invoice's, a number that is no IBAN with the same bank. A file that cannot be read agrees with nothing.
create or replace function public.einvoice_file_agrees_on_account(p_xml text, p_pay_to jsonb)
returns boolean language sql stable set search_path = '' as $fn$
  select coalesce(f.accounts <@ i.accounts and (f.accounts = '{}') = (i.accounts = '{}'), false)
    from (select public.einvoice_file_accounts(p_xml) as accounts) f
   cross join (select public.einvoice_pay_to_accounts(p_pay_to) as accounts) i;
$fn$;
revoke execute on function public.einvoice_file_agrees_on_account(text, jsonb) from public, anon, authenticated;

-- Whether an entry says what this document says: a credit note or not, its day, currency and totals.
create or replace function public.einvoice_inbox_same_content(p_entry public.einvoice_inbox, p_parsed jsonb)
returns boolean language sql immutable set search_path = '' as $fn$
  select (p_entry.document_type in ('381', '396', '261')) = (coalesce(p_parsed ->> 'document_type', '380') in ('381', '396', '261'))
     and p_entry.issue_date = (p_parsed ->> 'issue_date')::date
     and p_entry.currency = p_parsed ->> 'currency'
     and p_entry.net_cents = (p_parsed ->> 'net_cents')::bigint
     and p_entry.tax_cents = (p_parsed ->> 'tax_cents')::bigint
     and p_entry.gross_cents = (p_parsed ->> 'gross_cents')::bigint;
$fn$;
revoke execute on function public.einvoice_inbox_same_content(public.einvoice_inbox, jsonb) from public, anon, authenticated;

-- The one way of a file into einvoice_inbox, by hand (ingest_einvoice) or from a delivery (p_compare: set aside what names
-- another company or is here already). outcome: 'stored', 'known' (the same bytes), or why it was not stored. The file of an
-- invoice that a linked business delivered before becomes the original of that entry, when its VAT number is the one on the
-- business's own record of the entry's supplier. A rejected entry, and a matched one with another account to pay to, stay as
-- they are. Any other file is an entry of its own.
-- restates 1374
create or replace function public.einvoice_inbox_take(
  p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb, p_compare boolean, out inbox_id uuid, out outcome text)
language plpgsql security definer set search_path = '' as $fn$
declare
  v_hash text := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
  v_linked public.einvoice_inbox;
  v_agrees boolean := true;
begin
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  if p_parsed is null or jsonb_typeof(p_parsed) <> 'object' then
    raise exception 'the parsed invoice is missing' using errcode = 'DKI16', detail = 'nothing_read';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_workspace_id::text, 0));
  select i.id into inbox_id from public.einvoice_inbox i where i.workspace_id = p_workspace_id and i.document_hash = v_hash;
  if inbox_id is not null then
    outcome := 'known';
    return;
  end if;
  if (p_parsed ->> 'gross_cents')::bigint is distinct from
     (p_parsed ->> 'net_cents')::bigint + (p_parsed ->> 'tax_cents')::bigint then
    outcome := 'totals_differ';
    return;
  end if;
  select e.* into v_linked from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null) e
   where e.source_xml is null and public.einvoice_inbox_same_content(e, p_parsed)
     and public.supplier_record_has_tax_number(p_workspace_id, e.supplier_id, p_parsed ->> 'supplier_vat_id')
   order by e.id limit 1;
  if v_linked.id is not null then
    -- a decision taken at this moment is waited for
    select i.* into v_linked from public.einvoice_inbox i where i.id = v_linked.id for update;
    v_agrees := public.einvoice_file_agrees_on_account(p_xml, v_linked.pay_to);
    if v_linked.status = 'rejected' or v_linked.status = 'matched' and not v_agrees then v_linked := null; end if;
  end if;
  if p_compare then
    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
    -- here already as the linked business's own delivery: this file is its original
    if outcome is not null and not (outcome = 'already_here' and v_linked.id is not null) then return; end if;
  end if;
  outcome := 'stored';
  if v_linked.id is not null then
    -- a matched entry gains its original and nothing else
    update public.einvoice_inbox set syntax = p_syntax, source_xml = p_xml, document_hash = v_hash,
           check_reasons = case when status = 'received' and not v_agrees
                                then array_append(check_reasons, 'pay_to') else check_reasons end
     where id = v_linked.id;
    inbox_id := v_linked.id;
    return;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, syntax, document_hash, source_xml, document_type, invoice_number, issue_date, due_date, currency,
     supplier_name, supplier_vat_id, supplier_endpoint, net_cents, tax_cents, gross_cents, check_reasons)
  values
    (p_workspace_id, p_syntax, v_hash, p_xml, coalesce(nullif(p_parsed ->> 'document_type', ''), '380'),
     p_parsed ->> 'number', (p_parsed ->> 'issue_date')::date, nullif(p_parsed ->> 'due_date', '')::date,
     p_parsed ->> 'currency', p_parsed ->> 'supplier_name', coalesce(p_parsed ->> 'supplier_vat_id', ''),
     coalesce(p_parsed ->> 'supplier_endpoint', ''), (p_parsed ->> 'net_cents')::bigint,
     (p_parsed ->> 'tax_cents')::bigint, (p_parsed ->> 'gross_cents')::bigint,
     array_remove(array[
       case when exists (select 1 from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null)) then 'same_number' end,
       case when not v_agrees then 'pay_to' end], null))
  returning id into inbox_id;
  perform public.supplier_link_source('einvoice_inbox', inbox_id);
end;
$fn$;
revoke execute on function public.einvoice_inbox_take(uuid, text, text, jsonb, boolean) from public, anon, authenticated;

-- Why a document the platform handed over is set aside: 'other_company' (it names another buyer), 'already_here' (an entry that
-- came as a file, or a purchase, has its supplier and number), or null. An entry a linked business delivered counts by the
-- tax number of its supplier's record, and once it has a file.
-- restates 1374
create or replace function public.einvoice_aside_reason(p_workspace_id uuid, p_parsed jsonb)
returns text language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_supplier text[] := public.einvoice_company_keys(array[p_parsed ->> 'supplier_vat_id'], '{}');
  v_number text := upper(regexp_replace(p_parsed ->> 'number', '\s', '', 'g'));
begin
  if not public.einvoice_own_company_v1(p_workspace_id, p_parsed ->> 'buyer_vat_id', p_parsed ->> 'buyer_legal_id') then
    return 'other_company';
  end if;
  if exists (select 1 from public.einvoice_inbox i
              left join public.suppliers r on r.id = i.supplier_id
              where i.workspace_id = p_workspace_id and i.source_xml is not null
                and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = v_number
                and public.einvoice_company_keys(case when i.origin = 'linked' then array[r.tax_id_entered, r.tax_identifier]
                                                      else array[i.supplier_vat_id] end, '{}') && v_supplier)
     or exists (select 1 from public.purchase_documents d
                  join public.suppliers s on s.workspace_id = d.workspace_id and s.id = d.supplier_id
                 where d.workspace_id = p_workspace_id and upper(regexp_replace(d.original_reference, '\s', '', 'g')) = v_number
                   and public.einvoice_company_keys(array[s.tax_id_entered, s.tax_identifier], '{}') && v_supplier) then
    return 'already_here';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.einvoice_aside_reason(uuid, jsonb) from public, anon, authenticated;

-- ── the invoice as issued ───────────────────────────────────────────────────────────────────────────────

-- The lines of an issued invoice as its buyer reads them: what was charged, not what was paid on it. A credit note's
-- amounts are positive, as in the file of one. Where a line froze no net amount, its gross is split at its own rate, as
-- the invoice's totals were.
create or replace function public.linked_invoice_lines(p_invoice public.invoices)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', coalesce(x.l ->> 'kind', ''), 'text', coalesce(x.l ->> 'label', ''),
           'item_code', coalesce(x.c ->> 'item_code', x.l ->> 'item_code', ''),
           'quantity', x.qty, 'unit', coalesce(nullif(x.c #>> '{unit,label}', ''), x.c #>> '{unit,code}', ''),
           'unit_price', case when x.c #>> '{unit_price,basis}' = 'net'
                              then trim_scale((x.c #>> '{unit_price,amount}')::numeric
                                              / coalesce(nullif((x.c #>> '{unit_price,base_quantity}')::numeric, 0), 1))
                              else trim_scale(round(x.net / 100.0 / coalesce(nullif(abs(x.qty), 0), 1), 6)) end,
           'discount', coalesce(x.c -> 'discount', x.l -> 'discount'),
           'vat_percent', x.pct, 'net_cents', x.net, 'tax_cents', x.gross - x.net,
           'supply', case when coalesce(x.c ->> 'supply', x.l ->> 'supply') = 'goods' then 'goods' else 'service' end)
         order by x.n), '[]'::jsonb)
    from (
      select z.n, z.l, z.l -> 'commercial' as c, a.pct,
             coalesce(nullif(z.l #>> '{commercial,quantity}', '')::numeric, nullif(z.l ->> 'quantity', '')::numeric, 1) as qty,
             abs(a.gross) as gross,
             abs(coalesce((z.l #>> '{commercial,amounts,net_minor}')::bigint, round(a.gross * 100.0 / (100 + a.pct))::bigint)) as net
        from jsonb_array_elements(p_invoice.lines) with ordinality z(l, n)
       cross join lateral (select (z.l ->> 'amount_cents')::bigint as gross, coalesce((z.l ->> 'vat_percent')::numeric, 0) as pct) a
       where p_invoice.credit_of_invoice_id is not null or a.gross > 0 or a.pct > 0) x;
$fn$;
revoke execute on function public.linked_invoice_lines(public.invoices) from public, anon, authenticated;

-- Puts an issued invoice into the inbox of the linked buyer, once. The supplier of a linked invoice is the one the link
-- names; a tax number the invoice states is compared with that record and never chooses one. An entry of that supplier that
-- a file made of the same invoice takes the lines while it is open, and its file stays the evidence. One that is matched and
-- agrees on the account and the tax number is this invoice: nothing changes. Beside any other decided entry the invoice is
-- an entry of its own. What does not agree is marked in check_reasons. The caller holds the pair
-- lock and the links; p_link_id is the link of the buyer's supplier.
create or replace function public.einvoice_inbox_put_linked(p_invoice public.invoices, p_buyer uuid, p_link_id uuid)
returns void language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_credited public.invoices;
  v_supplier public.suppliers;
  v_entry public.einvoice_inbox;
  v_open public.einvoice_inbox;
  v_same_account boolean;
  v_other_account boolean := false;
  v_net bigint;
  v_gross bigint;
  v_doc jsonb;
  v_lines jsonb := public.linked_invoice_lines(p_invoice);
  v_pay_to jsonb := coalesce(p_invoice.legal_snapshot -> 'payment', '{}'::jsonb);
  v_stated text[] := public.einvoice_company_keys(array[p_invoice.parties #>> '{seller,vat_id}'], '{}');
  v_recorded text[];
  v_other_tax_number boolean;
  v_order text := nullif(left(btrim(coalesce(nullif(p_invoice.parties #>> '{buyer,order}', ''), p_invoice.parties #>> '{buyer,reference}')), 120), '');
begin
  perform pg_advisory_xact_lock(hashtextextended('einvoice-inbox:' || p_buyer::text, 0));
  if exists (select 1 from public.einvoice_inbox i where i.workspace_id = p_buyer and i.source_invoice_id = p_invoice.id) then
    return;
  end if;
  select s.* into v_supplier from public.party_links l join public.suppliers s on s.id = l.supplier_id where l.id = p_link_id;
  v_recorded := public.einvoice_company_keys(array[v_supplier.tax_id_entered, v_supplier.tax_identifier], '{}');
  v_other_tax_number := v_stated <> '{}' and v_recorded <> '{}' and not v_stated && v_recorded;
  select o.* into v_credited from public.invoices o where o.id = p_invoice.credit_of_invoice_id;
  select sum((t ->> 'net_cents')::bigint), sum((t ->> 'gross_cents')::bigint) into v_net, v_gross
    from jsonb_array_elements(case when jsonb_typeof(p_invoice.vat_totals) = 'array' then p_invoice.vat_totals else '[]' end) t;
  v_gross := abs(coalesce(v_gross, p_invoice.total_cents));
  v_net := abs(coalesce(v_net, p_invoice.total_cents));
  v_doc := jsonb_build_object(
    'number', p_invoice.number, 'document_type', case when p_invoice.credit_of_invoice_id is null then '380' else '381' end,
    'issue_date', (select (p_invoice.issued_at at time zone w.timezone)::date from public.workspaces w where w.id = p_invoice.workspace_id),
    'currency', p_invoice.currency, 'net_cents', v_net, 'tax_cents', v_gross - v_net, 'gross_cents', v_gross,
    'supplier_vat_id', coalesce(p_invoice.parties #>> '{seller,vat_id}', ''));
  for v_entry in
  select e.* from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier.id) e
   where e.source_invoice_id is null and public.einvoice_inbox_same_content(e, v_doc)
     and (e.supplier_id = v_supplier.id
          or e.supplier_id is null and public.supplier_record_has_tax_number(p_buyer, v_supplier.id, e.supplier_vat_id))
   order by e.id
  loop
    -- a decision taken at this moment is waited for
    select i.* into v_entry from public.einvoice_inbox i where i.id = v_entry.id for update;
    v_same_account := public.einvoice_file_agrees_on_account(v_entry.source_xml, v_pay_to);
    if v_entry.status = 'matched' and v_same_account and v_stated && v_recorded then return; end if;
    if v_entry.status = 'received' then
      v_open := coalesce(v_open, v_entry);
    else
      v_other_account := v_other_account or not v_same_account;
    end if;
  end loop;
  if v_open.id is not null then
    v_same_account := public.einvoice_file_agrees_on_account(v_open.source_xml, v_pay_to);
    update public.einvoice_inbox
       set source_invoice_id = p_invoice.id, link_id = p_link_id, lines = v_lines,
           pay_to = case when v_same_account then v_pay_to end,
           credited_number = v_credited.number, credited_invoice_id = v_credited.id, order_reference = v_order,
           check_reasons = check_reasons || array_remove(array[case when v_other_tax_number then 'tax_number' end,
                                                               case when not v_same_account then 'pay_to' end], null)
     where id = v_open.id;
    return;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, origin, source_invoice_id, link_id, lines, pay_to, credited_number, credited_invoice_id, order_reference, document_type,
     invoice_number, issue_date, due_date, currency, supplier_name, supplier_vat_id, supplier_id, net_cents, tax_cents,
     gross_cents, check_reasons)
  values
    (p_buyer, 'linked', p_invoice.id, p_link_id, v_lines, v_pay_to, v_credited.number, v_credited.id, v_order, v_doc ->> 'document_type',
     p_invoice.number, (v_doc ->> 'issue_date')::date, p_invoice.due_on, p_invoice.currency,
     left(coalesce(nullif(p_invoice.parties #>> '{seller,name}', ''), p_invoice.workspace_name), 300),
     left(v_doc ->> 'supplier_vat_id', 40), v_supplier.id, v_net, v_gross - v_net, v_gross,
     array_remove(array[
       case when exists (select 1 from public.einvoice_inbox_same_number(p_buyer, v_doc, v_supplier.id)) then 'same_number' end,
       case when v_other_tax_number then 'tax_number' end,
       case when v_other_account then 'pay_to' end], null));
end;
$fn$;
revoke execute on function public.einvoice_inbox_put_linked(public.invoices, uuid, uuid) from public, anon, authenticated;

-- Delivers an issued invoice to the customer's linked business, for whoever issues invoices at the seller. The answers are
-- fixed and say nothing of what the buyer did with it: again, or known to the buyer already, is 'delivered' too. A draft,
-- a cancelled invoice and one of another business are unknown.
create or replace function public.deliver_linked_invoice_v1(p_invoice_id uuid, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_inv public.invoices;
  v_buyer uuid;
  v_link uuid;
  v_supplier_link uuid;
begin
  -- held to the end, so that a cancellation comes before the delivery or after it
  select i.* into v_inv from public.invoices i where i.id = p_invoice_id for share;
  if v_inv.id is null or public.mcp_is_delegated()
     or not public.has_permission(v_inv.workspace_id, 'issueInvoices')
     or v_inv.voided_at is not null or v_inv.kind = 'settlement' then
    raise exception 'unknown invoice' using errcode = 'DKN01';
  end if;
  if p_request_id is null or exists (
       select 1 from public.invoice_link_deliveries d
        where d.workspace_id = v_inv.workspace_id and d.request_id = p_request_id and d.invoice_id <> v_inv.id) then
    raise exception 'a delivery needs a request of its own' using errcode = 'DK409';
  end if;
  select l.target_workspace_id into v_buyer from public.billing_party_links l
   where l.workspace_id = v_inv.workspace_id and l.member_id = v_inv.member_id and l.state = 'confirmed'
   order by l.id limit 1;
  if v_buyer is not null then
    perform public.business_link_pair_lock(v_inv.workspace_id, v_buyer);
    -- ending a link takes no pair lock but writes its row: held here, the end waits for this delivery or was before it
    select l.id into v_link from public.billing_party_links l
     where l.workspace_id = v_inv.workspace_id and l.member_id = v_inv.member_id and l.target_workspace_id = v_buyer
       and l.state = 'confirmed' order by l.id limit 1 for share;
    select l.id into v_supplier_link from public.party_links l
     where l.workspace_id = v_buyer and l.target_workspace_id = v_inv.workspace_id and l.subject_kind = 'supplier'
       and l.supplier_id is not null and l.state = 'confirmed' order by l.id limit 1 for share;
  end if;
  if v_link is null or v_supplier_link is null then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'no_link');
  end if;
  -- said once, it stays said: a change at the buyer since then is not told
  if exists (select 1 from public.invoice_link_deliveries d where d.invoice_id = v_inv.id and d.link_id = v_link) then
    return jsonb_build_object('state', 'delivered');
  end if;
  if exists (select 1 from public.workspaces s join public.workspaces b on b.id = v_buyer
              where s.id = v_inv.workspace_id and s.environment = 'dev' and b.environment <> 'dev') then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'copy');
  end if;
  if not public.feature_effective(v_buyer, 'purchases') then
    return jsonb_build_object('state', 'not_delivered', 'reason', 'no_purchases');
  end if;
  perform public.einvoice_inbox_put_linked(v_inv, v_buyer, v_supplier_link);
  insert into public.invoice_link_deliveries (workspace_id, invoice_id, link_id, request_id)
  values (v_inv.workspace_id, v_inv.id, v_link, p_request_id);
  return jsonb_build_object('state', 'delivered');
end;
$fn$;
revoke execute on function public.deliver_linked_invoice_v1(uuid, uuid) from public, anon;
grant execute on function public.deliver_linked_invoice_v1(uuid, uuid) to authenticated;

-- ── what the buyer reads of one entry ───────────────────────────────────────────────────────────────────

-- The accounts an entry asks to pay to: what its file names where it has one, otherwise what the invoice names.
create or replace function public.einvoice_entry_accounts(p_entry public.einvoice_inbox)
returns text[] language sql stable set search_path = '' as $fn$
  select case when p_entry.source_xml is null then public.einvoice_pay_to_accounts(p_entry.pay_to)
              else public.einvoice_file_accounts(p_entry.source_xml) end;
$fn$;
revoke execute on function public.einvoice_entry_accounts(public.einvoice_inbox) from public, anon, authenticated;

-- Whether a received invoice was linked to its purchase when that was no draft any more: who handed it in did not have it in
-- front of them. Null on a link made before this was noted; the time of the approval tells it then.
alter table public.purchase_sources add column linked_after_draft boolean;

-- What a person is told of the account to pay to: 'none' (the bill names none), 'first' (no decided bill of this
-- supplier names one), 'same' or 'changed' against the last decided bill of the supplier that names one. Decided is a
-- bill whose entry is matched, or was in its purchase when that was handed in, which is approved now, and is not
-- rejected. A link that is not marked counts when it is no later than the approval, and not when no time of that is
-- known. The last is the one of the latest day, and where that day has several, it is compared with each. 'same' is
-- said when every account the entry names is one that bill named, whichever of the two has a file; one more, or
-- another bank, is 'changed', and so is an entry marked 'pay_to'.
create or replace function public.einvoice_account_to_pay(p_entry public.einvoice_inbox)
returns text language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_accounts text[] := public.einvoice_entry_accounts(p_entry);
  v_bill public.einvoice_inbox;
  v_day date;
begin
  if v_accounts = '{}' then return 'none'; end if;
  for v_bill in
    select i.* from public.einvoice_inbox i
     where i.workspace_id = p_entry.workspace_id and i.supplier_id = p_entry.supplier_id and i.id <> p_entry.id
       and i.document_type not in ('381', '396', '261')
       and (i.status = 'matched' or i.status = 'received' and exists (
             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
               left join public.events e on e.id = d.approved_event_id
              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id and d.state = 'approved'
                and not coalesce(s.linked_after_draft, s.created_datetime > coalesce(d.decided_at, e.decided_at, d.legacy_decided_at), true)))
     order by i.issue_date desc, i.id
  loop
    exit when v_bill.issue_date < v_day;
    continue when coalesce(public.einvoice_entry_accounts(v_bill), '{}') = '{}';
    v_day := v_bill.issue_date;
    if 'pay_to' = any (p_entry.check_reasons) or not coalesce(v_accounts <@ public.einvoice_entry_accounts(v_bill), false) then
      return 'changed';
    end if;
  end loop;
  return case when v_day is null then 'first' else 'same' end;
end;
$fn$;
revoke execute on function public.einvoice_account_to_pay(public.einvoice_inbox) from public, anon, authenticated;

-- The order of the entry's supplier that its reference names, by the number the order was sent with. Null when it names none
-- or several, or one that was not sent or is cancelled. A number inside a longer one is not named.
create or replace function public.einvoice_entry_order(p_entry public.einvoice_inbox)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select case when count(*) = 1 then (array_agg(jsonb_build_object('id', o.id, 'number', o.number, 'state', o.state)))[1] end
    from (select p.id, p.state, coalesce(p.document_number, p.reference) as number
            from public.purchase_orders p
           where p.workspace_id = p_entry.workspace_id and p.supplier_id = p_entry.supplier_id
             and p.state not in ('draft', 'cancelled')) o
   where upper(p_entry.order_reference) ~ ('(^|[^[:alnum:]])' || regexp_replace(upper(o.number), '([^[:alnum:]])', '\\\1', 'g') || '($|[^[:alnum:]])');
$fn$;
revoke execute on function public.einvoice_entry_order(public.einvoice_inbox) from public, anon, authenticated;

-- The business's own bill that a credit note lowers: the purchase of the entry that the credited invoice became here;
-- without one, the bill of the same supplier with that number, when it is the only one. A rejected or cancelled purchase
-- is lowered by nothing.
create or replace function public.einvoice_entry_credited_bill(p_entry public.einvoice_inbox)
returns uuid language sql stable security definer set search_path = '' as $fn$
  with bills as (
    select d.id, d.supplier_id, d.original_reference from public.purchase_documents d
     where d.workspace_id = p_entry.workspace_id and d.kind = 'bill' and d.state not in ('rejected', 'cancelled'))
  select coalesce(
    (select b.id from public.einvoice_inbox i
       join public.purchase_sources s on s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id
       join bills b on b.id = s.purchase_id
      where i.workspace_id = p_entry.workspace_id and i.source_invoice_id = p_entry.credited_invoice_id),
    (select case when count(*) = 1 then (array_agg(b.id))[1] end from bills b
      where b.supplier_id = p_entry.supplier_id
        and upper(regexp_replace(b.original_reference, '\s', '', 'g')) = upper(regexp_replace(p_entry.credited_number, '\s', '', 'g'))));
$fn$;
revoke execute on function public.einvoice_entry_credited_bill(public.einvoice_inbox) from public, anon, authenticated;

-- One entry of the inbox with its lines and what a purchase of it needs, for whoever sees the finances; it writes nothing
-- and asks for no feature, as the list does not. An assistant, another business and an unknown entry get one answer.
create or replace function public.einvoice_inbox_entry_v1(p_inbox_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v public.einvoice_inbox;
begin
  select i.* into v from public.einvoice_inbox i where i.id = p_inbox_id;
  if v.id is null or public.mcp_is_delegated() or not public.has_permission(v.workspace_id, 'viewFinances') then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  return jsonb_build_object(
    'id', v.id, 'origin', v.origin, 'has_file', v.source_xml is not null, 'status', v.status, 'reject_reason', v.reject_reason,
    'document_type', v.document_type, 'invoice_number', v.invoice_number, 'issue_date', v.issue_date, 'due_date', v.due_date,
    'currency', v.currency, 'supplier_name', v.supplier_name, 'supplier_vat_id', v.supplier_vat_id,
    'net_cents', v.net_cents, 'tax_cents', v.tax_cents, 'gross_cents', v.gross_cents,
    'lines', v.lines, 'check_reasons', to_jsonb(v.check_reasons),
    'supplier', (select jsonb_build_object('id', s.id, 'number', s.supplier_number, 'name', s.name, 'status', s.status)
                   from public.suppliers s where s.id = v.supplier_id),
    'account', public.einvoice_account_to_pay(v),
    'accounts', (select jsonb_agg(jsonb_build_object('account', split_part(a, ' ', 1), 'bank_code', nullif(split_part(a, ' ', 2), '')) order by n)
                   from unnest(public.einvoice_entry_accounts(v)) with ordinality z(a, n)),
    'order_reference', v.order_reference, 'order', public.einvoice_entry_order(v),
    'credited_number', v.credited_number,
    'credited_purchase', (select jsonb_build_object('id', d.id, 'reference', d.original_reference, 'state', d.state)
                            from public.purchase_documents d where d.id = public.einvoice_entry_credited_bill(v)),
    'purchase', (select jsonb_build_object('id', d.id, 'state', d.state)
                   from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                  where s.workspace_id = v.workspace_id and s.source_kind = 'inbox' and s.source_id = v.id));
end;
$fn$;
revoke execute on function public.einvoice_inbox_entry_v1(uuid) from public, anon;
grant execute on function public.einvoice_inbox_entry_v1(uuid) to authenticated;

-- ── taking an entry over ────────────────────────────────────────────────────────────────────────────────

-- Makes the draft purchase of an entry and links it, in one step, for whoever records supplier bills. The entry is held: a
-- second person, or the same request again, gets the draft that is there ('created' false). The kind follows the document,
-- and the supplier is the entry's when it has one; everything else is the person's own, in the payload of
-- save_purchase_draft_v1. DKD01: rejected, matched without a purchase, or its purchase was rejected or cancelled.
create or replace function public.take_over_einvoice_v1(p_workspace_id uuid, p_inbox_id uuid, p_payload jsonb, p_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_entry public.einvoice_inbox;
  v_there public.purchase_documents;
  v_draft jsonb;
begin
  perform public.command_actor(p_workspace_id, 'managePurchases', 'purchases', 'taking over an invoice is not available',
                               'purchases are switched off in this space', '0A000');
  if p_request_id is null then
    raise exception 'taking over needs a request of its own' using errcode = 'DK409';
  end if;
  select i.* into v_entry from public.einvoice_inbox i where i.id = p_inbox_id and i.workspace_id = p_workspace_id for update;
  if v_entry.id is null then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  select d.* into v_there from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
   where s.workspace_id = p_workspace_id and s.source_kind = 'inbox' and s.source_id = v_entry.id;
  if v_entry.status = 'rejected' or v_there.state in ('rejected', 'cancelled') or v_entry.status = 'matched' and v_there.id is null then
    perform public.refuse('DKD01', jsonb_build_object('state', coalesce(v_there.state, v_entry.status), 'purchase_id', v_there.id),
                          'this invoice was already decided');
  end if;
  if v_there.id is not null then
    return jsonb_build_object('purchase_id', v_there.id, 'revision', v_there.revision, 'state', v_there.state, 'created', false);
  end if;
  if nullif(p_payload ->> 'supplier_id', '')::uuid <> v_entry.supplier_id then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "not_of_the_invoice"}'::jsonb, 'the invoice belongs to another supplier');
  end if;
  v_draft := public.save_purchase_draft_v1(p_workspace_id, p_request_id, 0, (p_payload - 'purchase_id') || jsonb_strip_nulls(jsonb_build_object(
    'kind', case when v_entry.document_type in ('381', '396', '261') then 'credit_note' else 'bill' end, 'supplier_id', v_entry.supplier_id)));
  perform public.link_purchase_source_v1(p_workspace_id, (v_draft ->> 'purchase_id')::uuid, 'inbox', v_entry.id,
                                         (v_draft ->> 'revision')::int, md5(p_request_id::text || ':link')::uuid);
  return v_draft || '{"created": true}';
end;
$fn$;
revoke execute on function public.take_over_einvoice_v1(uuid, uuid, jsonb, uuid) from public, anon;
grant execute on function public.take_over_einvoice_v1(uuid, uuid, jsonb, uuid) to authenticated;

-- Whether a delivered entry is held by a purchase. One that is a draft or waits for approval decides it: it is not rejected
-- (p_event_id null), and matched with nothing but the expense of that purchase. An approved one leaves it open to be rejected,
-- and to be matched with its own expense alone. An entry that came as a file alone is held by none.
create or replace function public.einvoice_entry_held(p_entry public.einvoice_inbox, p_event_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select p_entry.source_invoice_id is not null and exists (
    select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
     where s.workspace_id = p_entry.workspace_id and s.source_kind = 'inbox' and s.source_id = p_entry.id
       and (d.state in ('draft', 'pending') or d.state = 'approved' and p_event_id is not null)
       and not exists (select 1 from public.purchase_sources e
                        where e.purchase_id = d.id and e.source_kind = 'expense_event' and e.source_id = p_event_id));
$fn$;
revoke execute on function public.einvoice_entry_held(public.einvoice_inbox, uuid) from public, anon, authenticated;

-- With the approval of a purchase the delivered entries that were in it when it was handed in are matched, by whoever approved
-- it. One linked later stays received and is decided on its own. An entry that was rejected, or matched with an expense that is
-- not this purchase's, refuses the approval. A file alone stays as it is.
create or replace function public.einvoice_entry_follow_approval()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_entry public.einvoice_inbox;
begin
  for v_entry in
    -- a decision on the entry taken at this moment is waited for
    select i.* from public.einvoice_inbox i
     where i.workspace_id = new.workspace_id and i.source_invoice_id is not null
       and i.id in (select s.source_id from public.purchase_sources s where s.purchase_id = new.id and s.source_kind = 'inbox')
     order by i.id for update
  loop
    if v_entry.status = 'rejected' or v_entry.matched_event_id is not null and not exists (
         select 1 from public.purchase_sources e
          where e.purchase_id = new.id and e.source_kind = 'expense_event' and e.source_id = v_entry.matched_event_id) then
      perform public.refuse('DKD01', jsonb_build_object('state', v_entry.status, 'inbox_id', v_entry.id),
                            'the invoice of this purchase was already decided');
    end if;
    update public.einvoice_inbox set status = 'matched', decided_by = new.decided_by_member_id, decided_at = now()
     where id = v_entry.id and status = 'received'
       and not exists (select 1 from public.purchase_sources s
                        where s.purchase_id = new.id and s.source_kind = 'inbox' and s.source_id = v_entry.id and s.linked_after_draft);
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.einvoice_entry_follow_approval() from public, anon, authenticated;
create trigger einvoice_entry_follow_approval after update of state on public.purchase_documents
  for each row when (new.state = 'approved' and old.state <> 'approved') execute function public.einvoice_entry_follow_approval();

-- Linking an entry to a purchase that is no draft any more is noted on the link. With one approved before, a
-- delivered entry is matched when the person who links may decide it, in their name; otherwise it stays received. It
-- runs before the row is written, so that a second person who links the same again decides it.
create or replace function public.einvoice_entry_follow_link()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_state text;
begin
  select d.state into v_state from public.purchase_documents d where d.id = new.purchase_id;
  new.linked_after_draft := v_state <> 'draft';
  if v_state = 'approved' and public.has_permission(new.workspace_id, 'approveExpenses')
     and not exists (select 1 from public.purchase_sources s where s.workspace_id = new.workspace_id and s.source_kind = 'inbox'
                        and s.source_id = new.source_id and s.purchase_id <> new.purchase_id) then
    update public.einvoice_inbox i set status = 'matched', decided_at = now(),
           decided_by = (select m.id from public.members m where m.workspace_id = new.workspace_id and m.user_id = auth.uid() and m.status = 'active')
     where i.id = new.source_id and i.workspace_id = new.workspace_id and i.source_invoice_id is not null and i.status = 'received';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.einvoice_entry_follow_link() from public, anon, authenticated;
create trigger einvoice_entry_follow_link before insert on public.purchase_sources
  for each row when (new.source_kind = 'inbox') execute function public.einvoice_entry_follow_link();

-- Which received invoices of a business wait for whoever asks: 'files', those that came as a file, with e-invoicing and the
-- rights of its page; 'linked', those a linked business delivered, with purchases, for whoever may decide them
-- (match_einvoice, reject_einvoice) and sees the finances.
create or replace function public.einvoice_inbox_rights(p_workspace_id uuid, out files boolean, out linked boolean)
language sql stable security definer set search_path = '' as $fn$
  select public.feature_effective(p_workspace_id, 'invoicing')
           and public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery')
           and public.has_permission(p_workspace_id, 'manageIntegrations')
           and public.has_permission(p_workspace_id, 'viewFinances'),
         public.feature_effective(p_workspace_id, 'purchases')
           and public.has_permission(p_workspace_id, 'approveExpenses')
           and public.has_permission(p_workspace_id, 'viewFinances');
$fn$;
revoke execute on function public.einvoice_inbox_rights(uuid) from public, anon, authenticated;

-- ── readers of an entry that has no file ────────────────────────────────────────────────────────────────

-- The source of a purchase keeps the original's hash; an entry without an original has none. Linking holds the entry, so that
-- two who link it at once are one after the other. A delivered entry waits unless it is in a draft or in a purchase that waits
-- itself. match_einvoice and reject_einvoice take none that a purchase holds.
do $patch$
declare
  p record;
  v_def text;
begin
  for p in select * from (values
      ('public.purchase_inbox_match_link()', 'new.document_hash', 'coalesce(new.document_hash, '''')'),
      ('public.purchase_bridge_expense(public.events)', 'i.document_hash', 'coalesce(i.document_hash, '''')'),
      ('public.link_purchase_source_v1(uuid,uuid,text,uuid,integer,uuid)', 'v_inbox.document_hash', 'coalesce(v_inbox.document_hash, '''')'),
      ('public.link_purchase_source_v1(uuid,uuid,text,uuid,integer,uuid)', ' where id = p_source_id and workspace_id = p_workspace_id;',
       ' where id = p_source_id and workspace_id = p_workspace_id for update;'),
      ('public.match_einvoice(uuid,uuid)', 'if v_doc.status <> ''received'' then', 'if v_doc.status <> ''received'' or public.einvoice_entry_held(v_doc, p_event_id) then'),
      ('public.reject_einvoice(uuid,text)', 'if v_doc.status <> ''received'' then', 'if v_doc.status <> ''received'' or public.einvoice_entry_held(v_doc, null) then'),
      ('public.my_waiting_v1()', 'join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = ''received''',
       'cross join lateral public.einvoice_inbox_rights(me.workspace_id) r
              join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = ''received''
                   and (i.origin = ''file'' and r.files
                        or i.source_invoice_id is not null and r.linked and not exists (
                             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                              where s.workspace_id = i.workspace_id and s.source_kind = ''inbox'' and s.source_id = i.id
                                and d.state in (''draft'', ''pending'')))'),
      ('public.my_waiting_v1()', 'public.feature_effective(me.workspace_id, ''invoicing'')
               and public.feature_effective(me.workspace_id, ''einvoiceCustomerDelivery'')
               and public.has_permission(me.workspace_id, ''manageIntegrations'')
               and public.has_permission(me.workspace_id, ''viewFinances'') as invoices',
       '(select r.files or r.linked from public.einvoice_inbox_rights(me.workspace_id) r) as invoices'),
      ('public.einvoice_inbox_file_v1(uuid)', 'if v_entry.id is null or', 'if v_entry.id is null or v_entry.source_xml is null or'),
      ('public.einvoice_originals_v1(uuid,text,uuid,integer)', 'where i.workspace_id = p_workspace_id)',
       'where i.workspace_id = p_workspace_id and i.source_xml is not null)')) x(fn, old, new) loop
    v_def := pg_get_functiondef(p.fn::regprocedure);
    if array_length(string_to_array(v_def, p.old), 1) <> 2 then
      raise exception 'the place to change in % is not there exactly once', p.fn using errcode = 'DKG07';
    end if;
    execute replace(v_def, p.old, p.new);
  end loop;
end $patch$;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('invoice_link_deliveries', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1385);
