-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_instance_notice_read(p_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count integer;
begin
  perform public.mcp_require_native();
  update public.instance_notices set read_at = now()
   where user_id = auth.uid() and read_at is null and (p_id is null or id = p_id);
  get diagnostics v_count = row_count;
  delete from public.instance_notices
   where user_id = auth.uid() and read_at is not null and read_at < now()
          - make_interval(days => (public.setting_value(null, 'mcp.notice_read_retention_days') #>> '{}')::int);
  return jsonb_build_object('status', case when v_count > 0 then 'read' else 'unchanged' end,
                            'count', v_count);
end;
$function$
