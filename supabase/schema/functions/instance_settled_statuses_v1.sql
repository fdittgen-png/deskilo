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
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.origin, 'count', x.count, 'note', x.handled_note, 'at', x.handled_at,
      'who', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)))
      order by x.handled_at desc, x.origin collate "C")
    from (select e.origin, o.handled_note, o.handled_at, o.handled_by, count(*) as count
            from public.identity_status_outbox o
            join public.enrolled_installations e on e.installation_id = o.target_installation_id
           where o.handled_at is not null
           group by e.origin, o.handled_note, o.handled_at, o.handled_by
           order by o.handled_at desc, e.origin collate "C"
           limit 20) x
    left join auth.users u on u.id = x.handled_by
    left join public.profiles p on p.id = x.handled_by), '[]'::jsonb);
end;
$function$
