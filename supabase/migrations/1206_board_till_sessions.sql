-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4457 (E06) -- a till board opens its till's session, records cash in and out, counts and closes it, and closes the
-- day, on the till of its lease only. The embedded-till function calls these functions with the lease's till, never one
-- the board sends (as 1001 does for receipts):
--   * counter_board_session_v1           what the board shows before it acts: its till, how the drawer is counted, the
--                                        notes and coins it carries, the reasons it offers, the business day and the
--                                        till's open session (or none)
--   * counter_board_session_open_v1      a session of the lease's till, opened with its float
--   * counter_board_cash_entry_v1        a paid-in or paid-out of a session of that till
--   * counter_board_session_expected_v1  the expected cash of a session of that till, where the counter may see it
--   * counter_board_session_close_v1     the count and close of a session of that till
--   * counter_board_day_close_v1         the day close of that till's site (the business as a whole for a till of no
--                                        site), answered as a short summary the board shows
--   * counter_board_day_report_v1        that summary again, for a day close of that site only
-- A session of another till is answered as an unknown one (DKL12 session_unknown), a day close of another site as an
-- unknown day (DKL14 day_unknown): the board learns nothing of another till. Each first checks that the caller may sell
-- where till boards are on, then calls the till's own function unchanged, as the cashier: the request id makes a retried
-- open, entry, close or day close answer as the first did, never twice; the blind count, the reasons, the paid-out limit
-- and the denominations stay the till's own rules.
-- audience: all row readers (no read changes; the board's session commands are scoped to the lease's till)

