-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stuck_decisions_json(p_workspace_id uuid, p_me uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(to_jsonb(p) order by p.member_id), '[]'::jsonb)
    from (select s.subject_member_id as member_id,
                 count(*) filter (where s.kind = 'service_charge') as charges,
                 coalesce(sum(s.amount_minor) filter (where s.kind = 'service_charge'), 0) as charges_minor,
                 count(*) filter (where s.kind = 'payment') as payments,
                 coalesce(sum(s.amount_minor) filter (where s.kind = 'payment'), 0) as payments_minor,
                 md5(string_agg(s.event_id || ':' || s.amount_minor, ',' order by s.event_id)) as revision
            from public.stuck_decision_events(p_workspace_id, p_me) s
           where s.mine
           group by s.subject_member_id) p;
$function$
