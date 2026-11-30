CREATE OR REPLACE FUNCTION public.message_mention_ids(p_body text)
 RETURNS uuid[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct (m[1])::uuid), '{}'::uuid[])
    from regexp_matches(coalesce(p_body, ''), '\[at:([0-9a-fA-F-]{36})\|', 'g') as m
$function$
