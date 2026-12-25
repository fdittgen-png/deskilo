-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_account_group_message(p_group uuid, p_body text, p_expected_account uuid)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (public.send_account_group_message_v2(p_group, p_body, p_expected_account, gen_random_uuid()) ->> 'message_id')::uuid
$function$
