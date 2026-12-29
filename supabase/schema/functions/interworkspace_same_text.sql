-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_same_text(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(bool_or(case when a.l #>> '{unit,code}' is not distinct from b.l #>> '{unit,code}' then left(btrim(a.l ->> 'description'), 300) = left(btrim(b.l ->> 'description'), 300)
    when b.l -> 'unit' is null then left(public.interworkspace_line_text(a.l, false), 300) = left(btrim(b.l ->> 'description'), 300)
    when a.l -> 'unit' is null then left(public.interworkspace_line_text(b.l, false), 300) = left(btrim(a.l ->> 'description'), 300) end), false)
    from (values (p_a), (public.interworkspace_variant_text(p_a))) a(l) cross join (values (p_b), (public.interworkspace_variant_text(p_b))) b(l);
$function$
