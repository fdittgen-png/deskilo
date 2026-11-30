CREATE OR REPLACE FUNCTION public.account_visibility_lock(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform pg_advisory_xact_lock(hashtextextended('account-visibility:' || p_user::text, 0));
end;
$function$
