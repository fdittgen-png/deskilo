-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_sgtin96_decode(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  b bit(96);
  v_part int;
  v_cpbits int; v_cpdig int; v_irbits int; v_irdig int;
  v_cp text; v_ir text; v_body text;
begin
  if p_code is null or p_code !~ '^30[0-9A-F]{22}$' then
    return null;
  end if;
  b := ('x' || p_code)::bit(96);
  v_part := public.stock_bits_value(substring(b from 12 for 3))::int;
  select t.cb, t.cd, t.ib, t.idg into v_cpbits, v_cpdig, v_irbits, v_irdig
    from (values (0, 40, 12, 4, 1), (1, 37, 11, 7, 2), (2, 34, 10, 10, 3), (3, 30, 9, 14, 4),
                 (4, 27, 8, 17, 5), (5, 24, 7, 20, 6), (6, 20, 6, 24, 7)) t (p, cb, cd, ib, idg)
   where t.p = v_part;
  if v_cpbits is null then
    return null;
  end if;
  v_cp := lpad(public.stock_bits_value(substring(b from 15 for v_cpbits))::text, v_cpdig, '0');
  v_ir := lpad(public.stock_bits_value(substring(b from 15 + v_cpbits for v_irbits))::text, v_irdig, '0');
  -- the item reference starts with the indicator digit; the rest follows the company prefix
  v_body := substring(v_ir from 1 for 1) || v_cp || substring(v_ir from 2);
  if length(v_body) <> 13 then
    return null;
  end if;
  return jsonb_build_object('filter', public.stock_bits_value(substring(b from 9 for 3))::int, 'partition', v_part,
    'gtin14', v_body || public.stock_gtin_check_digit(v_body)::text,
    'serial', public.stock_bits_value(substring(b from 59 for 38))::text);
end;
$function$
