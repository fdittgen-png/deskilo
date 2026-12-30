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
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60); -- real time: the calendar that reads it stands on the real day
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300); -- real time: the calendar that reads it stands on the real day
  v_page jsonb;
  v_next jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  -- 20 pages of 500: 10,000 dates in 360 days, 27 a day. The nearest dates come first, so what is beyond is the farthest away.
  for v_n in 1..20 loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, (v_next ->> 'at')::timestamptz, v_next ->> 'key', 500);
    v_out := v_out || coalesce((
      select jsonb_agg(case when v_row.detail = 'busy' then
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'title', v_row.busy_label)
        else
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'day', x.i -> 'day', 'all_day', x.i -> 'all_day',
            -- a date without a title goes under the name of its business, and one of no business under the person's own word
            'title', coalesce(nullif(x.i ->> 'title', ''), nullif(x.i ->> 'business', ''), v_row.busy_label),
            'kind', x.i -> 'kind', 'business', x.i -> 'business', 'number', x.i -> 'number', 'place', x.i -> 'place')
        end order by x.n)
        from (select e.i, e.n, encode(extensions.digest('deskilo-me|' || (e.i ->> 'key'), 'sha256'), 'hex') || '@deskilo.app' as uid
                from jsonb_array_elements(v_page -> 'items') with ordinality e(i, n)) x
       where coalesce(x.i ->> 'business_id', '') not in (select r.workspace_id::text from public.businesses_at_rest r where r.reason = 'moved_away')
         and case
         -- what somebody asked for or decided is no date another calendar has to keep free
         when x.i ->> 'kind' in ('request', 'decision') then false
         -- busy: only what takes the person's time, with no word of what or where; a day without an hour takes none
         when v_row.detail = 'busy' then x.i ->> 'until' is not null and public.me_takes_time(v_row.user_id, x.i)
         -- a date that is not sure stays out: an unanswered or called-off meeting, a place on a waiting list, an appointment that ran out
         when x.i ->> 'kind' in ('meeting', 'class', 'teaching') then public.me_takes_time(v_row.user_id, x.i)
         else true end), '[]'::jsonb);
    v_next := v_page -> 'next';
    exit when coalesce(jsonb_typeof(v_next), 'null') = 'null';
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$function$
