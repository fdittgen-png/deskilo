-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_businesses_at_rest_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  return (select coalesce(jsonb_agg(jsonb_build_object('business_id', x.main, 'name', w.name, 'since', x.since, 'reason', x.reason, 'note', x.note,
                                                       'rights_used', x.used, 'right_last_at', x.last_at) order by x.since, w.name, x.main), '[]'::jsonb)
            from (select y.main, min(y.rested_at) as since, min(y.reason) as reason, min(y.note) as note,
                         sum(y.rights_used) as used, max(y.right_last_at) as last_at
                    from (select r.*, public.business_rest_main_room(public.business_rest_rooms(r.workspace_id)) as main
                            from public.businesses_at_rest r) y
                   group by y.main) x
            join public.workspaces w on w.id = x.main);
end
$function$
