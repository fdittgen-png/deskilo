-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The price of a place is found by every person who may ask for it, and a room of a rented floor is refused with a code:
--   * room_use_units and refuse are callable by a signed-in person, as the functions that need them already are.
--   * reservation_rental_guard refuses with DKK48 and names which of its five rules refused; its words are unchanged.
--   * mcp_execute_v1 lists DKK48 beside the other booking refusals: until now it knew these refusals by the general state.

-- Both work from their arguments alone and read no row: room_use_units counts the units of a length, refuse only raises.
-- price_rule_quote, price_unit_span_end and currency_minor_digits run with the rights of the person who asks and call them.
grant execute on function public.room_use_units(text, timestamptz, timestamptz, text, int, text, numeric) to authenticated;
grant execute on function public.refuse(text, jsonb, text) to authenticated;

comment on function public.room_use_units(text, timestamptz, timestamptz, text, int, text, numeric) is
  'How many hours, half days or days a length covers in the time zone of the business. Reads no table.';
comment on function public.refuse(text, jsonb, text) is
  'Raises a refusal with its DK code, its details and its words. Reads and writes nothing.';

-- Refuses a booking of a rented room that its lease does not allow. The detail of DKK48 is {"reason", "date"}: whole_level,
-- not_leased, not_yet_available (date: the first day), no_longer_available (date: the last day), not_open_to_customer.
-- restates 0496
CREATE OR REPLACE FUNCTION public.reservation_rental_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desk uuid;
  v_office uuid;
  v_level uuid;
  v_kind text;
  v_rental public.room_rentals;
  v_tz text;
  v_first date;
  v_last date;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;

  v_desk := coalesce(new.desk_id, (select s.desk_id from public.seats s where s.id = new.seat_id));
  v_office := coalesce(new.office_id, (select d.office_id from public.desks d where d.id = v_desk));
  v_level := coalesce(new.level_id, (select o.level_id from public.offices o where o.id = v_office));
  select l.kind into v_kind from public.levels l where l.id = v_level;
  if v_kind is null or v_kind = 'own' then
    -- an own level may still hold a rental row (never created, but be exact)
    if v_office is null or not exists (select 1 from public.room_rentals r where r.office_id = v_office) then
      return new;
    end if;
  end if;

  if new.level_id is not null then
    raise exception 'a rented room is booked room by room, not as a whole level'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'whole_level')::text;
  end if;
  select * into v_rental from public.room_rentals r where r.office_id = v_office;
  if v_rental.id is null or v_rental.status <> 'active' then
    raise exception 'that room is not rented'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_leased')::text;
  end if;

  select w.timezone into v_tz from public.workspaces w where w.id = new.workspace_id;
  v_first := (new.starts_at at time zone v_tz)::date;
  v_last := ((new.ends_at - make_interval(secs => 1)) at time zone v_tz)::date;
  if v_first < v_rental.available_from then
    raise exception 'that room is available from %', to_char(v_rental.available_from, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'not_yet_available', 'date', v_rental.available_from)::text;
  end if;
  if v_rental.available_until is not null and v_last > v_rental.available_until then
    raise exception 'that room is available until %', to_char(v_rental.available_until, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'no_longer_available', 'date', v_rental.available_until)::text;
  end if;
  if not public.room_audience_has(v_rental.id, new.member_id) then
    raise exception 'that room is not open to you'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_open_to_customer')::text;
  end if;
  return new;
end;
$function$;
revoke execute on function public.reservation_rental_guard() from public, anon, authenticated;

-- The facade of the assistants answers this refusal as it answers the other booking refusals, by name: it knew it by the
-- general state, and without the code the assistant would read a fault. The code list is the one change.
-- restates 1299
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

select public.set_deskilo_schema_version(1305);
