-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_settled_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.origin, 'kind', x.kind, 'count', x.count, 'note', x.handled_note, 'at', x.handled_at,
      'who', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)))
      order by x.handled_at desc, x.origin collate "C", x.kind collate "C")
    from (select y.origin, y.kind, y.handled_note, y.handled_at, y.handled_by, count(*) as count
            from (select e.origin, 'status' as kind, o.handled_note, o.handled_at, o.handled_by
                    from public.identity_status_outbox o
                    join public.enrolled_installations e on e.installation_id = o.target_installation_id
                   where o.handled_at is not null
                  union all
                  select h.home_origin, case when s.status = 'tombstone' then 'endedMembership' else 'membership' end, s.handled_note, s.handled_at, s.handled_by
                    from public.membership_fact_state s
                    join public.membership_fact_home() h on h.home_installation_id = s.refused_by_installation_id
                   where s.handled_at is not null) y
           group by y.origin, y.kind, y.handled_note, y.handled_at, y.handled_by
           order by y.handled_at desc, y.origin collate "C", y.kind collate "C"
           limit 20) x
    left join auth.users u on u.id = x.handled_by
    left join public.profiles p on p.id = x.handled_by), '[]'::jsonb);
end;
$function$
