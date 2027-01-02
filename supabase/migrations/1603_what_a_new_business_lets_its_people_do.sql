-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- What a new business lets its people do (#5969).
--
--   1. A business created from now on gives its administrators three everyday rights more: the messages, booking and the calendar.
--      They stand in the row of the new business, where the owner changes them. The usual rights of the role stay as they are, so
--      nothing changes in a business that exists.
--      A template that names rights of the administrators keeps them; one that names none leaves these three.
--   2. A class, an appointment or a place is booked by a member. The setup guide therefore counts what members may do among the
--      steps to these three goals, and says "ready" only once the members may book, by the
--      role every member has or by a role of the business that somebody holds.

create function public.new_business_rights()
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object('admin', to_jsonb(public.role_default_permissions('admin') || array['useMessages', 'makeReservations', 'viewCalendar']));
$fn$;
revoke execute on function public.new_business_rights() from public, anon, authenticated;
comment on function public.new_business_rights() is 'The rights a new business starts with: its administrators also read the messages, book and open the calendar.';

create function public.members_may_book(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce(public.role_holds(p_workspace_id, 'member', 'makeReservations'), false)
      or (public.feature_effective(p_workspace_id, 'customRoles') and exists (
           select 1 from public.members m
            where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_owner and not m.is_admin and m.co_owner <> 'active'
              and 'makeReservations' = any (public.member_custom_permissions(m.id))));
$fn$;
revoke execute on function public.members_may_book(uuid) from public, anon, authenticated;
comment on function public.members_may_book(uuid) is 'Whether somebody who administers nothing may book: by the role of every member, or by a role of the business they hold.';

-- restates 1308: 13 of 67 lines change
create or replace function public.create_workspace(p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws_id uuid;
  twin_id uuid;
  v_pair uuid;
  v_other text;
  -- who administers the business also reads its messages, books and opens its calendar; the owner changes it under Roles
  v_roles jsonb := public.new_business_rights();
  -- Only an object is accepted. A client that sends an array or a
  -- string does not get to decide the shape of this column.
  v_flags jsonb := case
    when p_feature_flags is null then '{}'::jsonb
    when jsonb_typeof(p_feature_flags) = 'object' then p_feature_flags
    else '{}'::jsonb
  end;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.user_has_email(auth.uid()) then raise exception 'an owner must have an e-mail address' using errcode = 'DKN02', detail = 'owner_email'; end if;
  if coalesce(p_environment, 'dev') not in ('dev', 'prod') then
    raise exception 'unknown environment %', p_environment using errcode = 'DKN02', detail = 'environment';
  end if;
  v_pair := case when p_with_twin then gen_random_uuid() else null end;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment,
     pair_id, role_permissions)
  values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
          auth.uid(), coalesce(p_environment, 'dev'), v_pair, v_roles)
  returning id into ws_id;
  if v_flags <> '{}'::jsonb then
    perform public.feature_flags_write(ws_id, v_flags, null, '{"source": "creation"}'::jsonb);
  end if;
  -- #5287: a currency withdrawn on or before the new workspace's own day is refused; the creation rolls back.
  perform public.refuse('DKR04', jsonb_build_object('currency', c.code, 'withdrawn_on', c.withdrawn_on),
      format('the currency %s was withdrawn on %s', c.code, c.withdrawn_on))
     from public.currency_reference c
    where c.code = upper(p_currency_code)
      and c.withdrawn_on <= public.workspace_today(ws_id);
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
  values (ws_id, auth.uid(), true, true, 'founder', 0);
  update public.members set member_number = public.next_document_number(ws_id, 'member')
    where workspace_id = ws_id and user_id = auth.uid();
  -- the site that stands for the business itself: its first document already has an issuer
  perform public.ensure_default_site(ws_id);
  if p_with_twin then
    v_other := case when coalesce(p_environment, 'dev') = 'dev' then 'prod' else 'dev' end;
    insert into public.workspaces
      (name, country_code, currency_code, timezone, created_by, environment,
       pair_id, role_permissions)
    values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
            auth.uid(), v_other, v_pair, v_roles)
    returning id into twin_id;
    if v_flags <> '{}'::jsonb then
      perform public.feature_flags_write(twin_id, v_flags, null, '{"source": "creation"}'::jsonb);
    end if;
    insert into public.members (workspace_id, user_id, is_admin, is_owner, origin, subscription_pct)
    values (twin_id, auth.uid(), true, true, 'founder', 0);
    update public.members set member_number = public.next_document_number(twin_id, 'member')
      where workspace_id = twin_id and user_id = auth.uid();
    perform public.ensure_default_site(twin_id);
  end if;
  return ws_id;
