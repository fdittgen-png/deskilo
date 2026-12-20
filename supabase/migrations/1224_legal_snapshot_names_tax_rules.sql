-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions, executable by the service role only; the invoice_legal_freeze trigger patched at one anchor. A
--  new invoice's legal snapshot gains one key, tax_rules, covered by its fingerprint; no stored invoice changes. An app
--  of the last release reads the snapshot as a map and ignores the key.)
--
-- #5295 -- the legal snapshot names the dated tax rules an issue read, and the days that chose them.
--
-- An issued invoice froze its rate components inside vat_totals and a digest of the country's reference rows
-- (tax_reference_revision), but not which dated rows were chosen nor the day that chose them, so a reprint or an
-- explanation could not say "rule X, version from D, read on day T". Since 1217 the issuing gate is read on the issue
-- day in the workspace's zone and the rate components on the tax point (1223: the workspace's day for a period).
--
-- invoice_tax_rules(invoice) answers, for an invoice being inserted, the rows those lookups choose with the same
-- filters as issuing_gate_on and vat_percent_components_on:
--   gate:       {on: the issue day, rule: {id, country, key, valid_from, valid_to} or null}
--   components: {on: the tax point, rules: [{percent, id, country, key, valid_from, valid_to}, ...]}
-- A component rule is named only for a rate whose total states a split (vat_totals[].components), so the list names
-- exactly the rows the split was taken from. The tax point is the one the issuing path took: a period invoice's is
-- workspace_vat_tax_point (create_invoice), a standalone invoice's the earlier of its service date and the workspace's
-- day (standalone_invoice_issue_core). A credit note repeats the split of the invoice it credits and reads no gate:
-- it names none (null), as does any other row.
--
-- invoice_legal_freeze adds the key when it builds the snapshot, and restates the fingerprint over it (SHA-256 of the
-- snapshot without it, as 0349 and invoice_qrr_freeze state it). A snapshot an insert carries is left as it is. No
-- stored invoice is touched: a historical snapshot keeps its bytes and its fingerprint, and invoices stay immutable,
-- so a later refresh of the reference changes no frozen key.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the dated rules an issue reads ─────────────────────────────────────────
create or replace function public.invoice_tax_rules(p_invoice public.invoices)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_country text := public.invoice_issuer_country(p_invoice.workspace_id, p_invoice.legal_snapshot);
  v_issue_day date := public.workspace_today(p_invoice.workspace_id);
  v_tax_point date;
begin
  if p_invoice.credit_of_invoice_id is not null then
    return null;
  elsif p_invoice.source = 'standalone' and p_invoice.service_date is not null then
    v_tax_point := least(p_invoice.service_date, v_issue_day);
  elsif coalesce(p_invoice.period, '') ~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    v_tax_point := public.workspace_vat_tax_point(p_invoice.workspace_id, p_invoice.period);
  else
    return null;
  end if;
  return jsonb_build_object(
    'gate', jsonb_build_object(
      'on', v_issue_day,
      'rule', (select jsonb_build_object('id', t.id, 'country', t.country, 'key', t.key,
                                         'valid_from', t.valid_from, 'valid_to', t.valid_to)
                 from public.tax_reference t
                where t.domain = 'issuing_gate' and t.key = 'gate'
                  and t.country = public.eu_country_code(v_country)
                  and t.valid_from <= v_issue_day
                  and (t.valid_to is null or t.valid_to > v_issue_day)
                order by t.valid_from desc
                limit 1)),
    'components', jsonb_build_object(
      'on', v_tax_point,
      'rules', coalesce((
        select jsonb_agg(r.rule order by r.percent desc)
          from (
            select distinct on (p.percent) p.percent,
                   jsonb_build_object('percent', p.percent, 'id', t.id, 'country', t.country, 'key', t.key,
                                      'valid_from', t.valid_from, 'valid_to', t.valid_to) as rule
              from (select distinct (e ->> 'percent')::numeric as percent
                      from jsonb_array_elements(coalesce(p_invoice.vat_totals, '[]'::jsonb)) e
                     where jsonb_typeof(e) = 'object' and e ? 'components' and e ? 'percent') p
              join public.tax_reference t
                on t.domain = 'rate_component'
               and t.country = upper(btrim(coalesce(v_country, '')))
               and (t.value ->> 'percent')::numeric = p.percent
               and t.valid_from <= v_tax_point
               and (t.valid_to is null or t.valid_to > v_tax_point)
             order by p.percent, t.valid_from desc) r), '[]'::jsonb)));
end;
$fn$;
revoke execute on function public.invoice_tax_rules(public.invoices) from public, anon, authenticated;

-- ── the snapshot with them, its fingerprint restated over it ───────────────
create or replace function public.invoice_legal_snapshot_ruled(p_invoice public.invoices)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rules jsonb := public.invoice_tax_rules(p_invoice);
  v_body jsonb;
begin
  if v_rules is null or p_invoice.legal_snapshot is null then
    return p_invoice.legal_snapshot;
  end if;
  v_body := (p_invoice.legal_snapshot - 'fingerprint') || jsonb_build_object('tax_rules', v_rules);
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end;
$fn$;
revoke execute on function public.invoice_legal_snapshot_ruled(public.invoices) from public, anon, authenticated;

-- ── invoice_legal_freeze: the snapshot it builds names the rules ───────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_legal_freeze()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$      new.workspace_id, new.member_id, new.parties);$o$,
    $n$      new.workspace_id, new.member_id, new.parties);
    -- #5295: the dated rules the issue read, named, with the days that chose them
    new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);$n$);
  if v_def is null then raise exception 'invoice_legal_freeze: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1224);
