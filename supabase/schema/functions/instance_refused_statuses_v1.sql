-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_refused_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.installation_id, 'server', x.origin, 'since', x.since,
                                                       'count', x.count, 'again', x.again, 'messages', x.messages) order by x.since, x.origin collate "C")
    from (select e.installation_id, e.origin, min(coalesce(o.last_attempt_at, o.issued_at)) as since, count(*) as count,
                 bool_or(public.identity_status_in_time(o.valid_until)) as again, jsonb_agg(o.event_id order by o.revision) as messages
            from public.identity_status_refused_now() o
            join public.enrolled_installations e on e.installation_id = o.target_installation_id
           group by e.installation_id, e.origin) x), '[]'::jsonb);
end;
$function$
