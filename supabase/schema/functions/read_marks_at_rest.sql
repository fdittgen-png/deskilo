-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.read_marks_at_rest(p_table text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_table
    when 'setup_step_timings' then '{*}'
    when 'space_inquiry_messages' then '{read_by_requester_at,read_by_hosts_at}'
    when 'member_notes' then '{read_at}'
    when 'conversation_participants' then '{last_read_at}'
    when 'remote_orders' then '{seen_at,seen_by}'
    when 'kiosk_devices' then '{last_used_at}'
    when 'till_terminals' then '{last_seen_at}'
    when 'till_terminal_leases' then '{last_used_at}'
    else '{}' end::text[]
$function$
