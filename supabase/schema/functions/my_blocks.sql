-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_blocks()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(jsonb_build_object(
            'user_id', b.blocked,
            'name', public.account_display_name(b.blocked),
            'blocked_at', b.created_datetime) order by b.created_datetime desc)
          from public.account_blocks b where b.blocker = auth.uid()), '[]'::jsonb);
end;
$function$
