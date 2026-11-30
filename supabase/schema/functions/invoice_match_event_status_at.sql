-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_event_status_at(p_event_id uuid, p_cutoff timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_event_id is null then null else coalesce(
    (select h.image ->> 'status' from public.invoice_match_history h
      where h.subject = 'event' and h.subject_id = p_event_id and h.at < p_cutoff
      order by h.at desc, h.seq desc limit 1),
    'pending') end;
$function$
