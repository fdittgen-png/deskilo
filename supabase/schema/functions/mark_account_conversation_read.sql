-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_account_conversation_read(p_conversation uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not exists (select 1 from public.account_conversations c
                  where c.id = p_conversation and auth.uid() in (c.user_a, c.user_b)) then
    raise exception 'conversation unavailable';
  end if;
  update public.account_messages set read_at = now()
   where conversation_id = p_conversation and read_at is null
     and author_id is distinct from auth.uid();
end;
$function$
