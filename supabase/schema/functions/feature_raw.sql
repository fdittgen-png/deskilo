CREATE OR REPLACE FUNCTION public.feature_raw(p_flags jsonb, p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when jsonb_typeof(coalesce(p_flags, '{}'::jsonb) -> p_key) = 'boolean'
      then (p_flags -> p_key)::boolean
    else coalesce((public.feature_registry() -> p_key ->> 'default')::boolean
                  and (public.feature_registry() -> p_key ->> 'core')::boolean, false)
  end;
$function$
