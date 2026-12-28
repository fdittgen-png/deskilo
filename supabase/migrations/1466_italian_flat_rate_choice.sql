-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A credit note says when VAT is due as its invoice did, although the business has chosen another rule since: the printed
-- sentence, the electronic invoice and the return read that from what a document froze. No issued document changes.

-- The legal snapshot of [p_invoice] with what it takes from the invoice it credits: when VAT is due, for services and for
-- goods, or the absence of either rule, because a credit note takes back tax that fell due by them; and notes_on, the day
-- whose notes that invoice printed. An invoice that froze nothing has no rule to hand on, so its credit note keeps its own.
-- Any other invoice keeps its snapshot as it is.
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
  v_body := p_invoice.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods';
  if v_credited is not null then v_body := v_body - 'vat_exigibility'; end if;
  v_body := v_body || jsonb_strip_nulls(jsonb_build_object(
    'vat_exigibility', v_credited ->> 'vat_exigibility',
    'vat_exigibility_goods', v_credited ->> 'vat_exigibility_goods',
    'notes_on', v_notes_on));
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end
$fn$;
revoke execute on function public.invoice_legal_snapshot_credited(public.invoices) from public, anon, authenticated;

select public.set_deskilo_schema_version(1466);
