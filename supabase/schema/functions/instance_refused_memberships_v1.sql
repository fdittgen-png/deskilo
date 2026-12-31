-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_refused_memberships_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.home_origin, 'ended', x.ended, 'since', x.since,
                                                       'count', x.count, 'messages', x.refusals) order by x.ended)
    from (select h.home_origin, s.status = 'tombstone' as ended, min(s.refused_at) as since, count(*) as count,
                 jsonb_agg(s.refusal_id order by s.refused_at, s.refusal_id) as refusals
            from public.membership_fact_state s
            join public.membership_fact_home() h on h.home_installation_id = s.refused_by_installation_id
           where s.refused_at is not null and s.handled_at is null
           group by h.home_origin, s.status = 'tombstone') x), '[]'::jsonb);
end;
$function$
