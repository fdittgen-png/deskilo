-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_policies_valid(p_policies jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_policies is null or p_policies = 'null'::jsonb then true
    when jsonb_typeof(p_policies) <> 'object' then false
    else not exists (select 1 from jsonb_each(p_policies) e
                      where e.key not in ('partial_delivery', 'delivery_charges')
                         or jsonb_typeof(e.value) not in ('boolean', 'null'))
  end;
$function$
