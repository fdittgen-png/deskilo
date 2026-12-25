-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_line_json(l session_fee_lines)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', l.id, 'kind', l.kind, 'session_id', l.session_id, 'practitioner_id', l.practitioner_id,
           'practitioner_name', (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id),
           'service_id', l.service_id, 'service_name', (select s.name from public.services s where s.id = l.service_id),
           'day', l.day, 'starts_at', l.starts_at, 'minutes', l.minutes, 'outcome', l.outcome, 'booked', l.booked,
           'attended', l.attended, 'no_shows', l.no_shows, 'late_cancelled', l.late_cancelled, 'basis', l.basis,
           'rate_minor', l.rate_minor, 'fee_minor', l.fee_minor, 'label', l.label, 'corrects_line_id', l.corrects_line_id,
           'share_points', l.share_points, 'worth_minor', l.worth_minor, 'worth_missing', l.worth_missing);
$function$
