CREATE OR REPLACE FUNCTION public.account_blocked_between(p_a uuid, p_b uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.account_blocks
     where (blocker = p_a and blocked = p_b) or (blocker = p_b and blocked = p_a));
$function$
