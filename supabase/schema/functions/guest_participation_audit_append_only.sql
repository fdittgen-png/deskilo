CREATE OR REPLACE FUNCTION public.guest_participation_audit_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  raise exception 'the guest participation audit is append-only';
end;
$function$
