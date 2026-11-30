CREATE OR REPLACE FUNCTION public.expense_schedules_title_facts()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.title is distinct from old.title
     and new.text_facts is not distinct from old.text_facts then
    new.text_facts := null;
  end if;
  return new;
end;
$function$
