-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (invoice_tax_rules patched at one anchor. A new credit note's legal snapshot gains the key an issued invoice's has
--  carried since 1224, tax_rules, covered by its fingerprint; no stored document changes. An app of the last release
--  reads the snapshot as a map and ignores the key.)
--
-- A credit note's legal snapshot names the dated tax rules it read.
--
-- Since 1224 an issued invoice's snapshot names the rate component rows its split was taken from and the issuing gate
-- row it passed, with the days that chose them. A credit note named none: invoice_tax_rules answered null for it, so a
-- correction could not show which rules it reversed.
--
-- A credit note takes its split anew (vat_components_entry), on the tax point of the invoice it corrects: the first
-- line's tax point, else that invoice's service date. Both credit paths read it so (issue_invoice_credit_note_v1 and
-- invoice_credit_note_whole_core). invoice_tax_rules now answers for a credit note the component rows in force on that
-- day, by the same lookup as an invoice, and a gate with no day and no row: a credit note passes no issuing gate.
--
-- invoice_legal_freeze and invoice_legal_snapshot_ruled are unchanged: they add the key and restate the fingerprint for
-- any row invoice_tax_rules answers. No stored document is touched, so a credit note issued before keeps its bytes.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── invoice_tax_rules: a credit note names the rows it read ───────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_tax_rules(public.invoices)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if p_invoice.credit_of_invoice_id is not null then
    return null;
  elsif$o$,
    $n$  if p_invoice.credit_of_invoice_id is not null then
    -- the day the credit paths read the split on: the corrected invoice's first line's tax point, else its service
    -- date. Taking the credit note's own day instead would name rows the credit never read.
    select coalesce((c.lines #>> '{0,commercial,tax_facts,tax_point}')::date, c.service_date)
      into v_tax_point
      from public.invoices c
     where c.id = p_invoice.credit_of_invoice_id and c.workspace_id = p_invoice.workspace_id;
    if v_tax_point is null then
      return null;
    end if;
    -- a credit note passes no issuing gate: with no day the gate below names no day and no row, rather than a row
    -- the credit note never read
    v_issue_day := null;
  elsif$n$);
  if v_def is null then raise exception 'invoice_tax_rules: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1238);
