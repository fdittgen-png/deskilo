-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
