-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release hides these pages while the function is off, so it does not call them)
--
-- A function that is switched off is refused by the server, not only hidden by the app: people and devices. A second
-- device or an assistant can no longer go on with what the owner switched off. Each function below asks after the right,
-- so somebody without the right hears that first. Refused is what is new; reading, correcting, taking away and ending
-- what is there goes on. supabase/tests/database/1400_features_refuse_when_off.sql names every function and its reason.

-- The one place that refuses for a switched-off function. A key the registry does not know is a mistake of the caller.
create function public.require_feature(p_workspace_id uuid, p_feature text)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if not exists (select 1 from public.feature_registry_entries e where e.feature_key = p_feature) then
    raise exception 'require_feature: % is not a function of the app', p_feature using errcode = 'XX000';
  end if;
  if public.feature_effective(p_workspace_id, p_feature) then return; end if;
  perform public.refuse('DKG01', jsonb_build_object('feature', p_feature), 'this function is off in this business');
end
$fn$;
revoke execute on function public.require_feature(uuid, text) from public, anon, authenticated;

-- Whether [p_access] says who looks after a managed profile, by role or by name. Without either the administrators do,
-- as for a profile nobody was named for.
create function public.managed_access_names_somebody(p_access jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(p_access->'roles', 'null'::jsonb) <> 'null'::jsonb
      or coalesce(p_access->'members', 'null'::jsonb) not in ('null'::jsonb, '[]'::jsonb);
$fn$;
revoke execute on function public.managed_access_names_somebody(jsonb) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- create_managed_member: a new managed profile, and whom it names to look after it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_managed_member(uuid, jsonb, jsonb, integer)'::regprocedure),
    $o$  if v_share < 0 or v_share > 100 then$o$,
    $n$  perform public.require_feature(p_workspace_id, 'managedProfiles');
  if public.managed_access_names_somebody(p_access) then
    perform public.require_feature(p_workspace_id, 'managedProfileAccess');
  end if;
  if v_share < 0 or v_share > 100 then$n$);
  if v_def is null then
    raise exception '1400: the create_managed_member anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_managed_access: naming somebody; taking every name away goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_managed_access(uuid, jsonb)'::regprocedure),
    $o$  update public.members set managed_access = coalesce(p_access, '{}'::jsonb)$o$,
    $n$  if public.managed_access_names_somebody(p_access) then
    perform public.require_feature(v_member.workspace_id, 'managedProfileAccess');
  end if;
  update public.members set managed_access = coalesce(p_access, '{}'::jsonb)$n$);
  if v_def is null then
    raise exception '1400: the set_managed_access anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_co_owner: appointing; ending an appointment goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_co_owner(uuid, text)'::regprocedure),
    $o$  if v_subject.is_owner then$o$,
    $n$  if p_status <> 'none' then
    perform public.require_feature(v_subject.workspace_id, 'coOwner');
  end if;
  if v_subject.is_owner then$n$);
  if v_def is null then
    raise exception '1400: the set_co_owner anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- register_nfc_badge: a new card
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.register_nfc_badge(uuid, uuid, text, text)'::regprocedure),
    $o$  if not exists (select 1 from public.members$o$,
    $n$  perform public.require_feature(p_workspace_id, 'nfcBadges');
  if not exists (select 1 from public.members$n$);
  if v_def is null then
    raise exception '1400: the register_nfc_badge anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- register_my_nfc_badge: a new card of my own
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.register_my_nfc_badge(uuid, text, text)'::regprocedure),
    $o$  -- Normalization contract (0046): lowercase hex, no separators.$o$,
    $n$  perform public.require_feature(p_workspace_id, 'nfcBadges');
  -- Normalization contract (0046): lowercase hex, no separators.$n$);
  if v_def is null then
    raise exception '1400: the register_my_nfc_badge anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- issue_member_badge: a new badge with a code
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.issue_member_badge(uuid, uuid, text)'::regprocedure),
    $o$  if not exists (select 1 from public.members$o$,
    $n$  perform public.require_feature(p_workspace_id, 'qrBadges');
  if not exists (select 1 from public.members$n$);
  if v_def is null then
    raise exception '1400: the issue_member_badge anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- issue_my_badge: a new badge of my own
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.issue_my_badge(uuid, text)'::regprocedure),
    $o$  v_token := encode(extensions.gen_random_bytes(32), 'hex');$o$,
    $n$  perform public.require_feature(p_workspace_id, 'qrBadges');
  v_token := encode(extensions.gen_random_bytes(32), 'hex');$n$);
  if v_def is null then
    raise exception '1400: the issue_my_badge anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_badge_auth_enabled: letting a badge sign in; taking it away goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_badge_auth_enabled(uuid, boolean)'::regprocedure),
    $o$  -- Arming a badge without a PIN would be exactly the "UID is the$o$,
    $n$  if p_enabled then
    perform public.require_feature((select b.workspace_id from public.member_badges b where b.id = p_badge_id), 'badgeSignIn');
  end if;
  -- Arming a badge without a PIN would be exactly the "UID is the$n$);
  if v_def is null then
    raise exception '1400: the set_badge_auth_enabled anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_member_kiosk: making an account a kiosk; ending it goes on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_member_kiosk(uuid, boolean)'::regprocedure),
    $o$  if v_member.co_owner <> 'none' then$o$,
    $n$  if p_is_kiosk then
    perform public.require_feature(v_member.workspace_id, 'kioskMode');
  end if;
  if v_member.co_owner <> 'none' then$n$);
  if v_def is null then
    raise exception '1400: the set_member_kiosk anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- request_matrix_change: the rights of a role, asked for or changed at once
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.request_matrix_change(uuid, text, text[])'::regprocedure),
    $o$  if not public.has_permission(p_workspace_id, 'manageRoles') then raise exception 'only role managers may edit permissions' using errcode = 'DKN01'; end if;$o$,
    $n$  if not public.has_permission(p_workspace_id, 'manageRoles') then raise exception 'only role managers may edit permissions' using errcode = 'DKN01'; end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');$n$);
  if v_def is null then
    raise exception '1400: the request_matrix_change anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- request_matrix_permission: one right of a role
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.request_matrix_permission(uuid, text, text, boolean)'::regprocedure),
    $o$  if p_role not in ('co_owner','admin','member') then$o$,
    $n$  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner','admin','member') then$n$);
  if v_def is null then
    raise exception '1400: the request_matrix_permission anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- set_role_permissions: the same write without the question who decides; only the two above call it. Stated whole from its
