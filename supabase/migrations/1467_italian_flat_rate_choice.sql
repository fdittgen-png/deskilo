-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A credit note says when VAT is due as its invoice did, although the business has chosen another rule since: the printed
-- sentence, the electronic invoice and the return read that from what a document froze. No issued document changes.
--
-- A business without VAT may say that it is under the flat-rate regime for associations, where its country has one:
--   * The tax reference holds the note of that regime. A country with such a row has the choice, any other has none.
--   * The choice is flat_rate_regime in workspaces.invoice_legal; absent, it is the ordinary regime, as before.
--   * An invoice freezes it only while the seller on it charges no VAT and its country has that regime on that day. A
--     business that registers for VAT or moves keeps its answer stored, and no document of it says so.
--
-- An electronic invoice that left, or may have left, is not replaced by one written on a later day by the rules of that day:
-- the stored file answers. After a refusal a changed file is a transmission of its own, and the refused one is kept.

-- ── 1. the note, and the choice ──
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'IT', 'exempt_associations', '2026-01-01', '{"regime":"exempt_associations","text":"Operazione senza applicazione dell''IVA ai sensi dell''art. 86, D.Lgs. 117/2017."}'::jsonb, 'Specifiche tecniche del formato FatturaPA, version 1.5 of 20 November 2026, table RegimeFiscale, RF21: art. 86 D.Lgs. 117/2017, https://www.fatturapa.gov.it/it/norme-e-regole/documentazione-fattura-elettronica/formato-fatturapa/; not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

alter table public.workspaces add constraint workspaces_flat_rate_regime_known
  check (coalesce(invoice_legal ->> 'flat_rate_regime', 'associations') = 'associations');

