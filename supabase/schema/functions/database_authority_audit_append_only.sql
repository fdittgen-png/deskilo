CREATE OR REPLACE FUNCTION public.database_authority_audit_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'the database authority audit is append-only';
end;
$function$