-- live definition, which carries what was patched into it since; its other two refusals name
-- their code, as those of one right do.
-- restates 0180
CREATE OR REPLACE FUNCTION public.set_role_permissions(p_workspace_id uuid, p_role text, p_permissions text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_catalog text[] := public.role_permission_catalog();
  v_perm text;
begin
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner','admin','member') then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  foreach v_perm in array coalesce(p_permissions, '{}') loop
    if not (v_perm = any(v_catalog)) then
      raise exception 'unknown permission %', v_perm using errcode = 'DKN02', detail = 'permission';
    end if;
  end loop;
  update public.workspaces set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[p_role], coalesce(to_jsonb(p_permissions), '[]'::jsonb))
   where id = p_workspace_id;
end $function$;

-- set_role_permission: the same for one right
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.set_role_permission(uuid, text, text, boolean)'::regprocedure),
    $o$  if p_role not in ('co_owner','admin','member') then$o$,
    $n$  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner','admin','member') then$n$);
  if v_def is null then
    raise exception '1400: the set_role_permission anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- create_group_conversation: a new group
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_group_conversation(uuid, text, uuid[])'::regprocedure),
    $o$  v_me := public.my_active_member(p_workspace_id);$o$,
    $n$  v_me := public.my_active_member(p_workspace_id);
  perform public.require_feature(p_workspace_id, 'memberNotifications');$n$);
  if v_def is null then
    raise exception '1400: the create_group_conversation anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- direct_conversation: a new conversation of two; the one that is there is still found
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.direct_conversation(uuid, uuid)'::regprocedure),
    $o$  insert into public.conversations (workspace_id, kind, created_by)$o$,
    $n$  perform public.require_feature(p_workspace_id, 'memberNotifications');
  insert into public.conversations (workspace_id, kind, created_by)$n$);
  if v_def is null then
    raise exception '1400: the direct_conversation anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- send_conversation_message: an answer: the page of the conversation is closed too
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.send_conversation_message(uuid, text)'::regprocedure),
    $o$  -- A DIRECT message keeps its `to_member_id`, so every path that has$o$,
    $n$  perform public.require_feature(v_conversation.workspace_id, 'memberNotifications');
  -- A DIRECT message keeps its `to_member_id`, so every path that has$n$);
  if v_def is null then
    raise exception '1400: the send_conversation_message anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- send_conversation_message_v2: the same, sent once
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.send_conversation_message_v2(uuid, text, uuid)'::regprocedure),
    $o$  if v_me is null then raise exception 'not in this conversation' using errcode = 'DKN01', detail = 'conversation'; end if;$o$,
    $n$  if v_me is null then raise exception 'not in this conversation' using errcode = 'DKN01', detail = 'conversation'; end if;
  perform public.require_feature(v_conversation.workspace_id, 'memberNotifications');$n$);
  if v_def is null then
    raise exception '1400: the send_conversation_message_v2 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- add_conversation_participant: one more person in a group
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.add_conversation_participant(uuid, uuid)'::regprocedure),
    $o$  if v_conversation.kind <> 'group' then$o$,
    $n$  perform public.require_feature(v_conversation.workspace_id, 'memberNotifications');
  if v_conversation.kind <> 'group' then$n$);
  if v_def is null then
    raise exception '1400: the add_conversation_participant anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- send_member_note: a new note
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.send_member_note(uuid, uuid, text)'::regprocedure),
    $o$  insert into public.member_notes$o$,
    $n$  perform public.require_feature(p_workspace_id, 'memberNotifications');
  insert into public.member_notes$n$);
  if v_def is null then
    raise exception '1400: the send_member_note anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- forward_message: a message forwarded into a conversation of this business
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.forward_message(text, uuid, text, uuid, uuid)'::regprocedure),
    $o$    if length(v_src->>'body') > 500 then$o$,
    $n$    perform public.require_feature(v_conv.workspace_id, 'memberNotifications');
    if length(v_src->>'body') > 500 then$n$);
  if v_def is null then
    raise exception '1400: the forward_message anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The assistant's operations call the same functions: the refusal reaches the person as one, with its sentence.
