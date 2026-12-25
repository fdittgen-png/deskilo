-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions; an app of the last release uploads by hand as before and hears the same answers)
--
-- A document the platform handed over (einvoice_deliveries) reaches the inbox.
--
--   * einvoice_delivery_file_into_inbox_v1 files one waiting document: the XML is the server's own, the app gives what its
--     parser read of it. A document that names another company, or whose supplier and invoice number are here already, is
--     set aside with that reason until a person files it all the same. The very same document is filed under the entry it
--     has in the inbox.
--   * einvoice_delivery_unreadable_v1 says that the app's parser could not read a document. Its original stays openable.
--   * einvoice_own_company_v1 tells whether a number is the business's own: of a document's buyer, or of the account a
--     platform's connection opens (send-e-invoice).
--   * einvoice_inbox_take is the one way into einvoice_inbox, for an upload by hand (ingest_einvoice) and for a delivery.
--
-- Nothing is posted, approved or paid here. What waits for a person is a plain read of einvoice_deliveries: the rows in
-- state 'waiting' or 'set_aside'.

-- ── numbers of companies ────────────────────────────────────────────────────────────────────────────────

-- The numbers of one company as keys to compare, 'vat:…' and 'id:…', without spaces, marks and case. A French VAT number
-- also gives the SIREN it contains, and a SIRET gives the SIREN it begins with. A number under VAT that has no country in
-- front is a tax or register number and gives an 'id:'.
create or replace function public.einvoice_company_keys(p_vat_ids text[], p_legal_ids text[])
returns text[] language sql immutable set search_path = '' as $fn$
  with said as (
    select upper(regexp_replace(v, '[^A-Za-z0-9]', '', 'g')) as n, true as vat from unnest(p_vat_ids) v
    union all
    select upper(regexp_replace(l, '[^A-Za-z0-9]', '', 'g')), false from unnest(p_legal_ids) l)
  select coalesce(array_agg(distinct k.key), '{}'::text[])
    from said
   cross join lateral (
     select 'vat:' || n where n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' or vat and n ~ '^[A-Z]{2}'
     union all
     select 'id:' || case when n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' then right(n, 9)
                          -- the words around a register number ("RCS Paris 303 265 045") are not part of it
                          else coalesce(substring(n from '^[A-Z]*([0-9]{9})(?:[0-9]{5})?[A-Z]*$'), n) end
      where n ~ '^FR[0-9A-Z]{2}[0-9]{9}$' or not (vat and n ~ '^[A-Z]{2}')) k(key)
   where n <> '';
$fn$;
revoke execute on function public.einvoice_company_keys(text[], text[]) from public, anon, authenticated;

-- Whether these numbers of a company are the business's own or one of its sites': true, false when they are another
-- company's, null when there is nothing to compare. A number is compared only with one of its kind: what is missing on
-- either side is no contradiction. Read by the filing for the buyer of a document, and by send-e-invoice (the service role)
-- for the company of a platform's account.
create or replace function public.einvoice_own_company_v1(p_workspace_id uuid, p_vat_id text, p_legal_id text)
returns boolean language sql stable security definer set search_path = '' as $fn$
  with k as materialized (
    select public.einvoice_company_keys(array[p_vat_id], array[p_legal_id]) as said,
           (select public.einvoice_company_keys(array_agg(o.vat_id), array_agg(o.legal_id))
              from (select w.vat_id, w.legal_id from public.workspaces w where w.id = p_workspace_id
                    union all
                    select s.vat_id, s.legal_id from public.sites s where s.workspace_id = p_workspace_id) o) as own)
  select case when k.said && k.own then true
              when exists (select 1 from unnest(k.said) a join unnest(k.own) b on split_part(a, ':', 1) = split_part(b, ':', 1)) then false
         end
    from k;
$fn$;
revoke execute on function public.einvoice_own_company_v1(uuid, text, text) from public, anon, authenticated;
grant execute on function public.einvoice_own_company_v1(uuid, text, text) to service_role;

-- Why a document waits for a person before it is filed, or null when nothing speaks against it: 'other_company' (the
-- buyer number in it is another company's) or 'already_here' (an inbox entry or a purchase has its supplier number and its
-- invoice number). A supplier without a number is compared by nothing else.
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
              where i.workspace_id = p_workspace_id and upper(regexp_replace(i.invoice_number, '\s', '', 'g')) = v_number
                and public.einvoice_company_keys(array[i.supplier_vat_id], '{}') && v_supplier)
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

-- ── the one way into the inbox ──────────────────────────────────────────────────────────────────────────

