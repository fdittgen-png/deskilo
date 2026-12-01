-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_instance_notices()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'unread', (select count(*) from public.instance_notices
                where user_id = auth.uid() and read_at is null),
    'notices', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', n.id, 'kind', n.kind, 'subject', n.subject, 'payload', n.payload,
               'created_at', n.created_at, 'read_at', n.read_at)
             order by n.created_at desc, n.id)
        from (select * from public.instance_notices
               where user_id = auth.uid()
               order by created_at desc, id limit 50) n), '[]'::jsonb));
end;
$function$
