-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (purchase_request_begin and request_begin restated; no table, column or grant changes)
--
-- #4456 -- a request id answers only the person who sent it. Every command that keeps its answer in the request store
-- (purchase_requests, through purchase_request_begin or request_begin) gives that answer again to a repeat of the
-- same request, so a retry after a lost answer acts once. Now:
--   * the repeat must come from the person who sent the request first: the store's row keeps who that was
--     (created_by_user, stamped from the caller's sign-in when the answer was kept). The same id sent by another
--     person is refused (DKG31, reason `request_owner`) and gets no answer. A call with no person signed in (the
--     service role or a database job) is the server's own and is answered as before. A till board's command is
--     the cashier's own call (the board's adapter sends the cashier's sign-in), so a cashier's next lease repeats
--     their own request.
--   * the same id with another operation or other values is refused with a code (DKG30, reason `request_changed`,
--     the code of a request id that holds another request) instead of a bare error; request_begin keeps DKG07, the
--     code its stock commands' words read.
-- Who may: unchanged (both helpers are internal, called only by the commands).
-- Refusals: DKG31 `request_owner`; DKG30 `request_changed` (purchase_request_begin); DKG07 (request_begin, unchanged).

-- restates 0461
create or replace function public.purchase_request_begin(
  p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.purchase_requests;
begin
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v.id is null then return null; end if;
  -- the sender first: another person learns nothing of the request, not even whether it differs
  if auth.uid() is not null and v.created_by_user is distinct from auth.uid() then
    perform public.refuse('DKG31', '{"reason": "request_owner"}'::jsonb, 'this request id was sent by someone else');
  end if;
  if v.operation <> p_operation or v.digest <> p_digest then
    perform public.refuse('DKG30', '{"reason": "request_changed"}'::jsonb, 'this request id was already used for a different request');
  end if;
  return v.result;
end;
$fn$;
revoke execute on function public.purchase_request_begin(uuid, uuid, text, text) from public, anon, authenticated;

-- restates 0948
create or replace function public.request_begin(
  p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done public.purchase_requests;
begin
  if p_workspace_id is null or p_request_id is null or coalesce(p_operation, '') = '' or coalesce(p_digest, '') = '' then
    raise exception 'a command names its business, its request id, its operation and its digest' using errcode = 'DKG07';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is null then
    return null;
  end if;
  -- the sender first: another person learns nothing of the request, not even whether it differs
  if auth.uid() is not null and v_done.created_by_user is distinct from auth.uid() then
    perform public.refuse('DKG31', '{"reason": "request_owner"}'::jsonb, 'this request id was sent by someone else');
  end if;
  if v_done.operation <> p_operation or v_done.digest <> p_digest then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
  end if;
  return v_done.result;
end;
$fn$;
revoke execute on function public.request_begin(uuid, uuid, text, text) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1194);