-- Puts one document into the inbox and answers what came of it: 'stored'; 'known' when this very document is there (its
-- entry is named); 'totals_differ' when net plus tax is not the gross; with p_compare also 'other_company' or
-- 'already_here'. Only 'stored' writes anything. The caller has judged the rights. One document of a business after the
-- other: two that come at once see each other.
create or replace function public.einvoice_inbox_take(
  p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb, p_compare boolean,
  out inbox_id uuid, out outcome text)
language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_hash text := encode(sha256(convert_to(p_xml, 'UTF8')), 'hex');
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
  if p_compare then
    outcome := public.einvoice_aside_reason(p_workspace_id, p_parsed);
    if outcome is not null then return; end if;
  end if;
  insert into public.einvoice_inbox
    (workspace_id, syntax, document_hash, source_xml, document_type, invoice_number, issue_date, due_date, currency,
     supplier_name, supplier_vat_id, supplier_endpoint, net_cents, tax_cents, gross_cents)
  values
    (p_workspace_id, p_syntax, v_hash, p_xml, coalesce(nullif(p_parsed ->> 'document_type', ''), '380'),
     p_parsed ->> 'number', (p_parsed ->> 'issue_date')::date, nullif(p_parsed ->> 'due_date', '')::date,
     p_parsed ->> 'currency', p_parsed ->> 'supplier_name', coalesce(p_parsed ->> 'supplier_vat_id', ''),
     coalesce(p_parsed ->> 'supplier_endpoint', ''), (p_parsed ->> 'net_cents')::bigint,
     (p_parsed ->> 'tax_cents')::bigint, (p_parsed ->> 'gross_cents')::bigint)
  returning id into inbox_id;
  perform public.supplier_link_source('einvoice_inbox', inbox_id);
  outcome := 'stored';
end;
$fn$;
revoke execute on function public.einvoice_inbox_take(uuid, text, text, jsonb, boolean) from public, anon, authenticated;

-- A person uploads a supplier's e-invoice by hand: its entry in the inbox, or a refusal in the words it always had, now
-- with a code (DKN01, DKI14, DKI16). Whoever approves expenses may.
-- restates 0458
create or replace function public.ingest_einvoice(p_workspace_id uuid, p_syntax text, p_xml text, p_parsed jsonb)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_taken record;
begin
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    raise exception 'not allowed to receive supplier invoices' using errcode = 'DKN01';
  end if;
  select * into v_taken from public.einvoice_inbox_take(p_workspace_id, p_syntax, p_xml, p_parsed, false);
  if v_taken.outcome = 'known' then
    raise exception 'this invoice is already in the inbox' using errcode = 'DKI16', detail = 'already_here';
  elsif v_taken.outcome = 'totals_differ' then
    raise exception 'net plus tax is not the gross amount' using errcode = 'DKI16', detail = 'totals_differ';
  end if;
  return v_taken.inbox_id;
end;
$fn$;
revoke execute on function public.ingest_einvoice(uuid, text, text, jsonb) from public, anon;

-- ── a delivery ──────────────────────────────────────────────────────────────────────────────────────────

-- The invoice's XML of a delivery as text: what was found of a PDF, or the XML itself, in UTF-8 or in ISO-8859-1 when its
-- first line names that, without a byte order mark, as the app reads a file. Null when it is in any other encoding or its
-- bytes are no text.
create or replace function public.einvoice_delivery_xml(p_delivery public.einvoice_deliveries)
returns text language plpgsql stable set search_path = '' as $fn$
declare
  v_bytes bytea := p_delivery.source_bytes;
  v_named text;
begin
  if p_delivery.file_type = 'pdf' then return p_delivery.source_xml; end if;
  if substring(v_bytes from 1 for 3) = '\xefbbbf'::bytea then
    return convert_from(substring(v_bytes from 4), 'UTF8');
  end if;
  v_named := lower(substring(encode(substring(v_bytes from 1 for 200), 'escape')
                             from '^<\?xml[^>]*?\sencoding\s*=\s*["'']([A-Za-z0-9._:-]+)["'']'));
  if v_named is null or v_named in ('utf-8', 'utf8', 'us-ascii') then return convert_from(v_bytes, 'UTF8'); end if;
  if v_named <> 'iso-8859-1' then return null; end if;
  -- each byte is the letter of its number; the copy keeps the file from being unpacked again for every byte
  v_bytes := substring(v_bytes from 1);
  return (select string_agg(chr(get_byte(v_bytes, n)), '' order by n) from generate_series(0, octet_length(v_bytes) - 1) n);
exception when character_not_in_repertoire or untranslatable_character or program_limit_exceeded then
  -- bytes that are no letters of the encoding, or a zero byte
  return null;
end;
$fn$;
revoke execute on function public.einvoice_delivery_xml(public.einvoice_deliveries) from public, anon, authenticated;

