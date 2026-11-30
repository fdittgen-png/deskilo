CREATE OR REPLACE FUNCTION public.document_line_units(p_lines jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct c), '{}'::text[]) from (
    select jsonb_path_query(coalesce(p_lines, '[]'::jsonb), '$[*].unit.code') #>> '{}' as c
    union
    select jsonb_path_query(coalesce(p_lines, '[]'::jsonb), '$[*].commercial.unit.code') #>> '{}'
  ) x where c is not null;
$function$
