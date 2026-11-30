CREATE OR REPLACE FUNCTION public.service_categories_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.label is distinct from old.label then
    update public.services set category = new.label where category_id = new.id;
  end if;
  return new;
end;
$function$
