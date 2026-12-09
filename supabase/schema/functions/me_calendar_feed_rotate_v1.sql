-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_calendar_feed_rotate_v1(p_detail text DEFAULT NULL::text, p_busy_label text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_calendar_feed_caller();
  v_token text := encode(extensions.gen_random_bytes(32), 'hex');
  v_row public.me_calendar_feeds;
begin
  if p_detail is not null and p_detail not in ('busy', 'full') then
    raise exception 'a calendar address shows the busy times or the full dates' using errcode = 'DKN02',
      detail = 'feed_detail';
  end if;
  if p_busy_label is not null and char_length(btrim(p_busy_label)) not between 1 and 40 then
    raise exception 'the word for a busy time has 1 to 40 characters' using errcode = 'DKN02', detail = 'feed_label';
  end if;
  insert into public.me_calendar_feeds as f (user_id, token_hash, detail, busy_label, made_at)
  values (v_me, encode(extensions.digest(v_token, 'sha256'), 'hex'), coalesce(p_detail, 'busy'),
          coalesce(btrim(p_busy_label), 'Busy'), now())
  on conflict (user_id) do update
    set token_hash = excluded.token_hash,
        detail = coalesce(p_detail, f.detail),
        busy_label = coalesce(btrim(p_busy_label), f.busy_label),
        made_at = now()
  returning * into v_row;
  return jsonb_build_object('active', true, 'token', v_token, 'detail', v_row.detail, 'busy_label', v_row.busy_label,
                            'made_at', v_row.made_at);
end;
$function$
