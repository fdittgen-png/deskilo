-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_paired(p_matches jsonb, p_sales jsonb, p_purchase jsonb)
 RETURNS TABLE(sale jsonb, purchase jsonb)
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  v_left jsonb := coalesce(p_purchase -> 'lines', '[]');
  v_alone jsonb := '[]';
  v_line jsonb;
  v_step int;
begin
  for v_step in 1 .. 2 loop
    for v_line in select e from jsonb_array_elements(case v_step when 1 then coalesce(p_sales -> 'lines', '[]') else v_alone end) with ordinality x(e, i) order by i loop
      sale := v_line;
      purchase := null;
      if v_step = 1 then
        select x.e into purchase from jsonb_array_elements(v_left) x(e)
         where x.e ->> 'id' in (p_matches ->> (v_line ->> 'id'), v_line ->> 'id') order by (x.e ->> 'id' = v_line ->> 'id') limit 1;
        if purchase is null then
          v_alone := v_alone || jsonb_build_array(v_line);
          continue;
        end if;
      else
        select x.e into purchase from jsonb_array_elements(v_left) with ordinality x(e, i)
         where public.interworkspace_same_text(v_line, x.e) order by x.i limit 1;
      end if;
      v_left := (select coalesce(jsonb_agg(x.e order by x.i), '[]') from jsonb_array_elements(v_left) with ordinality x(e, i)
                  where x.e ->> 'id' is distinct from purchase ->> 'id');
      return next;
    end loop;
  end loop;
  sale := null;
  for purchase in select e from jsonb_array_elements(v_left) with ordinality x(e, i) order by i loop
    return next;
  end loop;
end;
$function$
