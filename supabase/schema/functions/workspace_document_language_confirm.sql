CREATE OR REPLACE FUNCTION public.workspace_document_language_confirm()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.document_language_confirmed := true;
  return new;
end;
$function$