-- One delivery, locked for the caller who files it or calls it unreadable: whoever approves expenses and sees the
-- finances of its business, while e-invoicing is on there. Any other caller, and an assistant, hears what an unknown id
-- hears. Of two people at once the second waits and then finds what the first one did.
create or replace function public.einvoice_delivery_open_to_file(p_delivery_id uuid)
returns public.einvoice_deliveries language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_doc public.einvoice_deliveries;
  v_workspace uuid;
begin
  select d.workspace_id into v_workspace from public.einvoice_deliveries d where d.id = p_delivery_id;
  if v_workspace is null or public.mcp_is_delegated()
     or not (public.has_permission(v_workspace, 'approveExpenses') and public.has_permission(v_workspace, 'viewFinances')) then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(v_workspace, 'einvoiceCustomerDelivery') then
    raise exception 'e-invoicing is switched off in this space' using errcode = 'DKI14', detail = 'feature_off';
  end if;
  select * into v_doc from public.einvoice_deliveries d where d.id = p_delivery_id for update;
  return v_doc;
end;
$fn$;
revoke execute on function public.einvoice_delivery_open_to_file(uuid) from public, anon, authenticated;

-- Files one waiting document in the inbox: {state, reason, inbox_id}. p_syntax and p_parsed are what the app's parser read
-- of it, with the buyer's numbers as buyer_vat_id and buyer_legal_id; the document itself is the server's own. A document
-- that is set aside is filed only with p_all_the_same, for a person who looked at it; without it, and for one that is
-- filed or unreadable, the answer says how it stands and nothing changes.
create or replace function public.einvoice_delivery_file_into_inbox_v1(
  p_delivery_id uuid, p_syntax text, p_parsed jsonb, p_all_the_same boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  -- as many characters as einvoice_inbox.source_xml takes
  c_longest constant integer := 5000000;
  v_doc public.einvoice_deliveries := public.einvoice_delivery_open_to_file(p_delivery_id);
  v_xml text;
  v_taken record;
begin
  if v_doc.state = 'waiting' or v_doc.state = 'set_aside' and coalesce(p_all_the_same, false) then
    v_xml := public.einvoice_delivery_xml(v_doc);
    if v_xml is null then
      v_doc.state := 'unreadable'; v_doc.reason := 'encoding';
    elsif char_length(v_xml) > c_longest then
      v_doc.state := 'unreadable'; v_doc.reason := 'too_large';
    else
      -- a document nobody has seen set aside is compared, whatever the caller asks for
      select * into v_taken from public.einvoice_inbox_take(v_doc.workspace_id, p_syntax, v_xml, p_parsed, v_doc.state = 'waiting');
      v_doc.inbox_id := v_taken.inbox_id;
      v_doc.state := case when v_taken.inbox_id is not null then 'filed'
                          when v_taken.outcome = 'totals_differ' then 'unreadable' else 'set_aside' end;
      v_doc.reason := case when v_taken.inbox_id is null then v_taken.outcome end;
    end if;
    update public.einvoice_deliveries set state = v_doc.state, reason = v_doc.reason, inbox_id = v_doc.inbox_id where id = v_doc.id;
  end if;
  return jsonb_build_object('state', v_doc.state, 'reason', v_doc.reason, 'inbox_id', v_doc.inbox_id);
end;
$fn$;
revoke execute on function public.einvoice_delivery_file_into_inbox_v1(uuid, text, jsonb, boolean) from public, anon;
grant execute on function public.einvoice_delivery_file_into_inbox_v1(uuid, text, jsonb, boolean) to authenticated;

-- The app's parser could not read a waiting document; p_reason is the parser's key. The answer is that of the filing, and
-- a document that no longer waits stays as it is.
create or replace function public.einvoice_delivery_unreadable_v1(p_delivery_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_doc public.einvoice_deliveries := public.einvoice_delivery_open_to_file(p_delivery_id);
begin
  if p_reason is null
     or p_reason not in ('not_xml', 'unsupported_root', 'missing_field', 'unknown_currency', 'too_many_decimals') then
    raise exception 'unknown reason' using errcode = 'DK409';
  end if;
  if v_doc.state = 'waiting' then
    v_doc.state := 'unreadable'; v_doc.reason := p_reason;
    update public.einvoice_deliveries set state = v_doc.state, reason = v_doc.reason where id = v_doc.id;
  end if;
  return jsonb_build_object('state', v_doc.state, 'reason', v_doc.reason, 'inbox_id', v_doc.inbox_id);
end;
$fn$;
revoke execute on function public.einvoice_delivery_unreadable_v1(uuid, text) from public, anon;
grant execute on function public.einvoice_delivery_unreadable_v1(uuid, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1374);
