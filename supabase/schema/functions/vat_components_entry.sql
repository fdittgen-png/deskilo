-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_components_entry(p_country text, p_percent numeric, p_net bigint, p_vat bigint, p_on date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_def jsonb := case when p_on is null then public.vat_percent_components(p_country, p_percent)
                      else public.vat_percent_components_on(p_country, p_percent, p_on) end;
  v_out jsonb := '[]'::jsonb;
  v_left bigint := p_vat;
  v_n int;
  v_c jsonb;
  v_tax bigint;
begin
  if v_def is null then return '{}'::jsonb; end if;
  v_n := jsonb_array_length(v_def);
  for i in 0 .. v_n - 1 loop
    v_c := v_def -> i;
    -- Each component is rounded on the same base; the last takes the rest
    -- so that the components always add up to the entry's tax.
    v_tax := case when i = v_n - 1 then v_left
                  else round(p_net * (v_c ->> 'percent')::numeric / 100)::bigint end;
    v_left := v_left - v_tax;
    v_out := v_out || jsonb_build_object(
      'scheme', v_c ->> 'scheme', 'authority', v_c ->> 'authority',
      'percent', (v_c ->> 'percent')::numeric, 'base_cents', p_net, 'tax_cents', v_tax);
  end loop;
  return jsonb_build_object('components', v_out);
end;
$function$
