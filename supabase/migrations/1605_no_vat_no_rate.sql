-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the signatures stay; an app of the last release gets one key more in a refusal and shows it beside the sentence it knows)
--
-- A business that charges no VAT uses none of its rates. A rate stands in most businesses, because the country brings it, and one
-- of them is the default. The small-business scheme got that default on each line of a quote, an invoice and a deposit, and
-- the invoice was then refused because the business charges no VAT.
--
--   * Whether a rate is used follows from whether the business charges VAT. No stored row changes here: a business that
--     charges VAT again finds its rates, the default and the rate of each service as they were.
--   * This holds for a quote, an invoice, a deposit, a receipt of the till, the accessories of a month and the work of a project.
--   * A charge that was recorded with VAT keeps it. An invoice with such a charge is still refused, and the refusal now names the
--     line and its rate beside the key it always had: line_2_vat_charged:20.
--   * The bill of a supplier for a project is the one place that still reads the default rate: there it stands for the VAT the
--     supplier charges, which the business pays whether or not it charges VAT itself.

-- a definition with one passage replaced; null when the passage is not there exactly [p_times] times
create function pg_temp.passage_replace(p_def text, p_old text, p_new text, p_times int default 1) returns text language sql as $fn$
  select case when length(p_def) - length(replace(p_def, p_old, '')) = p_times * length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
revoke execute on function pg_temp.passage_replace(text, text, text, int) from public, anon;

-- ── the two readings of a rate ──────────────────────────────────────────────────────────────────────────────────────
-- the default rate of a business; none while it charges no VAT
-- restates 0182
CREATE OR REPLACE FUNCTION public.workspace_default_vat_rate_id(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from public.vat_rates
   where workspace_id = p_workspace_id and is_default and active and public.workspace_charges_vat(p_workspace_id)
   limit 1;
$function$;
revoke execute on function public.workspace_default_vat_rate_id(uuid) from public, anon, authenticated;

-- the rate of a line of a draft: its own, the one of its goods, else the default; none while the business charges no VAT
-- restates 1472
CREATE OR REPLACE FUNCTION public.draft_line_rate_id(p_workspace_id uuid, p_line jsonb)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.workspace_charges_vat(p_workspace_id) then
    coalesce(nullif(p_line ->> 'vat_rate_id', '')::uuid,
           case when p_line ->> 'supply' = 'goods' then (
             select coalesce(s.vat_rate_id, public.item_rate_in_force(p_workspace_id, s.id, 'vat_rate_id')) from public.services s
              where s.workspace_id = p_workspace_id and s.id::text = p_line ->> 'item_id') end,
           public.workspace_default_vat_rate_id(p_workspace_id)) end
$function$;
revoke execute on function public.draft_line_rate_id(uuid, jsonb) from public, anon, authenticated;

-- the line of a supplier's bill for the work [e] of a project
-- restates 1398
CREATE OR REPLACE FUNCTION public.project_bill_line(title text, e project_entries)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 qty numeric := case when e.kind='Time' then round(e.minutes/60.0,6) else coalesce(e.quantity,1) end;
 minor numeric := power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id=e.workspace_id)));
 line jsonb := jsonb_build_object('description',title||' · '||e.label,'quantity',qty,'unit',case when e.kind='Time' then 'hour' else coalesce(e.unit,'piece') end);
 net bigint;
 gross bigint;
 rate numeric;
begin
 if e.cost_net is null then return line||jsonb_build_object('gross_cents',round(e.cost*minor*qty)); end if;
 net:=round(e.cost_net*minor*qty);
 rate:=coalesce(
  (select l.tax_rate_percent from public.purchase_lines l
    join public.purchase_documents d on d.workspace_id=l.workspace_id and d.id=l.purchase_id
   where d.workspace_id=e.workspace_id and d.supplier_id=e.supplier and d.kind='bill' and d.state in ('pending','approved')
    and l.tax_rate_percent is not null order by d.created_datetime desc,l.line_no limit 1),
  -- the usual rate of the country, for the VAT the supplier charges: read as it stands, also where the business itself charges none
  public.vat_rate_percent_at((select r.id from public.vat_rates r where r.workspace_id=e.workspace_id and r.is_default and r.active limit 1),e.day));
 if rate is null then return line||jsonb_build_object('gross_cents',net); end if;
 gross:=round(net*(100+rate)/100);
 return line||jsonb_build_object('gross_cents',gross,'net_cents',net,'tax_cents',gross-net,'tax_rate_percent',rate);
