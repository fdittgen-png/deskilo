CREATE OR REPLACE FUNCTION public.feature_registry()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(e.feature_key,
           jsonb_build_object('parent', e.parent, 'default', e.default_on, 'core', e.core)
           || case when e.countries is null then '{}'::jsonb else jsonb_build_object('countries', to_jsonb(e.countries)) end),
         '{}'::jsonb)
    from public.feature_registry_entries e
$function$
