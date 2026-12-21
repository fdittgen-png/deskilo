-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_choices_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
  v_teaches boolean := exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.member_id = v_member and p.retired_at is null);
  v_passes boolean := public.feature_effective(p_workspace_id, 'sessionPasses');
begin
  return (select jsonb_agg(jsonb_build_object('kind', k.kind, 'enabled', coalesce(c.enabled, true)) order by k.ord)
            from (values ('session_booked', 1, false, false), ('session_reminder', 2, false, false),
                         ('session_booked_late', 3, true, false), ('session_cancelled_late', 4, true, false),
                         ('session_below_minimum', 5, true, false), ('session_pass_ending', 6, false, true))
                 k(kind, ord, teaching, passes)
            left join public.session_notice_choices c
              on c.workspace_id = p_workspace_id and c.member_id = v_member and c.kind = k.kind
           where (not k.teaching or v_teaches) and (not k.passes or v_passes));
end;
$function$
