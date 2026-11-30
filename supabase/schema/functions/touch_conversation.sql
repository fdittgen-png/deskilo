CREATE OR REPLACE FUNCTION public.touch_conversation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.conversation_id is not null then
    update public.conversations
       set last_message_at = new.created_at
     where id = new.conversation_id;
  end if;
  return new;
end;
$function$
