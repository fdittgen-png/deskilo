-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_feed_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_calendar_feed_caller();
  v_row public.me_calendar_feeds;
begin
  select * into v_row from public.me_calendar_feeds f where f.user_id = v_me;
  if not found then
    return jsonb_build_object('active', false);
  end if;
  return jsonb_build_object('active', true, 'detail', v_row.detail, 'busy_label', v_row.busy_label,
                            'made_at', v_row.made_at);
end;
$function$
