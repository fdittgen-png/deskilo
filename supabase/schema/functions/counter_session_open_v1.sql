-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_session_open_v1(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_float_minor bigint, p_denominations jsonb, p_release text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_till public.counter_tills;
  v_by_denomination boolean;
  v_session public.counter_till_sessions;
  v_result jsonb;
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_uncommissioned boolean;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if p_request_id is null or p_till_id is null or p_float_minor is null or p_float_minor < 0 then
    perform public.refuse('DKL02', '{"reason": "session_open_shape"}'::jsonb, 'a session is opened with a request id, a till and its float');
  end if;
  if char_length(v_release) > 100 then
    perform public.refuse('DKL02', '{"reason": "release"}'::jsonb, 'an app release is named in at most 100 characters');
  end if;
  v_by_denomination := coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false);
  if v_by_denomination and public.counter_denominations_total(p_denominations) is distinct from p_float_minor then
    raise exception 'the float is counted by denomination and adds up' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'denominations')::text;
  end if;
  v_digest := md5(p_till_id::text || '|' || p_float_minor::text || '|' || coalesce(p_denominations::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_session_open', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id for update;
  if v_till.id is null or not v_till.active then
    raise exception 'not an active till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  -- the day close holds this key exclusively while it builds its report: an open waits for it, then sees the day closed; a close
  -- waits for an open that took the key first, then sees the till open
  perform pg_advisory_xact_lock_shared(hashtextextended('counter_day_close:' || p_workspace_id::text, 0));
  -- a day closed for the site (or for the business as a whole) takes no session: it could never be part of that close
  if exists (select 1 from public.counter_day_closes c where c.workspace_id = p_workspace_id and c.business_date = public.workspace_today(p_workspace_id)
                and c.site_key in ('', coalesce(v_till.site_id::text, ''))) then
    raise exception 'the day of this till is already closed' using errcode = 'DKL15', detail = jsonb_build_object('reason', 'day_closed', 'till_id', v_till.id)::text;
  end if;
  v_uncommissioned := (public.counter_commissioning_state(p_workspace_id, v_till.id, v_release) ->> 'state') = 'not_commissioned';
  begin
    insert into public.counter_till_sessions (workspace_id, till_id, opened_by_member_id, float_minor, float_denominations, app_release,
                                              uncommissioned)
    values (p_workspace_id, v_till.id, v_me, p_float_minor, case when v_by_denomination then p_denominations end, v_release,
            v_uncommissioned)
    returning * into v_session;
  exception when unique_violation then
    raise exception 'this till is already open' using errcode = 'DKL12',
      detail = jsonb_build_object('reason', 'already_open', 'till_id', v_till.id,
                                  'session_id', (select s.id from public.counter_till_sessions s where s.till_id = v_till.id and s.state = 'open'))::text;
  end;
  -- checked again at each open, after what the till's own rules refuse: the declaration, the country, the TSE, the till's
  -- site or the release may have moved; a refusal takes the session back with it
  perform public.counter_commissioning_require(p_workspace_id, v_till.id, v_release, 'open_session');
  v_result := jsonb_build_object('session_id', v_session.id, 'till_id', v_till.id, 'float_minor', p_float_minor::text, 'replayed', false,
                                 'uncommissioned', v_uncommissioned);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_session_open', v_digest, v_result);
end;
$function$
