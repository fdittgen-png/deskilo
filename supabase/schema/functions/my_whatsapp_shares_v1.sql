-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_whatsapp_shares_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', s.shared_with,
                                                       'name', public.account_display_name(s.shared_with),
                                                       'since', s.since) order by s.since desc, s.shared_with)
                     from public.account_whatsapp_shares s where s.owner_id = auth.uid()), '[]'::jsonb);
end;
$function$
