CREATE OR REPLACE FUNCTION public.inquiry_messages_refs_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.body is not null
     and cardinality(public.message_body_workspaces(new.body)) > 0 then
    raise exception 'references are not shared in an inquiry';
  end if;
  return new;
end;
$function$
