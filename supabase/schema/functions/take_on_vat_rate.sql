-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_vat_rate(p_workspace uuid, p_text text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_percent numeric := public.take_on_decimal(p_text, 'vat_rate', 6);
  v_found uuid[];
begin
  if v_percent is null then return null; end if;
  select array_agg(r.id) into v_found from public.vat_rates r
   where r.workspace_id = p_workspace and r.active and r.percent = v_percent;
  if v_found is null then
    perform public.refuse('DKG11', '{"field": "vat_rate", "reason": "unknown"}'::jsonb, 'the business has no active rate of this percentage');
  elsif cardinality(v_found) > 1 then
    perform public.refuse('DKG11', '{"field": "vat_rate", "reason": "ambiguous"}'::jsonb, 'the business has several active rates of this percentage');
  end if;
  return v_found[1];
end;
$function$