-- mcp_execute_v1: the assistant hands the refusal on instead of failing. Stated whole from its live definition.
-- restates 1306: 2 of 82 lines change
CREATE OR REPLACE FUNCTION public.mcp_execute_v1(p_installation_id uuid, p_workspace_id uuid, p_operation text, p_arguments jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.mcp_call_context;
  v_args jsonb := coalesce(p_arguments, '{}'::jsonb);
  v_read boolean;
  v_digest text;
  v_stop jsonb;
  v_retry integer;
  v_out jsonb;
  v_envelope jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  c := public.mcp_authorize(p_installation_id, p_workspace_id, p_operation);
  c.request_id := p_request_id;
  if c.refusal is null and to_regprocedure(
       format('public.%I(public.mcp_call_context, jsonb)', 'mcp_op_' || p_operation)) is null then
    c.refusal := 'unknown_operation';
  end if;
  if c.refusal is not null then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
      case when c.refusal = 'unknown_operation' then 'validation_error' else 'denied' end, null, c.refusal));
  end if;
  v_read := c.spec->>'mutation' = 'read';
  if not v_read then
    if p_request_id is null then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
        'validation_error', null, 'invalid_arguments', jsonb_build_object('request_id', 'required')));
    end if;
    v_digest := md5(p_workspace_id::text || '|' || p_operation || '|' || (v_args - 'request_id')::text);
    v_stop := public.mcp_idempotent(c, p_request_id, v_digest);
    if v_stop is not null then return v_stop; end if;
  end if;
  -- #1630 — limited once authorised (a replay is not a new call), before work.
  v_retry := public.mcp_limit_retry_after(p_workspace_id, c.client_id, not v_read);
  if v_retry is not null then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
      'rate_limited', null, 'rate_limited') || jsonb_build_object('data', jsonb_build_object('retry_after', v_retry)));
  end if;
  if not v_read and c.spec->>'confirmation' = 'native' then
    v_stop := public.mcp_confirm(c, p_request_id, v_digest, v_args);
    if v_stop is not null then return v_stop; end if;
  end if;
  begin
    execute format('select public.%I($1, $2)', 'mcp_op_' || p_operation) into v_out using c, v_args;
  exception
    when invalid_parameter_value or invalid_text_representation or invalid_datetime_format
      -- #3704: an assistant's setup choice that is no choice (DKS02) is invalid_arguments, as 22023 was
      or sqlstate 'DKS02' then
      v_out := public.mcp_outcome_of(sqlstate, sqlerrm);
    when raise_exception or check_violation or exclusion_violation or unique_violation
      -- #3810: a booking refusal carries its DKK code (0739).
      or sqlstate 'DKK01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK04' or sqlstate 'DKK05' or sqlstate 'DKK06' or sqlstate 'DKK07' or sqlstate 'DKK08' or sqlstate 'DKK09' or sqlstate 'DKK10' or sqlstate 'DKK11' or sqlstate 'DKK12' or sqlstate 'DKK13' or sqlstate 'DKK15' or sqlstate 'DKK16' or sqlstate 'DKK17' or sqlstate 'DKK18' or sqlstate 'DKK19' or sqlstate 'DKK20' or sqlstate 'DKK21' or sqlstate 'DKK22' or sqlstate 'DKK23' or sqlstate 'DKK25' or sqlstate 'DKK26' or sqlstate 'DKK27' or sqlstate 'DKK28' or sqlstate 'DKK29' or sqlstate 'DKK30' or sqlstate 'DKK31' or sqlstate 'DKK32' or sqlstate 'DKK33' or sqlstate 'DKK34' or sqlstate 'DKK35' or sqlstate 'DKK36' or sqlstate 'DKK37' or sqlstate 'DKK41' or sqlstate 'DKK48'
      -- #3811: an invoicing refusal carries its code (0742).
      or sqlstate 'DKI01' or sqlstate 'DKI03' or sqlstate 'DKI04' or sqlstate 'DKI05' or sqlstate 'DKI06' or sqlstate 'DKI07' or sqlstate 'DKD01'
      -- a payment or a payout refused for its amount, its document, or because nothing is due
      or sqlstate 'DKI11' or sqlstate 'DKB02' or sqlstate 'DK409'
      -- #3821: a permission refusal carries its code (0745).
      or sqlstate 'DKN01'
      -- a function that is switched off
      or sqlstate 'DKG01'
      -- #4647: a payment detail refusal carries its code (1104).
      or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
      if v_read then raise; end if;
      v_out := public.mcp_outcome_of(sqlstate, sqlerrm);
  end;
  v_envelope := public.mcp_envelope(p_request_id, p_operation, p_workspace_id, v_out->>'status',
    case when v_out->>'status' = 'validation_error' then null else v_out->'data' end, v_out->>'code', v_out->'fields');
  if not v_read and v_out->>'status' <> 'validation_error' then
    insert into public.mcp_idempotency (installation_id, local_user_id, client_id, request_id,
      workspace_id, operation, args_digest, status, outcome)
    values (public.installation_id(), auth.uid(), c.client_id, p_request_id, p_workspace_id, p_operation, v_digest,
            case when v_out->>'status' in ('completed', 'pending_validation') then 'applied' else 'refused' end,
            v_envelope);
  end if;
  return public.mcp_usage_note(c.spec, v_envelope);
