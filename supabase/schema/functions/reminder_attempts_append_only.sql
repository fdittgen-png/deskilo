CREATE OR REPLACE FUNCTION public.reminder_attempts_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'reminder evidence is appended, never rewritten';
end $function$