-- Refuses [p_session_id] unless it is a session of [p_workspace_id] at [p_till_id]: another till's is an unknown one.
create or replace function public.counter_board_session_of_till(p_workspace_id uuid, p_till_id uuid, p_session_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $fn$
begin
  if p_till_id is null or p_session_id is null or not exists (
       select 1 from public.counter_till_sessions s
        where s.id = p_session_id and s.workspace_id = p_workspace_id and s.till_id = p_till_id) then
    raise exception 'not a session of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'session_unknown')::text;
  end if;
end;
$fn$;
revoke execute on function public.counter_board_session_of_till(uuid, uuid, uuid) from public, anon, authenticated;

-- What a day close answers a board: its number, day and totals, never the whole report.
create or replace function public.counter_board_day_summary(p_close jsonb)
returns jsonb language sql immutable set search_path = '' as $fn$
  select jsonb_build_object(
    'day_close_id', p_close -> 'day_close_id',
    'number', p_close -> 'number',
    'business_date', coalesce(p_close -> 'business_date', p_close #> '{report,business_date}'),
    'sessions', coalesce(jsonb_array_length(p_close #> '{report,sessions}'), 0),
    'sales_total_minor', p_close #> '{report,sales_total_minor}',
    'differences_minor', p_close #> '{report,differences_minor}',
    'receipts', coalesce(p_close #> '{report,receipts,count}', '0'::jsonb),
    'replayed', coalesce(p_close -> 'replayed', 'false'::jsonb))
$fn$;
revoke execute on function public.counter_board_day_summary(jsonb) from public, anon, authenticated;

create or replace function public.counter_board_session_v1(p_workspace_id uuid, p_till_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_till public.counter_tills;
  v_session public.counter_till_sessions;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id;
  if v_till.id is null then
    raise exception 'not an active till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  select * into v_session from public.counter_till_sessions s
   where s.till_id = v_till.id and s.workspace_id = p_workspace_id and s.state = 'open';
  return jsonb_build_object(
    'till_id', v_till.id,
    'active', v_till.active,
    'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id),
    'business_date', public.workspace_today(p_workspace_id),
    'blind_count', coalesce((public.setting_value(p_workspace_id, 'counter.blind_count') #>> '{}')::boolean, true),
    'by_denomination', coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false),
    'denominations', to_jsonb(public.counter_till_cash_values(v_till)),
    -- the reasons the board offers: of cash in, of cash out and of a count's difference, in the business's order
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('code', r.code, 'name', r.name,
                                  'processes', to_jsonb(array(select p from unnest(r.processes) p where p in ('paid_in', 'paid_out', 'count_difference'))))
                                  order by r.sort_order, r.code)
                           from (select * from public.counter_cash_reasons c
                                  where c.workspace_id = p_workspace_id and not c.archived
                                    and c.processes && array['paid_in', 'paid_out', 'count_difference']
                                  order by c.sort_order, c.code limit 16) r), '[]'::jsonb),
    'session', case when v_session.id is null then null
                    else jsonb_build_object('id', v_session.id, 'float_minor', v_session.float_minor::text, 'opened_at', v_session.opened_at) end);
end;
$fn$;
revoke execute on function public.counter_board_session_v1(uuid, uuid) from public, anon;
grant execute on function public.counter_board_session_v1(uuid, uuid) to authenticated;

create or replace function public.counter_board_session_open_v1(
  p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_float_minor bigint, p_denominations jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  return public.counter_session_open_v1(p_workspace_id, p_request_id, p_till_id, p_float_minor, p_denominations);
end;
$fn$;
revoke execute on function public.counter_board_session_open_v1(uuid, uuid, uuid, bigint, jsonb) from public, anon;
grant execute on function public.counter_board_session_open_v1(uuid, uuid, uuid, bigint, jsonb) to authenticated;

create or replace function public.counter_board_cash_entry_v1(
  p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_session_id uuid, p_kind text, p_amount_minor bigint, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  perform public.counter_board_session_of_till(p_workspace_id, p_till_id, p_session_id);
  return public.counter_cash_entry_v1(p_workspace_id, p_request_id, p_session_id, p_kind, p_amount_minor, p_reason, null);
end;
$fn$;
revoke execute on function public.counter_board_cash_entry_v1(uuid, uuid, uuid, uuid, text, bigint, text) from public, anon;
grant execute on function public.counter_board_cash_entry_v1(uuid, uuid, uuid, uuid, text, bigint, text) to authenticated;

create or replace function public.counter_board_session_expected_v1(p_workspace_id uuid, p_till_id uuid, p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  perform public.counter_board_session_of_till(p_workspace_id, p_till_id, p_session_id);
  return public.counter_session_expected_v1(p_workspace_id, p_session_id);
end;
$fn$;
revoke execute on function public.counter_board_session_expected_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.counter_board_session_expected_v1(uuid, uuid, uuid) to authenticated;

-- A board takes nothing to the bank: what is banked is said in the app.
create or replace function public.counter_board_session_close_v1(
  p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_session_id uuid, p_counted_minor bigint, p_denominations jsonb,
  p_difference_reason text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  perform public.counter_board_session_of_till(p_workspace_id, p_till_id, p_session_id);
  return public.counter_session_close_v1(p_workspace_id, p_request_id, p_session_id, p_counted_minor, p_denominations,
    p_difference_reason, 0);
end;
$fn$;
revoke execute on function public.counter_board_session_close_v1(uuid, uuid, uuid, uuid, bigint, jsonb, text) from public, anon;
grant execute on function public.counter_board_session_close_v1(uuid, uuid, uuid, uuid, bigint, jsonb, text) to authenticated;

-- The day of the lease till's site; [p_business_date] is the day the board was told (counter_board_session_v1), so a
-- retry after midnight asks for the same day.
create or replace function public.counter_board_day_close_v1(p_workspace_id uuid, p_till_id uuid, p_request_id uuid, p_business_date date)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id;
  if v_till.id is null then
    raise exception 'not an active till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  return public.counter_board_day_summary(
    public.counter_day_close_v1(p_workspace_id, p_request_id, v_till.site_id, p_business_date));
end;
$fn$;
revoke execute on function public.counter_board_day_close_v1(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.counter_board_day_close_v1(uuid, uuid, uuid, date) to authenticated;

create or replace function public.counter_board_day_report_v1(p_workspace_id uuid, p_till_id uuid, p_day_close_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_till public.counter_tills;
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board acts on the till of its lease');
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id;
  if v_till.id is null or not exists (
       select 1 from public.counter_day_closes c
        where c.id = p_day_close_id and c.workspace_id = p_workspace_id and c.site_key = coalesce(v_till.site_id::text, '')) then
    raise exception 'not a day close of this business' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'day_unknown')::text;
  end if;
  return public.counter_board_day_summary(public.counter_day_report_v1(p_workspace_id, p_day_close_id));
end;
$fn$;
revoke execute on function public.counter_board_day_report_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.counter_board_day_report_v1(uuid, uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1206);
