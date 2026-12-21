-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.country_known(p_code text, p_list text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if p_list is null or p_list not in ('operating', 'postal') then
    perform public.refuse('DKX08', jsonb_build_object('field', 'list', 'reason', 'list_unknown'),
      format('%s is not a country list', coalesce(p_list, 'null')));
  end if;
  -- the same rows the app's two lists are read from: no second country table
  return public.country_code_ok(p_code, false)
     and exists (select 1 from public.tax_reference t
                  where t.domain = case p_list when 'operating' then 'country' else 'postal_country' end
                    and t.country = p_code);
end;
$function$
