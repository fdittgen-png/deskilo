-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_capacity_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return jsonb_build_object(
    'businesses', public.instance_business_count(),
    'limit', (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer,
    'limit_min', (select d.min_value::integer from public.setting_definitions d where d.key = 'instance.max_businesses'),
    'limit_max', (select d.max_value::integer from public.setting_definitions d where d.key = 'instance.max_businesses'),
    'new_businesses', public.setting_value(null, 'instance.new_businesses') #>> '{}',
    'database_bytes', pg_database_size(current_database()),
    'people', (select count(*) from auth.users u where u.deleted_at is null and not coalesce(u.is_anonymous, false)),
    'tables', (select jsonb_agg(jsonb_build_object('name', t.name, 'bytes', t.bytes) order by t.bytes desc, t.name)
                 from (select c.relname as name, pg_total_relation_size(c.oid) as bytes
                         from pg_class c
                        where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
                        order by pg_total_relation_size(c.oid) desc, c.relname
                        limit 10) t));
end;
$function$
