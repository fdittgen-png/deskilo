-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_give_back_v1(p_workspace_id uuid, p_request_id uuid, p_use_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reason text := btrim(coalesce(p_reason, ''));
  v_done jsonb;
  v_use public.session_entitlement_uses;
  v_e public.session_entitlements;
  v_upcoming boolean;
begin
  -- the right first, before any replay: a person who lost it learns nothing from a request they sent before
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'only whoever manages the services gives a session back');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  if char_length(v_reason) > 200 then
    perform public.refuse('DKO04', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or p_use_id is null or v_reason = '' then
    perform public.refuse('DKO04', '{"reason": "give_back_shape"}'::jsonb, 'a give-back names its request, its use and why');
  end if;
  -- the digest holds the use and the reason: the same id sent for another use, or with another reason, is another request
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'give_back',
                                         md5(concat_ws('|', auth.uid(), p_use_id, v_reason)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.id = p_use_id for update;
  if v_use.id is null then
    perform public.refuse('DKO04', '{"reason": "use_unknown"}'::jsonb, 'no such use in this business');
  end if;
  select * into v_e from public.session_entitlements e where e.id = v_use.entitlement_id for update;
  if v_e.state = 'revoked' then
    perform public.refuse('DKO04', '{"reason": "revoked"}'::jsonb, 'a revoked entitlement gets nothing back');
  end if;
  if v_use.state <> 'used' then
    perform public.refuse('DKO04', '{"reason": "given_back"}'::jsonb, 'this session was already given back');
  end if;
  -- a booking still to come is cancelled instead: its cancellation gives the use back and frees the place
  select b.state not in ('cancelled', 'attended', 'no_show') and s.starts_at > public.business_now(p_workspace_id) into v_upcoming
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.workspace_id = p_workspace_id and b.id = v_use.booking_id;
  if v_upcoming then
    perform public.refuse('DKO04', '{"reason": "upcoming"}'::jsonb, 'a booking still to come is cancelled instead');
  end if;
  update public.session_entitlement_uses
     set state = 'given_back', given_back_at = public.business_now(p_workspace_id),
         given_back_by_member_id = public.session_caller_member(p_workspace_id), given_back_reason = v_reason
   where id = v_use.id;
  -- the booking keeps its record of what paid for it: the session was given, only the entitlement is restored
  update public.session_entitlements set sessions_left = sessions_left + v_use.units, revision = revision + 1
   where id = v_e.id and sessions_left is not null;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object(
    'use_id', v_use.id, 'entitlement_id', v_use.entitlement_id,
    'sessions_left', (select e.sessions_left from public.session_entitlements e where e.id = v_use.entitlement_id),
    'restored', true, 'replayed', false));
end;
$function$
