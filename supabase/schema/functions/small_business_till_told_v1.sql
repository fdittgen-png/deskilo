-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_till_told_v1(p_workspace_id uuid, p_year integer, p_limit_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', null, 'you may not confirm this');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  if exists (select 1 from public.small_business_till_told d where d.workspace_id = p_workspace_id and d.year = p_year and d.limit_key = p_limit_key) then
    return;
  end if;
  if not exists (select 1 from jsonb_array_elements(public.small_business_turnover_of(p_workspace_id, p_year) -> 'limits') l
                  where l ->> 'key' = p_limit_key and l ->> 'passed_on' is not null and l ->> 'passed_on_invoices' is null) then
    raise exception 'the till did not pass this limit' using errcode = 'DKN02', detail = 'limit';
  end if;
  insert into public.small_business_till_told (workspace_id, year, limit_key) values (p_workspace_id, p_year, p_limit_key)
  on conflict (workspace_id, year, limit_key) do nothing;
end;
$function$
