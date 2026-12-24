-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_feed_read_v1(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.me_calendar_feeds;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60);
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300);
  v_page jsonb;
  v_after_at timestamptz;
  v_after_key text;
  v_items jsonb := '[]'::jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item jsonb;
  v_n integer := 0;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, v_after_at, v_after_key, 500);
    v_items := v_items || coalesce(v_page -> 'items', '[]'::jsonb);
    v_n := v_n + 1;
    exit when v_page -> 'next' is null or jsonb_typeof(v_page -> 'next') = 'null' or v_n >= 4;
    v_after_at := (v_page -> 'next' ->> 'at')::timestamptz;
    v_after_key := v_page -> 'next' ->> 'key';
  end loop;
  for v_item in select value from jsonb_array_elements(v_items) loop
    -- a meeting called off leaves the other calendar
    -- and one the person has not accepted stays out of it: only what they arranged or said yes to
    continue when v_item ->> 'kind' = 'meeting' and v_item ->> 'state' not in ('organiser', 'accepted');
    if v_row.detail = 'busy' then
      -- busy: only what takes the person's time, with no word of what or where; a day without an hour takes none
      continue when v_item ->> 'until' is null;
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'title', v_row.busy_label);
    else
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'day', v_item -> 'day', 'all_day', v_item -> 'all_day',
        'title', case when coalesce(v_item ->> 'title', '') = '' then v_item ->> 'kind' else v_item ->> 'title' end,
        'kind', v_item -> 'kind', 'business', v_item -> 'business', 'number', v_item -> 'number');
    end if;
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$function$
