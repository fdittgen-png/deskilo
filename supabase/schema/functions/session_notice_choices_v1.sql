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
begin
  return (select jsonb_agg(jsonb_build_object('kind', k.kind, 'enabled', coalesce(c.enabled, true)) order by k.ord)
            from (values ('session_booked', 1), ('session_reminder', 2)) k(kind, ord)
            left join public.session_notice_choices c
              on c.workspace_id = p_workspace_id and c.member_id = v_member and c.kind = k.kind);
end;
$function$
