-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two nullable columns on session_entitlement_uses; one more operation in the session request ledger; one command; no
--  row changes)
--
-- The studio's desk gives a session back. Until now a use came back only when its booking was cancelled
-- (session_entitlement_give_back, internal); the desk now gives one back of its own accord -- a class that went wrong, a
-- goodwill gesture -- with its own command.
--   * session_entitlement_give_back_v1(use, reason): whoever manages the services (the right that grants and freezes)
--     restores the session one use took: the use is given back with who did it and why, and what it took comes back to
--     the entitlement (its sessions, or the quota of its week or month). The right is read from the caller's role at the
--     moment of the call, so a right taken away between opening the task and confirming it refuses with nothing written.
--   * Only a use of an entitlement still held: a revoked entitlement is refused, and so is a use already given back. A
--     booking still to come is cancelled instead, which gives its use back by itself.
--   * No money moves here: what is restored is the entitlement, never a payment. Money goes back only by the invoice's
--     own credit note.
--   * Asked again with the same request id and the same use and reason, the same answer; the same id with another use or
--     another reason is refused (session_requests, as the booking commands).
-- Refusals: DKN01 the session passes are off, the call is an assistant's, or the right is missing; DKO04 the give-back
-- refused (reason: give_back_shape, reason_too_long, use_unknown, revoked, given_back, upcoming); DKO10 the request id
-- holds another request.

-- ── who gave a use back, and why ─────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (as readable as the use they belong to)
alter table public.session_entitlement_uses
  add column if not exists given_back_by_member_id uuid,
  add column if not exists given_back_reason text check (char_length(given_back_reason) <= 200);
alter table public.session_entitlement_uses
  add constraint session_entitlement_uses_given_back_by_fk foreign key (workspace_id, given_back_by_member_id)
    references public.members (workspace_id, id);

-- the request ledger of the session commands keeps the give-back's requests too
alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back'));

-- ── the desk's give-back ─────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_entitlement_give_back_v1(p_workspace_id uuid, p_request_id uuid, p_use_id uuid,
                                                                   p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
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
  select b.state not in ('cancelled', 'attended', 'no_show') and s.starts_at > now() into v_upcoming
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.workspace_id = p_workspace_id and b.id = v_use.booking_id;
  if v_upcoming then
    perform public.refuse('DKO04', '{"reason": "upcoming"}'::jsonb, 'a booking still to come is cancelled instead');
  end if;
  update public.session_entitlement_uses
     set state = 'given_back', given_back_at = now(),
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
$fn$;
revoke execute on function public.session_entitlement_give_back_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_entitlement_give_back_v1(uuid, uuid, uuid, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1251);
