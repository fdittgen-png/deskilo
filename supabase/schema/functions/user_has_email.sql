CREATE OR REPLACE FUNCTION public.user_has_email(p_user_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from auth.users u
     where u.id = p_user_id
       and coalesce(u.email, '') <> ''
       and u.email_confirmed_at is not null
  );
$function$
