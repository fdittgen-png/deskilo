-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_give_free(p_row take_on_rows, p_kind text, p_keep uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w constant uuid := p_row.workspace_id;
  v_vat text := coalesce(public.supplier_tax_identifier(p_row.data ->> 'vat_id') ->> 'value', '');
  v_number text := btrim(coalesce(p_row.data ->> 'number', ''));
  v_code text := btrim(coalesce(p_row.data ->> 'barcode', ''));
  s public.suppliers;
  i public.services;
begin
  if p_kind = 'suppliers' then
    for s in select x.* from public.suppliers x
              where x.workspace_id = w and x.id is distinct from p_keep
                and ((v_vat <> '' and x.tax_identifier = v_vat) or (v_number <> '' and x.supplier_number = v_number))
                and x.id in (select public.take_on_withdrawn(w, 'suppliers', array[x.id])) loop
      perform public.save_supplier(w, s.id, s.name, case when s.tax_identifier is distinct from v_vat then s.tax_id_entered end,
        s.tax_id_kind, s.street, s.postal_code, s.city, s.country_code, s.contact,
        -- a number has at most 20 signs
        case when s.supplier_number = v_number then left(s.supplier_number, 15) || ' ' || left(s.id::text, 4) else s.supplier_number end,
        s.subdivision);
    end loop;
  elsif p_kind = 'items' and v_code <> '' then
    for i in select x.* from public.services x join public.item_codes c on c.item_id = x.id
              where c.workspace_id = w and c.code = v_code and x.id is distinct from p_keep
                and x.id in (select public.take_on_withdrawn(w, 'items', array[x.id])) loop
      perform public.save_stock_item_v1(w, i.id, i.stock_revision, public.take_on_request(p_row, 'free:' || i.id || ':' || i.stock_revision),
        jsonb_build_object('codes', (select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit,
                                              'variant_id', c.variant_id) order by c.code collate "C"), '[]'::jsonb)
                                       from public.item_codes c where c.item_id = i.id and c.code <> v_code)));
    end loop;
  end if;
end;
$function$
