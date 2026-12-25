-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_account_group_message_v2(p_group uuid, p_body text, p_expected_account uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if p_expected_account is distinct from auth.uid() then
    raise exception 'account changed' using errcode = 'DKN01', detail = 'account_changed';
  end if;
  return public.account_group_message_send_core(auth.uid(), p_group, p_body, p_request_id);
end;
$function$
