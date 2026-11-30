CREATE OR REPLACE FUNCTION public.setup_level_rank(p_process text, p_level text)
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select (o - 1)::int
      from jsonb_array_elements(public.setup_level_catalogue()->'processes') p,
           jsonb_array_elements(p->'levels') with ordinality y(l, o)
     where p->>'process' = p_process and l->>'level' = p_level), -1);
$function$
