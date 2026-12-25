-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_account_message(p_recipient uuid, p_body text, p_expected_account uuid)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (public.send_account_message_v2(p_recipient, p_body, p_expected_account, gen_random_uuid()) ->> 'conversation_id')::uuid
$function$
