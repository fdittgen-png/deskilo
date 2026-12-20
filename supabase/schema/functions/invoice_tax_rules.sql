-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_tax_rules(p_invoice invoices)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text := public.invoice_issuer_country(p_invoice.workspace_id, p_invoice.legal_snapshot);
  v_issue_day date := public.workspace_today(p_invoice.workspace_id);
  v_tax_point date;
begin
  if p_invoice.credit_of_invoice_id is not null then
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
$function$