end;
$function$;
revoke execute on function public.mcp_execute_v1(uuid, uuid, text, jsonb, uuid) from public, anon;
revoke execute on function public.set_role_permissions(uuid, text, text[]) from public, anon;

-- mcp_outcome_of: and says why. Stated whole from its live definition.
-- restates 1299: 1 of 22 lines change
CREATE OR REPLACE FUNCTION public.mcp_outcome_of(p_sqlstate text, p_message text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_sqlstate = '22023' and p_message ilike '%not in this workspace%'
      then public.mcp_outcome('not_found', null, 'not_found')
    -- #3704 DKS02: an assistant's setup choice that is no choice
    when p_sqlstate in ('22023', '22P02', '22007', '22008', 'DKS02')
      then public.mcp_outcome('validation_error', null, 'invalid_arguments')
    -- #4647
    when p_sqlstate in ('DKP03', 'DKP04', 'DKP05', 'DKP06', 'DKP07', 'DKP08')
      then public.mcp_outcome('validation_error', null, case p_sqlstate
        when 'DKP03' then 'iban_shape' when 'DKP04' then 'iban_check_digits' when 'DKP05' then 'bic_shape'
        when 'DKP06' then 'qr_iban_range' when 'DKP07' then 'bank_code_shape' else 'paypal_space' end)
    else public.mcp_outcome('conflict',
           jsonb_build_object('reason', case when p_sqlstate = 'P0001' or p_sqlstate like 'DKK%'
      or p_sqlstate in ('DKI01', 'DKI03', 'DKI04', 'DKI05', 'DKI06', 'DKI07', 'DKI11', 'DKB02', 'DK409', 'DKD01', 'DKN01', 'DKG01') then left(p_message, 200) end), 'refused')
  end;
$function$;
revoke execute on function public.mcp_outcome_of(text, text) from public, anon, authenticated;

-- Guest visits have no page yet: a level no longer switches them on (dart run tool/build_setup_steps.dart). A lower one
-- still ends them where a business has them on.
-- restates 1395
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- setup_levels_plan: a level ends what a lower level no longer has, also what no level switches on
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.setup_levels_plan(uuid, jsonb)'::regprocedure),
    $o$          v_off := v_off || array(select jsonb_array_elements_text(l->'features'));$o$,
    $n$          v_off := v_off || array(select jsonb_array_elements_text(l->'features'));
          v_off := v_off || array(select jsonb_array_elements_text(coalesce(l->'ends', '[]'::jsonb)));$n$);
  if v_def is null then
    raise exception '1400: the setup_levels_plan anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1400);