end $function$;
revoke execute on function public.project_bill_line(text, public.project_entries) from public, anon, authenticated;

-- ── what the refusal names ──────────────────────────────────────────────────────────────────────────────────────────
-- The lines of [p_lines] with VAT on them and their rates, as keys of a refusal (line_2_vat_charged:20), for an invoice that
-- [p_essentials] refuses because its business charges no VAT; nothing for any other invoice.
create function public.invoice_lines_charged_vat(p_essentials text[], p_lines jsonb) returns text[]
language sql immutable set search_path = 'public' as $fn$
  select coalesce(array_agg('line_' || l.no || '_vat_charged:' || trim_scale((l.line ->> 'vat_percent')::numeric) order by l.no), '{}')
    from jsonb_array_elements(p_lines) with ordinality l(line, no)
   where 'vat_charged_not_registered' = any (p_essentials) and (l.line ->> 'vat_percent')::numeric > 0
$fn$;
revoke execute on function public.invoice_lines_charged_vat(text[], jsonb) from public, anon, authenticated;

-- ── where a line gets its rate ──────────────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v text;
begin
  -- an invoice, the dry run of a quote and a deposit. A rental keeps the rate it was charged with, as before
  v := pg_get_functiondef('public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)'::regprocedure);
  v := pg_temp.passage_replace(v, 'elsif v_regime <> ''not_subject'' then', 'elsif v_regime = ''vat_registered'' then');
  v := pg_temp.passage_replace(v, 'v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);',
    'v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);'
    || ' v_essentials := v_essentials || public.invoice_lines_charged_vat(v_essentials, v_lines);');
  if v is null then raise exception 'standalone_invoice_issue_core is not as expected' using errcode = 'DKN02'; end if;
  execute v;

  -- what an invoice lacks asks by the regime its own document states, and reads the default rate as it stands, as before
  v := pg_temp.passage_replace(pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'invoice_essentials_missing')),
    'v_rate := public.workspace_default_vat_rate_id(p_workspace_id);',
    'v_rate := (select r.id from public.vat_rates r where r.workspace_id = p_workspace_id and r.is_default and r.active limit 1);');
  if v is null then raise exception 'invoice_essentials_missing is not as expected' using errcode = 'DKN02'; end if;
  execute v;

  -- the invoice of a member's month: only its refusal changes. Patched where it stands, never stated whole here: another
  -- migration of these days changes the same function, and a whole text would take that back
  v := pg_temp.passage_replace(pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'create_invoice')),
    'v_essentials := v_essentials || v_st_missing;',
    'v_essentials := v_essentials || public.invoice_lines_charged_vat(v_essentials, v_lines) || v_st_missing;');
  if v is null then raise exception 'create_invoice is not as expected' using errcode = 'DKN02'; end if;
  execute v;

  -- a receipt of the till
  v := pg_temp.passage_replace(pg_get_functiondef('public.counter_line_compute(uuid, jsonb, integer, text, date)'::regprocedure),
    'if v_regime <> ''not_subject'' then', 'if v_regime = ''vat_registered'' then');
  if v is null then raise exception 'counter_line_compute is not as expected' using errcode = 'DKN02'; end if;
  execute v;

  -- the accessories of a month, by the half day and by the day
  v := pg_temp.passage_replace(pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'member_statement')),
    'public.vat_rate_percent_at(a.vat_rate_id, v_tax_point)',
    'public.vat_rate_percent_at(case when (select public.workspace_charges_vat(v_member.workspace_id)) then a.vat_rate_id end, v_tax_point)', 2);
  if v is null then raise exception 'member_statement is not as expected' using errcode = 'DKN02'; end if;
  execute v;

  -- the work of a project: rates that differ between two days concern only a business that charges them
  v := pg_temp.passage_replace(pg_get_functiondef((select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'project_invoice_entries')),
    'coalesce(vat_regime,''not_subject'')<>''not_subject''', 'vat_regime=''vat_registered''');
  if v is null then raise exception 'project_invoice_entries is not as expected' using errcode = 'DKN02'; end if;
  execute v;
end
$patch$;

select public.set_deskilo_schema_version(1605);
