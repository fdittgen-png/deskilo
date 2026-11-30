CREATE OR REPLACE FUNCTION public.my_account_conversation_with(p_recipient uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 perform public.mcp_require_native(); if auth.uid() is null then raise exception 'not authenticated'; end if;
 return (select id from public.account_conversations where user_a=least(auth.uid(),p_recipient) and user_b=greatest(auth.uid(),p_recipient));
end;
$function$
