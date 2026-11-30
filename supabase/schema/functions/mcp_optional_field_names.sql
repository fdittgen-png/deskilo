CREATE OR REPLACE FUNCTION public.mcp_optional_field_names()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct f order by f), '{}')
    from jsonb_each(public.mcp_operation_catalogue()->'operations') e(k, v),
         jsonb_array_elements_text(coalesce(v->'optional', '[]'::jsonb)) f;
$function$