-- ── 2. what an invoice freezes ──
-- The legal facts an invoice of [p_member_id] with [p_parties] freezes when it is issued, with the flat-rate regime of a
-- seller that charges no VAT. Stated whole, because it was changed in place twice.
-- restates 1062: 9 of 129 lines change
create or replace function public.invoice_legal_snapshot(p_workspace_id uuid, p_member_id uuid, p_parties jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_legal jsonb;
  v_country text;
  v_member_terms jsonb;
  v_member_capacity text;
  v_default_capacity text;
  v_capacity text;
  v_source text;
  v_body jsonb;
  v_vies public.members;
  v_profile public.payment_term_profiles;
begin
  select coalesce(w.invoice_legal, '{}'::jsonb), w.country_code
    into v_legal, v_country
    from public.workspaces w where w.id = p_workspace_id;
  select m.payment_terms, m.customer_capacity
    into v_member_terms, v_member_capacity
    from public.members m where m.id = p_member_id;
  v_default_capacity := v_legal ->> 'customer_capacity';
  if v_member_capacity in ('business', 'consumer') then
    v_capacity := v_member_capacity; v_source := 'member';
  elsif v_default_capacity in ('business', 'consumer') then
    v_capacity := v_default_capacity; v_source := 'workspace';
  else
    v_capacity := 'unknown'; v_source := 'none';
  end if;
  v_body := jsonb_build_object(
    'schema', 1,
    'seller_kind', coalesce(v_legal ->> 'seller_kind', ''),
    'seller_country', upper(coalesce(nullif(p_parties #>> '{seller,country}', ''),
                                     v_country, '')),
    'buyer_country', upper(coalesce(p_parties #>> '{buyer,country}', '')),
    'buyer_capacity', v_capacity,
    'capacity_source', v_source,
    'terms_source', case when v_member_terms is not null then 'member'
                         else 'workspace' end,
    'clauses', public.payment_terms_clean(v_legal)
               || coalesce(public.payment_terms_clean(v_member_terms), '{}'::jsonb),
    'legal_form', btrim(coalesce(v_legal ->> 'legal_form', '')),
    'registration', btrim(coalesce(v_legal ->> 'registration', '')),
    'insurance', btrim(coalesce(v_legal ->> 'insurance', '')),
    'special_mentions', btrim(coalesce(v_legal ->> 'special_mentions', '')),
    -- #2355: the stored option, or the seller country's legal default
    -- when the workspace never chose (France: services on receipts).
    'vat_exigibility', coalesce(v_legal ->> 'vat_exigibility',
      case when upper(coalesce(nullif(p_parties #>> '{seller,country}', ''),
                               v_country, '')) = 'FR'
           then 'payment' else 'invoice' end),
    -- #4120: the business's own account as the invoice prints it, and the
    -- revision of the tax reference it was issued under, so what is sent to
    -- a network later is built from what the invoice stored.
    'payment', (select coalesce(jsonb_object_agg(k, btrim(w.payment_instructions ->> k))
                                  filter (where btrim(coalesce(w.payment_instructions ->> k, '')) <> ''),
                                '{}'::jsonb)
                  from public.workspaces w,
                       unnest(array['iban', 'bic', 'bank_name', 'account_number', 'bank_code', 'qr_iban']) k
                 where w.id = p_workspace_id),
    'tax_reference_revision', public.tax_reference_revision(
      upper(coalesce(nullif(p_parties #>> '{seller,country}', ''), v_country, ''))));
  -- #2359: the option to tax the building (VAT Notice 742), as chosen
  -- on this invoice's day.
  if v_body ->> 'seller_country' in ('GB', 'CH') then
    v_body := v_body || jsonb_build_object('land_taxation', jsonb_build_object(
      'option_to_tax', coalesce(v_legal ->> 'option_to_tax', '') = 'true',
      'option_to_tax_date', coalesce(v_legal ->> 'option_to_tax_date', ''),
      'option_to_tax_reference', btrim(coalesce(v_legal ->> 'option_to_tax_reference', '')),
      'facilities_package', coalesce(v_legal ->> 'facilities_package', '') = 'true')
      -- #2360: a Swiss seller's letting is bare or a package (art. 21 / 22 MWSTG).
      || case when v_body ->> 'seller_country' = 'CH'
              then jsonb_build_object('bare_letting', coalesce(v_legal ->> 'letting_kind', '') = 'bare')
              else '{}'::jsonb end);
  end if;
  -- #2354: the VIES check of the buyer's number, as evidence of its
  -- business status, when there is one for this very number.
  select * into v_vies from public.members m where m.id = p_member_id;
  if v_vies.vies_status is not null
     and nullif(btrim(p_parties #>> '{buyer,vat_id}'), '') is not null
     and public.vies_vat_parts(v_vies.vies_vat_id, '')
         = public.vies_vat_parts(p_parties #>> '{buyer,vat_id}', '') then
    v_body := v_body || jsonb_build_object('vies', jsonb_build_object(
      'vat_id', v_vies.vies_vat_id,
      'status', v_vies.vies_status,
      'consultation', coalesce(v_vies.vies_consultation, ''),
      'checked_at', v_vies.vies_checked_at));
  end if;
  -- #4522: the payment-term profile in force -- the member's own, else the business's default -- while the profiles are on,
  -- as invoice_maturity_freeze reads it for the due date
  if public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = p_workspace_id
       and (p.id = nullif(current_setting('deskilo.document_terms', true), '')::uuid
            or nullif(current_setting('deskilo.document_terms', true), '') is null
               and (p.id = v_vies.payment_term_profile_id or v_vies.payment_term_profile_id is null and p.is_default));
    if v_profile.id is not null then
      v_body := v_body || jsonb_build_object('terms', jsonb_build_object(
        'code', v_profile.code,
        'due_days', v_profile.due_days,
        'end_of_month', v_profile.end_of_month,
        'discount_percent', v_profile.discount_percent,
        'discount_days', v_profile.discount_days,
        'late_penalty_rate', v_profile.late_penalty_rate,
        'recovery_indemnity_minor', v_profile.recovery_indemnity_minor,
        'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)));
    end if;
  end if;
  -- goods fall due apart only where services wait for the money: a seller who chose invoices has one day for both
  if v_body ->> 'vat_exigibility' = 'payment' and public.vat_goods_tax_point(v_body ->> 'seller_country', public.workspace_today(p_workspace_id)) is not null then
    v_body := v_body || jsonb_build_object('vat_exigibility_goods', public.vat_goods_tax_point(v_body ->> 'seller_country', public.workspace_today(p_workspace_id)));
  end if;
  -- the flat-rate regime of the seller, while it charges no VAT and the country on this document has that regime today
  if coalesce(p_parties #>> '{seller,vat_regime}', (select w.vat_regime from public.workspaces w where w.id = p_workspace_id)) <> 'vat_registered'
     and exists (select 1 from public.tax_reference t
                  where t.domain = 'exemption_text' and t.country = v_body ->> 'seller_country'
                    and t.key = 'exempt_' || (v_legal ->> 'flat_rate_regime')
                    and t.valid_from <= public.workspace_today(p_workspace_id)
                    and (t.valid_to is null or t.valid_to > public.workspace_today(p_workspace_id))) then
    v_body := v_body || jsonb_build_object('flat_rate_regime', v_legal ->> 'flat_rate_regime');
  end if;
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end;
$function$;
revoke execute on function public.invoice_legal_snapshot(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 3. what a credit note takes over ──

-- The legal snapshot of [p_invoice] with what it takes from the invoice it credits: when VAT is due, for services and for
-- goods, or the absence of either rule, because a credit note takes back tax that fell due by them; the flat-rate regime,
-- or none; and notes_on, the day whose notes that invoice printed. An invoice that froze nothing has no rule of its services
-- to hand on, so its credit note keeps its own. Any other invoice keeps its snapshot as it is.
-- restates 1464
create or replace function public.invoice_legal_snapshot_credited(p_invoice public.invoices)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_credited jsonb;
  v_notes_on date;
  v_body jsonb;
begin
  if p_invoice.credit_of_invoice_id is null then return p_invoice.legal_snapshot; end if;
  select i.legal_snapshot, public.business_day(i.workspace_id, i.issued_at)
    into v_credited, v_notes_on
    from public.invoices i where i.id = p_invoice.credit_of_invoice_id and i.workspace_id = p_invoice.workspace_id;
  v_body := p_invoice.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods' - 'flat_rate_regime';
  if v_credited is not null then v_body := v_body - 'vat_exigibility'; end if;
  v_body := v_body || jsonb_strip_nulls(jsonb_build_object(
    'vat_exigibility', v_credited ->> 'vat_exigibility',
    'vat_exigibility_goods', v_credited ->> 'vat_exigibility_goods',
    'flat_rate_regime', v_credited ->> 'flat_rate_regime',
    'notes_on', v_notes_on));
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end
$fn$;
revoke execute on function public.invoice_legal_snapshot_credited(public.invoices) from public, anon, authenticated;

-- ── 4. an electronic invoice that left is sent again as it was ──
-- Prepares the file of an invoice for one network, receiver side and environment. A file that has not left is replaced by a
-- changed one; one that left, or may have, stands and answers for a file written anew; one the network refused is kept, and
-- a changed file is a new transmission.
-- restates 0862: 21 of 125 lines change
create or replace function public.prepare_einvoice_v1(p_workspace_id uuid, p_invoice_id uuid, p_provider text, p_destination text, p_environment text, p_actor uuid, p_by_name text, p_format text, p_hash text, p_file_name text, p_mime_type text, p_receiver_scheme text, p_receiver_id text, p_bytes bytea, p_declared jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key text := concat_ws('|', p_workspace_id, p_invoice_id, p_provider,
    p_destination, p_environment);
  v_binding text := encode(sha256(convert_to(concat_ws('|', p_hash,
    p_format, coalesce(p_receiver_scheme, ''), coalesce(p_receiver_id, '')),
    'utf8')), 'hex');
  v_id uuid;
  v_row public.invoice_transmissions;
begin
  if not exists (select 1 from public.invoices
      where id = p_invoice_id and workspace_id = p_workspace_id) then
    return jsonb_build_object('outcome', 'unknown_invoice');
  end if;

  -- a submission written before this change that the platform took
  -- (same invoice, target, destination, environment) is the original
  select * into v_row from public.invoice_transmissions
    where invoice_id = p_invoice_id and workspace_id = p_workspace_id
      and business_key is null and provider = p_provider
      and destination = p_destination and environment = p_environment
      and status = 'accepted'
    order by sent_at desc limit 1;
  if found then
    return jsonb_build_object('outcome', 'existing', 'id', v_row.id,
      'phase', v_row.phase, 'external_id', v_row.external_id,
      'detail', v_row.detail);
  end if;

  -- A file the network refused is not sent again, but a changed one is: the refused attempt keeps its row, its file and its
  -- answer, and leaves the place to a transmission of its own. A person may say "refused" of a file that is still on its way:
  -- that attempt leaves its place only when its claim has ended, or two files could leave.
  update public.invoice_transmissions
     set business_key = concat_ws('|', v_key, 'refused', id)
   where business_key = v_key and binding_hash is distinct from v_binding
     and (phase = 'rejected'
          or phase = 'accepted' and 'rejected' in (verdict ->> 'status', verdict ->> 'document'))
     and (resolved_by is null or deadline is null or deadline <= now());

  insert into public.invoice_transmissions (workspace_id, invoice_id,
    provider, status, phase, document_hash, by_name, environment,
    destination, format, business_key, binding_hash, requested_by)
  values (p_workspace_id, p_invoice_id, p_provider, 'failed', 'prepared',
    p_hash, coalesce(p_by_name, ''), p_environment, p_destination,
    p_format, v_key, v_binding, p_actor)
  on conflict (business_key) where business_key is not null do nothing
  returning id into v_id;

  if v_id is not null then
    insert into public.invoice_transmission_artifacts (transmission_id,
      workspace_id, bytes, sha256, file_name, mime_type, receiver_scheme,
      receiver_id)
    values (v_id, p_workspace_id, p_bytes, p_hash, coalesce(p_file_name, ''),
      coalesce(p_mime_type, 'application/pdf'),
      coalesce(p_receiver_scheme, ''), coalesce(p_receiver_id, ''));
    -- #3336 -- how this transmission was prepared, written once with the
    -- record: what the server established, and what the client declared about
    -- its renderer apart from it. Replays and conflicts never reach this line.
    perform public.record_provenance(p_workspace_id, 'transmission', v_id,
      jsonb_build_object('actor_user_id', p_actor, 'provider', p_provider,
                         'destination', p_destination, 'environment', p_environment,
                         'business_key', v_key),
      p_declared,
      jsonb_build_object('sha256', p_hash, 'format', p_format,
                         'bytes', octet_length(p_bytes),
                         'receiver_scheme', coalesce(p_receiver_scheme, ''),
                         'receiver_given', coalesce(p_receiver_id, '') <> ''));
    return jsonb_build_object('outcome', 'prepared', 'id', v_id,
      'phase', 'prepared');
  end if;

  select * into v_row from public.invoice_transmissions
    where business_key = v_key for update;
  if v_row.binding_hash is distinct from v_binding then
    -- Nothing left the system from a `prepared` or a `failed` row: the document or the receiver
    -- that changed since replaces what was stored, under the row's lock, and the row is prepared
    -- again.
    if v_row.phase in ('prepared', 'failed') then
      update public.invoice_transmission_artifacts
         set bytes = p_bytes, sha256 = p_hash, file_name = coalesce(p_file_name, ''),
             mime_type = coalesce(p_mime_type, 'application/pdf'),
             receiver_scheme = coalesce(p_receiver_scheme, ''), receiver_id = coalesce(p_receiver_id, '')
       where transmission_id = v_row.id;
      update public.invoice_transmissions
         set phase = 'prepared', document_hash = p_hash, format = p_format, binding_hash = v_binding,
             by_name = coalesce(p_by_name, ''), requested_by = p_actor, external_id = '', detail = '',
             receipt = '{}'::jsonb, receipt_at = null, verdict = '{}'::jsonb, query_error = '',
             owner_id = null, deadline = null
       where id = v_row.id;
      -- the first attempt's envelope stays as it was written; this attempt has its own
      perform public.record_provenance(p_workspace_id, 'transmission', gen_random_uuid(),
        jsonb_build_object('actor_user_id', p_actor, 'provider', p_provider,
                           'destination', p_destination, 'environment', p_environment,
                           'business_key', v_key, 'transmission_id', v_row.id,
                           'attempt', 1 + (select count(*) from public.provenance_envelopes e
                                            where e.workspace_id = p_workspace_id
                                              and e.issuer ->> 'transmission_id' = v_row.id::text)),
        p_declared,
        jsonb_build_object('sha256', p_hash, 'format', p_format,
                           'bytes', octet_length(p_bytes),
                           'receiver_scheme', coalesce(p_receiver_scheme, ''),
                           'receiver_given', coalesce(p_receiver_id, '') <> ''));
      return jsonb_build_object('outcome', 'prepared', 'id', v_row.id, 'phase', 'prepared');
    end if;
    -- The file left, or may have. Written anew on a later day it can differ, but the invoice has the one that left: that one
    -- answers, and nothing is sent. Only in another syntax or for another receiver it is a conflict.
    if v_row.format is distinct from p_format
       or not exists (select 1 from public.invoice_transmission_artifacts a
                       where a.transmission_id = v_row.id
                         and a.receiver_scheme = coalesce(p_receiver_scheme, '')
                         and a.receiver_id = coalesce(p_receiver_id, '')) then
      return jsonb_build_object('outcome', 'conflict', 'id', v_row.id,
        'phase', v_row.phase, 'detail', 'binding_changed');
    end if;
  end if;
  return jsonb_build_object('outcome', 'existing', 'id', v_row.id,
    'phase', v_row.phase, 'external_id', v_row.external_id,
    'detail', v_row.detail);
end;
$function$;
revoke execute on function public.prepare_einvoice_v1(uuid, uuid, text, text, text, uuid, text, text, text, text, text, text, text, bytea, jsonb) from public, anon, authenticated;
grant execute on function public.prepare_einvoice_v1(uuid, uuid, text, text, text, uuid, text, text, text, text, text, text, text, bytea, jsonb) to service_role;

select public.set_deskilo_schema_version(1467);
