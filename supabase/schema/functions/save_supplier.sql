-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier(p_workspace_id uuid, p_supplier_id uuid, p_name text, p_tax_id text, p_tax_id_kind text, p_street text, p_postal_code text, p_city text, p_country_code text, p_contact text, p_number text, p_subdivision text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.supplier_guard(p_workspace_id);
  v_name text := btrim(coalesce(p_name, ''));
  v_entered text := btrim(coalesce(p_tax_id, ''));
  v_kind text := coalesce(nullif(p_tax_id_kind, ''), 'vat');
  v_value text := coalesce(public.supplier_tax_identifier(p_tax_id) ->> 'value', '');
  v_number text := btrim(coalesce(p_number, ''));
  v_id uuid := p_supplier_id;
begin
  if char_length(v_name) not between 1 and 300 then
    raise exception 'a supplier needs a name of 1-300 characters' using errcode = 'P0001';
  end if;
  if v_kind not in ('vat', 'vat_group') then raise exception 'unknown identifier kind' using errcode = 'P0001'; end if;
  if v_value <> '' and v_kind = 'vat' and exists (
       select 1 from public.suppliers s
        where s.workspace_id = p_workspace_id and s.tax_identifier = v_value
          and s.tax_id_kind = 'vat' and s.id is distinct from p_supplier_id) then
    raise exception 'another supplier already has this tax identifier' using errcode = 'P0001';
  end if;
  if v_number <> '' and exists (
       select 1 from public.suppliers s
        where s.workspace_id = p_workspace_id and s.supplier_number = v_number
          and s.id is distinct from p_supplier_id) then
    raise exception 'this supplier number is already used' using errcode = 'P0001';
  end if;
  if p_supplier_id is null then
    insert into public.suppliers
      (workspace_id, supplier_number, name, tax_id_entered, tax_identifier, tax_id_kind,
       street, postal_code, city, country_code, contact, created_by, subdivision)
    values (p_workspace_id,
            case when v_number = '' then public.supplier_next_number(p_workspace_id) else v_number end,
            v_name, left(v_entered, 60), v_value, v_kind,
            coalesce(p_street, ''), coalesce(p_postal_code, ''), coalesce(p_city, ''),
            upper(coalesce(p_country_code, '')), coalesce(p_contact, ''), v_member,
            public.subdivision_code(p_subdivision))
    returning id into v_id;
  else
    update public.suppliers set
      name = v_name, tax_id_entered = left(v_entered, 60), tax_identifier = v_value,
      tax_id_kind = v_kind, street = coalesce(p_street, ''),
      postal_code = coalesce(p_postal_code, ''), city = coalesce(p_city, ''),
      country_code = upper(coalesce(p_country_code, '')), contact = coalesce(p_contact, ''),
      subdivision = case when p_subdivision is null then subdivision else public.subdivision_code(p_subdivision) end,
      supplier_number = case when v_number = '' then supplier_number else v_number end
     where id = p_supplier_id and workspace_id = p_workspace_id;
    if not found then raise exception 'unknown supplier' using errcode = 'P0001'; end if;
  end if;
  return v_id;
end;
$function$
