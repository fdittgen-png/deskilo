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

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old)
              then replace(p_def, p_old, p_new) end;
$fn$;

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
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_legal_snapshot(uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $a$  return v_body || jsonb_build_object('fingerprint',$a$,
    $a$  -- the flat-rate regime of the seller, while it charges no VAT and the country on this document has that regime today
  if coalesce(p_parties #>> '{seller,vat_regime}', (select w.vat_regime from public.workspaces w where w.id = p_workspace_id)) <> 'vat_registered'
     and exists (select 1 from public.tax_reference t
                  where t.domain = 'exemption_text' and t.country = v_body ->> 'seller_country'
                    and t.key = 'exempt_' || (v_legal ->> 'flat_rate_regime')
                    and t.valid_from <= public.workspace_today(p_workspace_id)
                    and (t.valid_to is null or t.valid_to > public.workspace_today(p_workspace_id))) then
    v_body := v_body || jsonb_build_object('flat_rate_regime', v_legal ->> 'flat_rate_regime');
  end if;
  return v_body || jsonb_build_object('fingerprint',$a$);
  if v_def is null then raise exception 'invoice_legal_snapshot is not the text this file changes' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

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

select public.set_deskilo_schema_version(1466);
