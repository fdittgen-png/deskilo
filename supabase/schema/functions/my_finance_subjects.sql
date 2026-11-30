CREATE OR REPLACE FUNCTION public.my_finance_subjects()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id from public.members m where auth.uid() is not null and m.user_id = auth.uid()
  union
  select g.financial_subject_id from public.billing_access_grants g
   where auth.uid() is not null and g.principal_user_id = auth.uid() and g.revoked_at is null;
$function$
