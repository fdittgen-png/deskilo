-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_lines(p_first jsonb, p_charge jsonb, p_total bigint, p_shares jsonb, p_digits integer, p_have jsonb, p_taken jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_left jsonb := p_have;
  v_parts jsonb;
  v_part jsonb;
  v_at integer;
  v_own jsonb;
begin
  select jsonb_agg(jsonb_build_object('rate', s.vat_rate_id, 'units', s.units, 'had', exists (
           select 1 from jsonb_array_elements(p_have) h where h ->> 'vat_rate_id' is not distinct from s.vat_rate_id::text)))
    into v_parts from public.document_charge_split(p_total, p_shares) s;
  for v_part in select e from jsonb_array_elements(v_parts) e loop
    select min(i)::integer - 1 into v_at from jsonb_array_elements(v_left) with ordinality t(h, i)
     where case when (v_part ->> 'had')::boolean then h ->> 'vat_rate_id' is not distinct from v_part ->> 'rate'
                else not exists (select 1 from jsonb_array_elements(v_parts) o where o ->> 'rate' is not distinct from h ->> 'vat_rate_id') end;
    v_own := coalesce(v_left -> v_at, '{}'::jsonb);
    if v_at is not null then v_left := v_left - v_at; end if;
    if p_taken @> jsonb_build_array(v_own ->> 'line_id') then v_own := '{}'::jsonb; end if;
    if v_own ->> 'line_no' ~ '^[0-9]{1,4}$' then
      if p_taken @> jsonb_build_array((v_own ->> 'line_no')::integer) then v_own := v_own - 'line_no'; end if;
    end if;
    v_out := v_out || jsonb_build_array(p_first || jsonb_strip_nulls(jsonb_build_object(
      'line_id', coalesce(v_own ->> 'line_id', gen_random_uuid()::text), 'line_no', v_own -> 'line_no', 'origin', v_own -> 'origin',
      'vat_rate_id', v_part -> 'rate', 'charge', p_charge,
      'unit_price', case when p_total is not null
                         then trim_scale(((v_part ->> 'units')::numeric / 10::numeric ^ p_digits))::text end)));
  end loop;
  return v_out;
end;
$function$
