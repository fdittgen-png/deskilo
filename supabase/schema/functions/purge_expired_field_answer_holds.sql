CREATE OR REPLACE FUNCTION public.purge_expired_field_answer_holds()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
begin
  delete from public.workspace_field_values
   where held_until is not null and held_until <= now();
  get diagnostics v_count = row_count;
  return v_count;
end $function$
