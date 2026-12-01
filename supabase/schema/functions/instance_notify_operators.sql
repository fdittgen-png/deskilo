-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_notify_operators(p_kind text, p_subject text, p_payload jsonb, p_except uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count integer;
begin
  delete from public.instance_notices
   where read_at is not null and read_at < now()
          - make_interval(days => (public.setting_value(null, 'mcp.notice_read_retention_days') #>> '{}')::int);
  insert into public.instance_notices (user_id, kind, subject, payload)
  select r.user_id, p_kind, p_subject, coalesce(p_payload, '{}'::jsonb)
    from (select user_id from public.platform_admins
          union
          select user_id from public.instance_delegates where status = 'active') r
   where p_except is null or r.user_id <> p_except
  on conflict (user_id, kind, subject) do nothing;
  get diagnostics v_count = row_count;
  return v_count;
end;
$function$
