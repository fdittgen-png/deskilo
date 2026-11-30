CREATE OR REPLACE FUNCTION public.business_kinds_profile_version()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.profile_digest := encode(sha256(convert_to(new.feature_profile::text, 'UTF8')), 'hex');
  if tg_op = 'UPDATE' and new.feature_profile is distinct from old.feature_profile then
    new.profile_version := old.profile_version + 1;
  end if;
  return new;
end;
$function$
