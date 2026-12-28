-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_card_problem(p_workspace_id uuid, p_card jsonb, p_claims boolean)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if jsonb_typeof(p_card) is distinct from 'object' or length(p_card ->> 'tax_number') > 60
     or (p_claims and (coalesce(length(p_card ->> 'name'), 0) not between 1 and 300
                       or not public.country_code_ok(coalesce(p_card ->> 'country', ''), true)))
     or coalesce(p_card ->> 'environment', '') not in ('live', 'test') or not public.server_origin_valid(p_card ->> 'origin')
     or not pg_input_is_valid(coalesce(p_card ->> 'installation_id', ''), 'uuid')
     or (p_claims and not pg_input_is_valid(coalesce(p_card ->> 'trade_business_id', ''), 'uuid')) then
    return 'malformed';
  end if;
  return case
    when (p_card ->> 'installation_id')::uuid = public.installation_id()
      or (p_card ->> 'trade_business_id')::uuid = (select t.trade_business_id from public.trade_businesses t where t.workspace_id = p_workspace_id)
      then 'same_business'
    when p_card ->> 'origin' <> all (public.instance_linked_servers()) then 'server_not_allowed'
    when p_card ->> 'environment' <> public.business_environment(p_workspace_id) then 'environment_differs'
  end;
end;
$function$
