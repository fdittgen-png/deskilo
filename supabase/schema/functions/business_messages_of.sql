-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_messages_of(p_rooms uuid[])
 RETURNS TABLE(message_kind text, message_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select 'member_note', n.id from public.member_notes n where n.workspace_id = any (p_rooms)
  union all
  select 'inquiry_message', m.id from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id where i.workspace_id = any (p_rooms)
$function$
