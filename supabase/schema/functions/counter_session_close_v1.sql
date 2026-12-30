-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_session_close_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_counted_minor bigint, p_denominations jsonb, p_difference_reason text, p_banked_minor bigint, p_closed_with_unsent boolean DEFAULT false, p_unsent_count integer DEFAULT NULL::integer, p_unsent_minor bigint DEFAULT NULL::bigint, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_session public.counter_till_sessions;
  v_cash jsonb;
  v_diff bigint;
  v_by_denomination boolean;
  v_anyway boolean := coalesce(p_closed_with_unsent, false);
  v_result jsonb;
  v_second jsonb;
begin
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if p_request_id is null or p_session_id is null or p_counted_minor is null or p_counted_minor < 0
     or coalesce(p_banked_minor, 0) < 0 or coalesce(p_banked_minor, 0) > p_counted_minor then
    perform public.refuse('DKL02', '{"reason": "close_shape"}'::jsonb, 'a session is closed with a request id, its counted amount and what is banked');
  end if;
  -- #4961: the unsent sales come with the exception only, as a count and its cash or as neither
  if (p_unsent_count is null) <> (p_unsent_minor is null)
     or (p_unsent_count is not null and (not v_anyway or p_unsent_count <= 0 or p_unsent_minor < 0)) then
    perform public.refuse('DKL02', '{"reason": "unsent_shape"}'::jsonb, 'a close anyway names the unsent sales by their number and cash, or neither');
  end if;
  v_by_denomination := coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false);
  if v_by_denomination and public.counter_denominations_total(p_denominations) is distinct from p_counted_minor then
    raise exception 'the drawer is counted by denomination and adds up' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'denominations')::text;
  end if;
  v_digest := md5(p_session_id::text || '|' || p_counted_minor::text || '|' || coalesce(p_denominations::text, '') || '|' || coalesce(p_difference_reason, '') || '|' || coalesce(p_banked_minor, 0)::text
    || case when v_anyway then '|anyway|' || coalesce(p_unsent_count::text, '') || '|' || coalesce(p_unsent_minor::text, '') else '' end);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_session_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- for update: a sale finalized in this session holds it for share, so it lands here only if it committed first
  select * into v_session from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for update;
  if v_session.id is null or v_session.state <> 'open' then
    raise exception 'this session is not open' using errcode = 'DKL12', detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
  end if;
  if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'a session is closed by whoever opened it, or by someone who may see the finances' using errcode = 'DKN01';
  end if;
  if v_anyway and not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'a session is closed while sales wait on a device only by someone who manages the sites' using errcode = 'DKN01';
  end if;
  v_cash := public.counter_session_cash(v_session.id);
  v_diff := p_counted_minor - (v_cash ->> 'expected_minor')::bigint;
  if v_diff <> 0 and btrim(coalesce(p_difference_reason, '')) = '' then
    -- the figure is the expected cash seen through the counted one: only the finances are given it before the close is committed
    raise exception 'a difference is closed with its reason' using errcode = 'DKL13',
      detail = (jsonb_build_object('reason', 'difference_reason')
                || case when public.has_permission(p_workspace_id, 'viewFinances') then jsonb_build_object('difference_minor', v_diff::text) else '{}'::jsonb end)::text;
  end if;
  -- a second person where the business asks for one: the refusal says so without the figure
  v_second := public.counter_second_person(p_workspace_id, v_me, 'cash_difference', v_session.id, p_request_id, p_counted_minor, v_diff, p_approval_id);
  update public.counter_till_sessions set state = 'closed', closed_by_member_id = v_me, closed_at = public.business_now(p_workspace_id), counted_minor = p_counted_minor,
         counted_denominations = case when v_by_denomination then p_denominations end, expected_minor = (v_cash ->> 'expected_minor')::bigint,
         difference_minor = v_diff, difference_reason = nullif(btrim(coalesce(p_difference_reason, '')), ''), banked_minor = coalesce(p_banked_minor, 0),
         unresolved_card_minor = (v_cash ->> 'unresolved_card_minor')::bigint,
         closed_with_unsent = v_anyway, unsent_count = p_unsent_count, unsent_minor = p_unsent_minor,
         difference_approved_by_member_id = (v_second ->> 'approved_by')::uuid, difference_decided_alone = v_second ? 'decided_alone'
   where id = v_session.id;
  v_result := jsonb_build_object('session_id', v_session.id, 'expected_minor', v_cash ->> 'expected_minor', 'counted_minor', p_counted_minor::text,
    'difference_minor', v_diff::text, 'banked_minor', coalesce(p_banked_minor, 0)::text, 'unresolved_card_minor', v_cash ->> 'unresolved_card_minor', 'replayed', false)
    || case when v_anyway then jsonb_build_object('closed_with_unsent', true, 'unsent_count', p_unsent_count::text, 'unsent_minor', p_unsent_minor::text) else '{}'::jsonb end
    || public.counter_second_person_told(v_second);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_session_close', v_digest, v_result);
end;
$function$
