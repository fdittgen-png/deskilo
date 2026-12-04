-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_rule_version(p_workspace_id uuid, p_service_id uuid)
 RETURNS session_rule_versions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb := public.session_booking_rules(p_workspace_id, p_service_id);
  v_last public.session_rule_versions;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_rules:' || p_service_id::text, 0));
  select * into v_last from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = p_service_id order by r.version desc limit 1;
  if v_last.id is not null and v_last.rules = v_rules then
    return v_last;
  end if;
  insert into public.session_rule_versions (workspace_id, service_id, version, rules)
  values (p_workspace_id, p_service_id, coalesce(v_last.version, 0) + 1, v_rules)
  returning * into v_last;
  return v_last;
end;
$function$
