CREATE OR REPLACE FUNCTION public.setup_step_holds_secret(p_step text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select (s->>'secret')::boolean from jsonb_array_elements(public.setup_step_catalogue()) s
                    where s->>'id' = p_step), false);
$function$
