CREATE OR REPLACE FUNCTION public.respond_to_message_request(p_conversation uuid, p_accept boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  update public.account_conversations
     set request_state = case when p_accept then 'accepted' else 'ignored' end
   where id = p_conversation and auth.uid() in (user_a, user_b)
     and requested_by <> auth.uid() and request_state = 'pending';
  if not found then raise exception 'request unavailable'; end if;
end;
$function$
