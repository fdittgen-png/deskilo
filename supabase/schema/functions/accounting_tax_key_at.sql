-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_tax_key_at(p_workspace_id uuid, p_rate_id uuid, p_on date)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.vat_rates;
  v_country text;
  v_treatment text;
  v_percent text;
begin
  select * into r from public.accounting_tax_rate_at(p_rate_id, p_on);
  if r.id is null or r.workspace_id <> p_workspace_id then
    raise exception 'this rate is not of this space' using errcode = 'DKA03';
  end if;
  select upper(w.country_code) into v_country from public.workspaces w where w.id = p_workspace_id;
  v_treatment := case r.category
    when 'S' then case when r.percent > 0 then 'taxed' else 'zeroRated' end
    when 'Z' then 'zeroRated'
    when 'E' then 'exempt'
    else 'outOfScope' end;
  v_percent := case when v_treatment = 'taxed' then regexp_replace(regexp_replace(r.percent::text, '(\.[0-9]*?)0+$', '\1'), '\.$', '') else '0' end;
  return 'VAT|' || v_country || '|' || v_treatment || '|' || v_percent || '|' || extract(year from r.valid_from)::int::text;
end;
$function$
