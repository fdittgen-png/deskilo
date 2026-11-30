CREATE OR REPLACE FUNCTION public.members_return_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'exited' and new.status is distinct from 'exited'
     and coalesce(current_setting('deskilo.member_return', true), '') is distinct from old.id::text then
    raise exception 'a member who left comes back as a new member' using errcode = 'DKM01';
  end if;
  return new;
end;
$function$
