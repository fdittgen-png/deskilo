-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_units_seed(p_workspace_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.workspace_units (workspace_id, code, dimension, factor_num, factor_den, un_ece_code, built_in, sort_order)
  select p_workspace_id, b.code, b.dimension, b.num, b.den, b.ece, true, b.ord
    from (values
      ('piece', 'count', 1, 1, 'C62', 10),
      ('g', 'mass', 1, 1, 'GRM', 20), ('kg', 'mass', 1000, 1, 'KGM', 30),
      ('ml', 'volume', 1, 1, 'MLT', 40), ('cl', 'volume', 10, 1, 'CLT', 50), ('l', 'volume', 1000, 1, 'LTR', 60),
      ('mm', 'length', 1, 1000, 'MMT', 70), ('cm', 'length', 1, 100, 'CMT', 80), ('m', 'length', 1, 1, 'MTR', 90),
      ('km', 'length', 1000, 1, 'KMT', 100),
      ('m2', 'area', 1, 1, 'MTK', 110),
      ('min', 'time', 1, 1, 'MIN', 120), ('h', 'time', 60, 1, 'HUR', 130)
    ) as b (code, dimension, num, den, ece, ord)
  on conflict (workspace_id, code) do nothing;
$function$
