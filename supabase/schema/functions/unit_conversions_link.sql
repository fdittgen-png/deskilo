-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_conversions_link(p_workspace_id uuid, p_code text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.unit_conversions (workspace_id, from_unit, to_unit, factor_num, factor_den)
  select a.workspace_id, a.code, b.code,
         (a.factor_num * b.factor_den) / gcd(a.factor_num * b.factor_den, a.factor_den * b.factor_num),
         (a.factor_den * b.factor_num) / gcd(a.factor_num * b.factor_den, a.factor_den * b.factor_num)
    from public.workspace_units a
    join public.workspace_units b
      on b.workspace_id = a.workspace_id and b.dimension = a.dimension and b.code <> a.code
   where a.workspace_id = p_workspace_id and a.dimension <> 'package' and (a.code = p_code or b.code = p_code)
     and (a.factor_num * b.factor_den > a.factor_den * b.factor_num
          or (a.factor_num * b.factor_den = a.factor_den * b.factor_num and a.code < b.code))
  on conflict do nothing;
$function$