end;
$function$;
revoke execute on function public.create_workspace(text, text, text, text, text, boolean, jsonb) from public, anon;

-- restates 0228: 25 of 69 lines change
create or replace function public.create_workspace_once(p_client_request_id uuid, p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb, p_template_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller uuid := auth.uid();
  v_claimed int := 0;
  v_existing uuid;
  v_id uuid;
begin
  if v_caller is null then
    raise exception 'not authenticated';
  end if;
  if p_client_request_id is null then
    raise exception 'a replayable creation needs a request id';
  end if;

  -- Claim the key. Exactly one caller wins; the rest read the answer. The
  -- key is the caller's own by construction: it is half of the primary key.
  insert into public.workspace_creation_requests (created_by, client_request_id)
  values (v_caller, p_client_request_id)
  on conflict do nothing;
  get diagnostics v_claimed = row_count;

  if v_claimed = 0 then
    select created_workspace_id into v_existing
      from public.workspace_creation_requests
     where created_by = v_caller and client_request_id = p_client_request_id;
    if v_existing is null then
      -- Claimed and not finished: still running in another transaction.
      -- A failed attempt rolled its claim back, so it is never this.
      raise exception 'that workspace is already being created';
    end if;
    return v_existing;
  end if;

  v_id := public.create_workspace(
    p_name, p_country_code, p_currency_code, p_timezone,
    p_environment, p_with_twin, p_feature_flags);

  -- The first template belongs to the creation: if it cannot be applied,
  -- nothing was created. `apply_workspace_template` checks the caller owns
  -- the target — they own the row just inserted — and that the template
  -- is readable.
  if p_template_id is not null then
    -- until it stands, it takes the functions of the template as they are, and so does its test business
    perform set_config('deskilo.being_made', (select string_agg(w.id::text, ' ') from public.workspaces s join public.workspaces w
      on w.id = s.id or w.pair_id = s.pair_id where s.id = v_id), true);
    perform public.apply_workspace_template(v_id, p_template_id);
    -- 0284: the twin is the same space; it gets the same template.
    perform public.apply_workspace_template(t.id, p_template_id)
       from public.workspaces s join public.workspaces t
         on t.pair_id = s.pair_id and t.id <> s.id
      where s.id = v_id and s.pair_id is not null;
    perform set_config('deskilo.being_made', '', true);
    -- a template that names no rights of the administrators leaves those a new business starts with
    update public.workspaces w set role_permissions = w.role_permissions || public.new_business_rights()
      from public.workspaces s
     where s.id = v_id and (w.id = s.id or w.pair_id = s.pair_id) and not w.role_permissions ? 'admin';
  end if;
  -- 0284: created as a pair, it is shown as one.
  if p_with_twin then
    perform public.feature_flags_write(w.id, '{"environmentPairs": true}'::jsonb, null, '{"source": "creation"}'::jsonb)
      from public.workspaces w cross join public.workspaces s
     where s.id = v_id and s.pair_id is not null and w.pair_id = s.pair_id;
  end if;

  update public.workspace_creation_requests
     set created_workspace_id = v_id
   where created_by = v_caller and client_request_id = p_client_request_id;
  return v_id;
end;
$function$;
revoke execute on function public.create_workspace_once(uuid, text, text, text, text, text, boolean, jsonb, uuid) from public, anon;

-- restates 1426: 6 of 27 lines change
create or replace function public.setup_goal_missing_steps()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{
    "no_class": "session_timetable",
    "class_full": "session_timetable",
    "no_teacher": "session_practitioners",
    "no_room": "session_rooms",
    "no_service": "session_services",
    "nobody_offers": "session_practitioners",
    "no_hours": "session_practitioners",
    "nothing_free": "session_practitioners",
    "no_place": "places",
    "no_open_day": "hours",
    "no_price": "pricing",
    "no_fee": "pricing",
    "nobody_on_fee": "invite",
    "members_may_not_book": "member_rights",
    "no_identity": "legal_identity",
    "no_vat": "legal_identity",
    "no_customer": null,
    "no_project": null,
    "no_open_project": null
  }'::jsonb
$function$;
revoke execute on function public.setup_goal_missing_steps() from public, anon, authenticated;

-- restates 1426: 6 of 36 lines change
create or replace function public.setup_goal_ready(p_workspace_id uuid, p_goal text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_missing text;
begin
  begin
    -- a goal without a check here is a fault and ends as unknown, never as ready
    case p_goal
      when 'class_booking' then v_missing := public.setup_goal_class_missing(p_workspace_id);
      when 'appointment' then v_missing := public.setup_goal_appointment_missing(p_workspace_id);
      when 'place_booking' then v_missing := public.setup_goal_place_missing(p_workspace_id);
      when 'membership_fee' then v_missing := public.setup_goal_fee_missing(p_workspace_id);
      -- a quote is sent only when the invoice it would become is complete
      when 'invoice', 'quote' then v_missing := public.setup_goal_customer_missing(p_workspace_id);
      when 'time' then v_missing := public.setup_goal_time_missing(p_workspace_id);
    end case;
    -- what there is to book is booked by a member, who needs the right to it
    if v_missing is null and p_goal in ('class_booking', 'appointment', 'place_booking')
       and not public.members_may_book(p_workspace_id) then
      v_missing := 'members_may_not_book';
    end if;
  exception
    -- Whole classes by their first name: a fault or a refusal (any DK code) from inside the check. The reader has been
    -- judged before, so the rest of the guide goes on. What stops the whole server, or the time limit, is not caught.
    when plpgsql_error or case_not_found or cardinality_violation or data_exception
      or syntax_error_or_access_rule_violation or sqlstate 'DK000' then
      raise warning 'whether % can be done in % was not checked: % (%)', p_goal, p_workspace_id, sqlerrm, sqlstate;
      return jsonb_build_object('goal', p_goal, 'state', 'unknown', 'missing', null, 'step', null);
  end;
  return jsonb_build_object('goal', p_goal, 'state', case when v_missing is null then 'ready' else 'missing' end,
    'missing', v_missing, 'step', public.setup_goal_missing_steps() -> v_missing);
end;
$function$;
revoke execute on function public.setup_goal_ready(uuid, text) from public, anon, authenticated;

-- restates 1426: 1 of 3 lines change
-- written by tool/build_setup_steps.dart
create or replace function public.setup_goal_table()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"steps":{"invoice":["legal_identity","payment_methods"],"class_booking":["session_services","session_timetable","member_rights"],"appointment":["session_services","session_practitioners","member_rights"],"place_booking":["places","pricing","member_rights"],"membership_fee":["pricing","invite"],"quote":["legal_identity"],"time":[]},"needs":{"invoice":"invoicing","class_booking":"sessions","appointment":"sessionAppointments","place_booking":"placeBooking","membership_fee":"subscriptionInvoices","quote":"customerQuotes","time":"projectTime"},"order":{"coworking":["place_booking","membership_fee","invoice"],"studio":["class_booking","appointment","invoice"],"practice":["appointment","class_booking","invoice"],"salon":["appointment","class_booking","invoice"],"freelancer":["invoice","quote","time"],"shop":["invoice"],"service":["invoice","quote","time"],"association":["membership_fee","invoice","place_booking"]},"usual_order":["place_booking","class_booking","appointment","invoice","membership_fee"],"all":["invoice","class_booking","appointment","place_booking","membership_fee","quote","time"]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_goal_table() from public, anon, authenticated;

select public.set_deskilo_schema_version(1603);
