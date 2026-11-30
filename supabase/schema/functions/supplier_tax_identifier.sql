-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_tax_identifier(p_raw text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v text := upper(regexp_replace(coalesce(p_raw, ''), '[ .\-]', '', 'g'));
  v_prefix text;
  v_body text;
  v_pattern text;
begin
  if v !~ '^[A-Z]{2}[A-Z0-9]+$' then return null; end if;
  v_prefix := left(v, 2);
  v_body := substr(v, 3);
  select t.value ->> 'pattern' into v_pattern
    from public.tax_reference t
   where t.domain = 'vat_id_pattern' and t.country = v_prefix
     and t.valid_from <= current_date
     and (t.valid_to is null or t.valid_to > current_date)
   limit 1;
  if v_pattern is null or v_body !~ ('^(?:' || v_pattern || ')$') then return null; end if;
  return jsonb_build_object('scheme', 'vat', 'jurisdiction', v_prefix, 'value', v_prefix || v_body);
end;
$function$
