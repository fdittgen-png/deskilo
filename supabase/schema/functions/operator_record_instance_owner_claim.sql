CREATE OR REPLACE FUNCTION public.operator_record_instance_owner_claim(p_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.instance_owner_claims (email) values (lower(btrim(p_email)))
  on conflict (email) do nothing;
end;
$function$
