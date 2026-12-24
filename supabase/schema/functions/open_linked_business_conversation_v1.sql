-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_linked_business_conversation_v1(p_link_id uuid, p_body text, p_expected_account uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_to uuid;
begin
  perform public.mcp_require_native();
  select m.user_id into v_to from public.business_link_in_use(p_link_id) u
    left join public.members m on m.id = u.decided_by and m.workspace_id = u.target_workspace_id and m.status = 'active';
  if v_to is null then
    raise exception 'recipient unavailable';
  end if;
  return public.account_message_put(v_to, p_body, p_expected_account, true);
end;
$function$
