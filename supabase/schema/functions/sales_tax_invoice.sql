-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_tax_invoice(p_workspace_id uuid, p_member_id uuid, p_postal text, p_lines jsonb, p_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rate jsonb := public.sales_tax_zip_rate(p_postal, p_on);
  v_state text := v_rate ->> 'state';
  v_cert jsonb;
  v_missing text[] := '{}';
  v_lines jsonb := '[]'::jsonb;
  v_totals jsonb := '[]'::jsonb;
  v_line jsonb;
  v_kind text;
  v_supply text;
  v_status text;
  v_bucket text;
  v_basis text;
  v_pct numeric := 0;
  v_group record;
  v_comp jsonb;
  v_comps jsonb;
  v_tax bigint;
  v_vat bigint;
  v_entry jsonb;
  v_used_cert boolean := false;
  v_sum bigint := 0;
  v_s_net bigint;
  v_s_vat bigint;
  v_left bigint;
  v_last bigint;
  v_ord bigint;
  v_out jsonb;
begin
  select coalesce(sum((l ->> 'amount_cents')::bigint), 0) into v_sum
    from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l;
  if v_rate is null then
    return jsonb_build_object('lines', coalesce(p_lines, '[]'::jsonb), 'vat_totals', '[]'::jsonb,
                              'total_cents', v_sum, 'missing', jsonb_build_array('sales_tax_rate_unset'),
                              'certificate', null);
  end if;
  select coalesce(sum((c ->> 'percent')::numeric), 0) into v_pct
    from jsonb_array_elements(v_rate -> 'components') c;
  v_cert := public.sales_tax_certificate_of(p_workspace_id, p_member_id, v_state, p_on);

  for v_line in
    select t.l from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) with ordinality t(l, o) order by t.o
  loop
    v_kind := coalesce(v_line ->> 'kind', '');
    v_supply := case when v_line ->> 'supply' = 'general' then 'general' else 'property' end;
    -- A payment or an expense credited on the invoice is not a supply.
    v_status := case when v_kind in ('payment', 'expense') then 'not_applicable'
                     else public.sales_tax_status(v_state, v_kind, v_supply, p_on) end;
    if v_status is null then
      if not 'sales_tax_taxability_unset' = any (v_missing) then
        v_missing := array_append(v_missing, 'sales_tax_taxability_unset');
      end if;
      v_status := 'not_applicable';
    end if;
    v_basis := case when v_status = 'taxable' and v_cert is not null then 'certificate'
                    when v_status = 'exempt' then 'statute' else '' end;
    v_bucket := case v_status
                  when 'taxable' then case when v_cert is not null then 'E' else 'S' end
                  when 'exempt' then 'E' else 'O' end;
    if v_basis = 'certificate' then v_used_cert := true; end if;
    v_lines := v_lines || (v_line || jsonb_build_object(
      'vat_percent', case when v_bucket = 'S' then v_pct else 0 end,
      'vat_category', v_bucket,
      'taxability', v_status,
      'exemption_basis', v_basis,
      'net_cents', (v_line ->> 'amount_cents')::bigint,
      'tax_cents', 0));
  end loop;

  for v_group in
    select g.cat, g.basis, g.net
      from (select l ->> 'vat_category' as cat, l ->> 'exemption_basis' as basis,
                   sum((l ->> 'amount_cents')::bigint) as net
              from jsonb_array_elements(v_lines) l
             where (l ->> 'amount_cents')::bigint > 0 or (l ->> 'vat_percent')::numeric > 0
             group by 1, 2) g
     order by case g.cat when 'S' then 1 when 'E' then 2 else 3 end, g.basis
  loop
    v_comps := '[]'::jsonb;
    v_vat := 0;
    if v_group.cat = 'S' then
      for v_comp in select c from jsonb_array_elements(v_rate -> 'components') c loop
        v_tax := round(v_group.net * (v_comp ->> 'percent')::numeric / 100)::bigint;
        v_vat := v_vat + v_tax;
        v_comps := v_comps || jsonb_build_object(
          'scheme', 'SALES_TAX', 'authority', 'US-' || v_state, 'level', v_comp ->> 'level',
          'name', v_comp ->> 'label', 'percent', (v_comp ->> 'percent')::numeric,
          'base_cents', v_group.net, 'tax_cents', v_tax);
      end loop;
    end if;
    v_entry := jsonb_build_object(
      'percent', case when v_group.cat = 'S' then v_pct else 0 end,
      'category', v_group.cat,
      'gross_cents', v_group.net + v_vat,
      'net_cents', v_group.net,
      'vat_cents', v_vat,
      'state', v_state,
      'jurisdiction', public.sales_tax_zip(p_postal));
    if v_group.cat = 'S' then
      v_entry := v_entry || jsonb_build_object('components', v_comps);
    end if;
    if v_group.basis <> '' then
      v_entry := v_entry || jsonb_build_object('exemption_basis', v_group.basis);
    end if;
    if v_group.basis = 'certificate' then
      v_entry := v_entry || jsonb_build_object('certificate', v_cert);
    end if;
    v_totals := v_totals || v_entry;
  end loop;

  -- The price of a line is its net plus its share of the taxed entry's tax
  -- (the last taxed line takes the rounding remainder): the document keeps
  -- the invariant of every other country -- the lines add up to the total --
  -- and `net_cents` is the price the customer is quoted.
  select (t ->> 'net_cents')::bigint, (t ->> 'vat_cents')::bigint into v_s_net, v_s_vat
    from jsonb_array_elements(v_totals) t where t ->> 'category' = 'S' limit 1;
  if found then
    select max(x.o) into v_last
      from jsonb_array_elements(v_lines) with ordinality x(l, o) where x.l ->> 'vat_category' = 'S';
    v_left := v_s_vat;
    v_out := '[]'::jsonb;
    for v_line, v_ord in
      select x.l, x.o from jsonb_array_elements(v_lines) with ordinality x(l, o) order by x.o
    loop
      if v_line ->> 'vat_category' = 'S' then
        v_tax := case when v_ord = v_last then v_left
                      when v_s_net = 0 then 0
                      else round((v_line ->> 'net_cents')::bigint * v_s_vat::numeric / v_s_net)::bigint end;
        v_left := v_left - v_tax;
        v_line := v_line || jsonb_build_object(
          'tax_cents', v_tax, 'amount_cents', (v_line ->> 'net_cents')::bigint + v_tax);
      end if;
      v_out := v_out || v_line;
    end loop;
    v_lines := v_out;
  end if;

  return jsonb_build_object(
    'lines', v_lines,
    'vat_totals', v_totals,
    'total_cents', coalesce((select sum((l ->> 'amount_cents')::bigint)
                               from jsonb_array_elements(v_lines) l), 0),
    'missing', to_jsonb(v_missing),
    'certificate', case when v_used_cert then v_cert end);
end;
$function$
