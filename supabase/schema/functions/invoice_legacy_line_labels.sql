-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legacy_line_labels(p_lines jsonb, p_format_locale text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_c jsonb;
  v_sep text := public.format_locale_decimal_separator(p_format_locale);
  v_desc text;
  v_qty text;
  v_unit text;
  v_cur text;
  v_price numeric;
  v_base numeric;
  v_exp integer;
begin
  for v_line in select l from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l loop
    v_c := v_line -> 'commercial';
    if jsonb_typeof(v_c) = 'object' and v_c ->> 'version' = '1' then
      v_qty := v_c ->> 'quantity';
      -- an integer reader reads quantity 1 on every line: only exactly one piece is stated truly by it
      if v_qty::numeric <> 1 or coalesce(v_c #>> '{unit,code}', '') <> 'piece' then
        -- a credit line copies its invoice line: its description, never the invoice line's measure
        v_desc := public.invoice_line_description(v_line);
        v_unit := coalesce(v_c #>> '{unit,label}', '');
        v_cur := v_c #>> '{unit_price,currency}';
        v_exp := public.currency_minor_digits(v_cur);
        v_price := (v_c #>> '{unit_price,amount}')::numeric;
        if scale(v_price) < v_exp then v_price := round(v_price, v_exp); end if;
        v_base := coalesce(nullif(v_c #>> '{unit_price,base_quantity}', ''), '1')::numeric;
        v_line := v_line || jsonb_build_object(
          'label', v_desc || ' · ' || replace(v_qty, '.', v_sep) || ' ' || v_unit
            || ' × ' || replace(v_price::text, '.', v_sep) || ' ' || v_cur
            || case when v_base <> 1 then ' / ' || replace(trim_scale(v_base)::text, '.', v_sep) || ' ' || v_unit
                    else '' end,
          'commercial', v_c || jsonb_build_object('description', v_desc));
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return v_out;
end;
$function$
