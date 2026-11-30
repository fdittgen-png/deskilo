CREATE OR REPLACE FUNCTION public.confirmed_account_email()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select lower(u.email)
    from auth.users u
   where u.id = auth.uid()
     and u.email_confirmed_at is not null
     and coalesce(u.email, '') <> '';
$function$
