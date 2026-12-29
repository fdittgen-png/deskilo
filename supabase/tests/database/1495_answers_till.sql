-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The answers a till sells, takes money and closes its day by: each noted name is there, of its kind, empty or missing only where
-- the notes say so. The notes are contracts/consumer/answers/till.json; they stand in the block below, which the tool writes.
-- Each case is asked as the person the app asks it as, on a small business that is rolled back.
begin;
select plan(26);

-- answers: written by dart run tool/consumer_answers.dart --write, from here
create temp table answer_notes (notes jsonb) on commit drop;
insert into answer_notes values ($notes${
"counter_day_close_v1": {"cases":["two sessions, two rates"],"paths":{"(answer)":"object","day_close_id":"text","number":"text","report":"object","report.business_date":"text","report.corrections":"object","report.corrections.total_minor":"text","report.deposits_returned_minor":"text","report.differences_minor":"text","report.paid_in_minor":"text","report.paid_out_minor":"text","report.receipts":"object","report.receipts.first":"text","report.receipts.last":"text","report.refunds":"object","report.sales_by_rate":{"kind":"list","least":{"two sessions, two rates":2}},"report.sales_by_rate[]":"object","report.sales_by_rate[].category":"text","report.sales_by_rate[].gross_minor":"text","report.sales_by_rate[].net_minor":"text","report.sales_by_rate[].percent":"number","report.sales_by_rate[].tax_minor":"text","report.sales_by_tender":"object","report.sales_total_minor":"text","report.sessions":{"kind":"list","least":{"two sessions, two rates":2}},"report.sessions[]":"object","report.sessions[].banked_minor":"text","report.sessions[].counted_minor":"text","report.sessions[].difference_minor":"text","report.sessions[].difference_reason":{"kind":"text","empty":["two sessions, two rates"]},"report.sessions[].expected_minor":"text","report.sessions[].float_minor":"text","report.sessions[].till":"text","report.sessions[].unresolved_card_minor":"text"},"not_seen":["business_date","report.sessions[].approved_by","report.sessions[].closed_with_unsent","report.sessions[].decided_alone","report.sessions[].unsent_count","report.sessions[].unsent_minor"]},
"counter_day_report_v1": {"cases":["two sessions, two rates"],"paths":{"(answer)":"object","business_date":"text","day_close_id":"text","number":"text","report":"object","report.business_date":"text","report.corrections":"object","report.corrections.total_minor":"text","report.deposits_returned_minor":"text","report.differences_minor":"text","report.paid_in_minor":"text","report.paid_out_minor":"text","report.receipts":"object","report.receipts.first":"text","report.receipts.last":"text","report.refunds":"object","report.sales_by_rate":{"kind":"list","least":{"two sessions, two rates":2}},"report.sales_by_rate[]":"object","report.sales_by_rate[].category":"text","report.sales_by_rate[].gross_minor":"text","report.sales_by_rate[].net_minor":"text","report.sales_by_rate[].percent":"number","report.sales_by_rate[].tax_minor":"text","report.sales_by_tender":"object","report.sales_total_minor":"text","report.sessions":{"kind":"list","least":{"two sessions, two rates":2}},"report.sessions[]":"object","report.sessions[].banked_minor":"text","report.sessions[].counted_minor":"text","report.sessions[].difference_minor":"text","report.sessions[].difference_reason":{"kind":"text","empty":["two sessions, two rates"]},"report.sessions[].expected_minor":"text","report.sessions[].float_minor":"text","report.sessions[].till":"text","report.sessions[].unresolved_card_minor":"text"},"not_seen":["report.sessions[].approved_by","report.sessions[].closed_with_unsent","report.sessions[].decided_alone","report.sessions[].unsent_count","report.sessions[].unsent_minor"]},
"counter_invoice_payment_v1": {"cases":["a part of an invoice"],"paths":{"(answer)":"object","due_after_minor":"text","number":"text","receipt_id":"text","replayed":"flag"}},
"counter_item_lots_v1": {"cases":["nothing on the shelves","three lots, one past its date"],"paths":{"(answer)":"object","lots":{"kind":"list","least":{"three lots, one past its date":2}},"lots[]":"object","lots[].code":"text","lots[].expired":"flag","lots[].expires_on":"text","lots[].lot_id":"text","lots[].quantity":"text"}},
"counter_readiness_v1": {"cases":["before the first till","open","two tills, papers missing","one till, papers missing","the device does not answer"],"paths":{"(answer)":"object","commissioning":"object","commissioning.kinds":{"kind":"list","least":{"one till, papers missing":2,"the device does not answer":2,"two tills, papers missing":2}},"commissioning.kinds[]":"object","commissioning.kinds[].binds":"text","commissioning.kinds[].kind":"text","commissioning.kinds[].scope":"text","commissioning.missing":{"kind":"list","least":{"one till, papers missing":2,"the device does not answer":1,"two tills, papers missing":1}},"commissioning.missing[]":"object","commissioning.missing[].kind":"text","commissioning.missing[].reason":"text","commissioning.missing[].scope":"text","commissioning.missing[].till_id":{"kind":"text","missing":["one till, papers missing","the device does not answer","two tills, papers missing"]},"commissioning.state":"text","country":"text","details":"flag","fiscal_obligation":"text","mode":"text","operations":{"kind":"list","least":{"before the first till":2,"one till, papers missing":2,"open":2,"the device does not answer":2,"two tills, papers missing":2}},"operations[]":"object","operations[].adapter":{"kind":"text","empty":["one till, papers missing","the device does not answer","two tills, papers missing"]},"operations[].confirmed":"flag","operations[].effective_from":"text","operations[].note":"text","operations[].operation":"text","operations[].outcome":"text","operations[].reason":"text","operations[].specification":"text","operations[].specification_version":"text","operations_ready":"flag","outages":{"kind":"list","least":{"the device does not answer":2}},"outages[]":"object","outages[].blocked":"flag","outages[].cutoff_at":"text","outages[].outage_id":"text","outages[].reopened_until":{"kind":"not known","empty":["the device does not answer"]},"outages[].started_at":"text","outages[].till_id":"text","owner":"flag","ready":"flag","tills":{"kind":"list","least":{"the device does not answer":2,"two tills, papers missing":2}},"tills[]":"object","tills[].missing":{"kind":"list","least":{"the device does not answer":1,"two tills, papers missing":2}},"tills[].missing[]":"object","tills[].missing[].kind":"text","tills[].missing[].reason":"text","tills[].missing[].scope":"text","tills[].missing[].till_id":"text","tills[].name":"text","tills[].state":"text","tills[].till_id":"text"},"not_seen":["commissioning.exempt_until","commissioning.exemption_basis","commissioning.exemption_lapsed_at","operations[].evidence"]},
"counter_receipt_draft_v1": {"cases":["two lines","to be signed"],"paths":{"(answer)":"object","issue_receipt":"text","lines":{"kind":"list","least":{"to be signed":1,"two lines":2}},"lines[]":"object","lines[].amount_cents":"number","lines[].commercial":"object","lines[].commercial.line_id":"text","lines[].commercial.quantity":"text","lines[].label":"text","note":"text","receipt_id":"text","revision":"number","totals":"object","totals.currency":"text","totals.gross_minor":"text","totals.net_minor":"text","totals.tax_minor":"text","tse":{"kind":"object","missing":["two lines"]},"tse.action":"text","tse.receipt_id":"text"},"not_seen":["lines[].returned"]},
"counter_receipt_finalize_v1": {"cases":["paid in cash","paid by card","goods with their lots"],"paths":{"(answer)":"object","lines":{"kind":"list","least":{"goods with their lots":2}},"lines[]":"object","lines[].line_no":"number","lines[].tracks":{"kind":"list","least":{"goods with their lots":1}},"lines[].tracks[]":"object","lines[].tracks[].code":"text","lines[].tracks[].kind":"text","lines[].tracks[].quantity":"text","number":"text","receipt_id":"text","totals":"object","totals.currency":"text","totals.gross_minor":"text","totals.net_minor":"text","totals.tax_minor":"text"}},
"counter_selling_places_v1": {"cases":["a place chosen for the till"],"paths":{"(answer)":"object","default_code":"text","places":{"kind":"list","least":{"a place chosen for the till":2}},"places[]":"object","places[].code":"text","places[].id":"text","places[].name":"text","places[].path":{"kind":"list","least":{"a place chosen for the till":1}},"places[].path[]":"text"}},
"counter_session_close_v1": {"cases":["a difference with its reason","nothing missing"],"paths":{"(answer)":"object","banked_minor":"text","counted_minor":"text","difference_minor":"text","expected_minor":"text","session_id":"text","unresolved_card_minor":"text"},"not_seen":["approved_by","decided_alone"]},
"counter_session_expected_v1": {"cases":["nothing sold yet","a card not answered yet","closed"],"paths":{"(answer)":"object","cash_refunds_minor":"number","cash_sales_minor":"number","expected_minor":"number","float_minor":"number","paid_in_minor":"number","paid_out_minor":"number","session_id":"text","state":"text","unresolved_card_minor":"number"}},
"counter_session_open_v1": {"cases":["opened"],"paths":{"(answer)":"object","float_minor":"text","session_id":"text","till_id":"text"}},
"counter_tender_request_v1": {"cases":["a card is asked for"],"paths":{"(answer)":"object","amount_minor":"number","provider_key":"text","tender_id":"text"}},
"counter_tender_resolve_v1": {"cases":["accepted"],"paths":{"(answer)":"object","reconciliation":{"kind":"not known","empty":["accepted"]},"state":"text"}},
"till_terminals_v1": {"cases":["no till","four boards, one sold on"],"paths":{"(answer)":{"kind":"list","least":{"four boards, one sold on":2}},"[]":"object","[].board_profile":"text","[].cashier_asked":"flag","[].device_id":"text","[].fingerprint":"text","[].firmware":"text","[].id":"text","[].last_seen_at":{"kind":"text","empty":["four boards, one sold on"]},"[].lease":{"kind":"object","empty":["four boards, one sold on"]},"[].lease.expires_at":"text","[].lease.id":"text","[].lease.member_name":"text","[].pending":{"kind":"object","empty":["four boards, one sold on"]},"[].pending.amount_minor":"text","[].pending.currency":"text","[].pending.receipt_id":"text","[].pending.request_id":"text","[].pending.since":"text","[].place_id":{"kind":"text","empty":["four boards, one sold on"]},"[].place_kind":{"kind":"text","empty":["four boards, one sold on"]},"[].place_name":{"kind":"text","empty":["four boards, one sold on"]},"[].purpose":"text","[].status":"text","[].tag_item_id":{"kind":"text","empty":["four boards, one sold on"]},"[].tag_item_name":{"kind":"text","empty":["four boards, one sold on"]},"[].till_id":"text","[].till_name":"text"},"not_seen":["[].mine"]}
}$notes$);
-- What the notes are held by: written into each file of answers, the same text in all of them.
-- Ids that read as numbers, so that a case can name a person or a thing.
create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00005622' || lpad(n::text, 4, '0'))::uuid
$f$;

-- One French business u(101) with p_flags switched on: u(1) owns it (member u(201)), u(2) and u(3) are its members u(202) and
-- u(203), u(4) belongs to no business. Each area adds what its own cases need.
create function pg_temp.a_business(p_flags jsonb) returns void language plpgsql as $f$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'person' || n || '@answers.test',
         '', now(), now(), now() from generate_series(1, 4) n;
  update public.profiles p set email = (select u.email from auth.users u where u.id = p.id), display_name = 'Person', company = 'Company', street = 'Street 1', postal_code = '75001', city = 'Paris',
         country_code = 'FR', legal_id = '12345678900012' where p.id in (select pg_temp.u(n) from generate_series(1, 4) n);
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id,
                                 legal_id, street, city, postal_code, address)
  values (pg_temp.u(101), 'Answers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), p_flags, 'vat_registered', 'FR40303265045',
          '30326504500014', 'Street 2', 'Paris', '75001', 'Street 2, 75001 Paris');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
         (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
         (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
end
$f$;

-- A floor in that business: the level u(801) with the room u(811), its desk u(821) and the seats u(831) and u(832). It is open
-- at every hour of every day.
create function pg_temp.a_floor() returns void language sql as $f$
  update public.workspaces set booking_rules = '{"simultaneous_reservations": 2, "open_weekdays": [1,2,3,4,5,6,7], "granularity": "flexible",
    "work_start_minutes": 0, "work_end_minutes": 1440, "min_duration_minutes": 1}' where id = pg_temp.u(101);
  insert into public.levels (id, workspace_id, name) values (pg_temp.u(801), pg_temp.u(101), 'Floor');
  insert into public.offices (id, workspace_id, level_id, name, bookable_as_whole, x, y, w, h)
  values (pg_temp.u(811), pg_temp.u(101), pg_temp.u(801), 'Room', true, 0, 0, 10, 10);
  insert into public.desks (id, workspace_id, office_id, name, x, y, w, h)
  values (pg_temp.u(821), pg_temp.u(101), pg_temp.u(811), 'Desk', 1, 1, 4, 2);
  insert into public.seats (id, workspace_id, desk_id, name, x, y)
  values (pg_temp.u(831), pg_temp.u(101), pg_temp.u(821), 'A1', 1, 1), (pg_temp.u(832), pg_temp.u(101), pg_temp.u(821), 'A2', 2, 1)
$f$;

-- A studio in that business: the class u(301) with two places, on the timetable u(701) from p_day on, once a week at p_at; the
-- free class u(302) an hour later, whose teacher u(503) is not named in public; the appointment u(303) with a deposit, every day; the rooms u(401) and u(402); the
-- teachers u(501), there on every day, and u(502), who helps.
create function pg_temp.a_studio(p_day date, p_at time) returns void language plpgsql as $f$
begin
  update public.workspaces set role_permissions = '{"member": ["makeReservations"]}', vat_regime_confirmed_at = now()
   where id = pg_temp.u(101);
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
  insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, room_kind,
                               delivery, session_opens_days, session_step_minutes, session_deposit_percent, level) values
    (pg_temp.u(301), pg_temp.u(101), 'Class', 2000, pg_temp.u(301), 60, 'class', 2, 'yoga', 'on_site', 40, null, null, 'Beginners'),
    (pg_temp.u(302), pg_temp.u(101), 'Open class', 0, pg_temp.u(301), 60, 'class', 12, 'yoga', 'on_site', 40, null, null, null),
    (pg_temp.u(303), pg_temp.u(101), 'Massage', 6000, pg_temp.u(301), 60, 'appointment', 1, 'treatment', 'on_site', 40, 30, 25, null);
  -- each member has a pass of ten classes
  insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
  values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                           source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), pg_temp.u(901), jsonb_build_object('kind', 'session_pass',
         'name', 'Ten classes', 'sessions', 10, 'quota_period', null, 'quota', null, 'validity_days', 180, 'category_ids', '[]'::jsonb),
         10, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 90, 'active', 'grant', pg_temp.u(201), 'welcome'
    from generate_series(1, 3) n;
  insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
    (pg_temp.u(401), pg_temp.u(101), 'Studio', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Cabin', 'treatment', 1);
  insert into public.session_practitioners (id, workspace_id, display_name, member_id, public_consent) values
    (pg_temp.u(501), pg_temp.u(101), 'Teacher', pg_temp.u(201), true), (pg_temp.u(502), pg_temp.u(101), 'Second teacher', null, true),
    (pg_temp.u(503), pg_temp.u(101), 'Unnamed teacher', null, false);
  update public.session_practitioners set public_consent = true where id = pg_temp.u(501);
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 303) s;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
  select pg_temp.u(101), pg_temp.u(501), d, '08:00', '20:00', true from generate_series(1, 7) d;
  insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
                                                duration_minutes, capacity, valid_from)
  select pg_temp.u(e), pg_temp.u(101), pg_temp.u(s), pg_temp.u(p), pg_temp.u(401), extract(isodow from p_day)::int, t, 60, c, p_day
    from (values (701, 301, 501, p_at, 2), (702, 302, 503, p_at + interval '1 hour', 12)) v(e, s, p, t, c);
  perform public.session_generate(pg_temp.u(e), p_day + 30) from generate_series(701, 702) e;
  insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
  select workspace_id, id, pg_temp.u(502), 'organiser', 1 from public.sessions where entry_id = pg_temp.u(701);
end
$f$;

-- Runs one statement as the person p_user and gives its first value: what a case needs done before it asks.
create function pg_temp.act(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare
  v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

create temp table answers_asked (function text, name text, answer jsonb, refused text) on commit drop;

-- Asks public.<call> as the person p_user, signed in as the app is, and keeps what came under the name of the case.
create function pg_temp.ask(p_name text, p_user uuid, p_call text) returns jsonb language plpgsql as $f$
declare
  v_function text := split_part(p_call, '(', 1);
  v_answer jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  if (select bool_or(p.proretset) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_function) then
    execute 'select coalesce(jsonb_agg(to_jsonb(r)), ''[]'') from public.' || p_call || ' r' into v_answer;
  else
    execute 'select to_jsonb(public.' || p_call || ')' into v_answer;
  end if;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into answers_asked values (v_function, p_name, v_answer, null);
  -- Printed only for the tool that takes the notes; what stands here was made up by the test.
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'ANSWER|%', jsonb_build_object('function', v_function, 'case', p_name, 'answer', v_answer);
  end if;
  return v_answer;
exception when others then
  reset role;
  insert into answers_asked values (v_function, p_name, null, sqlstate || ' ' || sqlerrm);
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'REFUSED|% "%": % %', v_function, p_name, sqlstate, sqlerrm;
  end if;
  return null;
end
$f$;

-- What p_value at p_path does not keep of p_notes in the case p_name, one line each. p_at is the path with the number of
-- each element, so that one element of a list is found on its own. A name that is not noted is passed over.
create function pg_temp.answer_differs(p_notes jsonb, p_name text, p_path text, p_at text, p_value jsonb)
returns setof text language plpgsql as $f$
declare
  v_note jsonb := p_notes -> p_path;
  v_kind text := case jsonb_typeof(v_note) when 'string' then v_note #>> '{}' else v_note ->> 'kind' end;
  v_is text := case coalesce(jsonb_typeof(p_value), 'null') when 'string' then 'text' when 'boolean' then 'flag'
                 when 'array' then 'list' when 'null' then 'empty' else jsonb_typeof(p_value) end;
  v_below text := case p_path when '(answer)' then '' else p_path || '.' end;
  v_at text := case p_at when '(answer)' then '' else p_at || '.' end;
  v_name text;
  v_least int;
begin
  if v_note is null then return; end if;
  if v_is = 'empty' then
    if not coalesce(v_note -> 'empty' ? p_name, false) then
      return next format('%s: noted %s, came empty', p_at, v_kind);
    end if;
    return;
  end if;
  if v_kind not in (v_is, 'not known', 'several kinds') then
    return next format('%s: noted %s, came %s', p_at, v_kind, v_is);
    return;
  end if;
  if v_is = 'list' then
    v_least := coalesce((v_note -> 'least' ->> p_name)::int, 0);
    if jsonb_array_length(p_value) < v_least then
      return next format('%s: noted at least %s elements, came %s', p_at, v_least, jsonb_array_length(p_value));
    end if;
    return query select d from jsonb_array_elements(p_value) with ordinality e(value, n),
      pg_temp.answer_differs(p_notes, p_name, case p_path when '(answer)' then '' else p_path end || '[]',
                             case p_at when '(answer)' then '' else p_at end || '[' || n || ']', e.value) d;
  elsif v_is = 'object' then
    if p_notes ? (v_below || '*') then
      return query select d from jsonb_each(p_value) e,
        pg_temp.answer_differs(p_notes, p_name, v_below || '*', v_at || e.key, e.value) d;
    end if;
    for v_name in
      select substr(k, length(v_below) + 1) from jsonb_object_keys(p_notes) k
       where starts_with(k, v_below) and substr(k, length(v_below) + 1) !~ '[.*]|\[\]' and k <> '(answer)'
    loop
      if p_value ? v_name then
        return query select pg_temp.answer_differs(p_notes, p_name, v_below || v_name, v_at || v_name, p_value -> v_name);
      elsif not coalesce(p_notes -> (v_below || v_name) -> 'missing' ? p_name, false) then
        return next format('%s: noted, came without it', v_at || v_name);
      end if;
    end loop;
  end if;
end
$f$;

-- One test for each case of each noted function.
create function pg_temp.answers_hold() returns setof text language plpgsql as $f$
declare
  v record;
begin
  for v in
    select f.key as function, c.name, a.answer, a.refused, a.function is not null as asked, f.value -> 'paths' as paths
      from answer_notes cross join jsonb_each(notes) f
           cross join jsonb_array_elements_text(f.value -> 'cases') with ordinality c(name, n)
      left join answers_asked a on a.function = f.key and a.name = c.name
     order by f.key collate "C", c.n
  loop
    return next extensions.is(
      case when not v.asked then 'was not asked' when v.refused is not null then 'refused: ' || v.refused
           else (select string_agg(d, '; ') from pg_temp.answer_differs(v.paths, v.name, '(answer)', '(answer)', v.answer) d) end,
      null, format('%s, "%s": every noted name is there, of its kind', v.function, v.name));
  end loop;
end
$f$;
-- answers: to here

do $seed$
begin
  perform pg_temp.a_business('{"services": true, "invoicing": true, "standaloneInvoicing": true, "stockManagement": true, "stockLots": true,
    "stockReceiving": true, "purchaseOrders": true, "purchases": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}');
  update public.workspaces set country_code = 'ES', timezone = 'Europe/Madrid', live_since = now(), vat_regime_confirmed_at = now()
   where id = pg_temp.u(101);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
  values (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard'),
         (pg_temp.u(303), pg_temp.u(101), 'Reduced', 10, 'S', false, 'reduced');
  insert into public.counter_cash_reasons (workspace_id, code, name, processes)
  values (pg_temp.u(101), 'miscount', 'Miscounted', '{count_difference}');
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"');
  -- a good that is tracked by its date, on two shelves
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, vat_rate_id)
  values (pg_temp.u(311), pg_temp.u(101), 'Yoghurt', 150, true, 'piece', 'expiry', true, pg_temp.u(303));
  insert into public.stock_locations (id, workspace_id, parent_id, kind, code, active)
  select pg_temp.u(321), pg_temp.u(101), id, 'zone', 'FLOOR', true from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN';
end
$seed$;

select pg_temp.a_floor();

-- ── what is sold, and from where ───────────────────────────────────
do $cases$
declare
  v_today date := public.workspace_today(pg_temp.u(101));
begin
  perform pg_temp.ask('before the first till', pg_temp.u(1), format('counter_readiness_v1(%L)', pg_temp.u(101)));
  perform pg_temp.ask('no till', pg_temp.u(1), format('till_terminals_v1(%L)', pg_temp.u(101)));
  perform set_config('t.till', pg_temp.act(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, ''Till 1'', null, true) ->> ''till_id''',
    pg_temp.u(101), pg_temp.u(671))), true);
  perform pg_temp.act(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, ''Till 2'', null, true)', pg_temp.u(101), pg_temp.u(672)));
  -- a board on each till, one at a price and one at a seat; on the first somebody asks to be let in, on the second somebody sells
  insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at)
  select pg_temp.u(330 + n), pg_temp.u(101), id, pg_temp.u(335 + n), 'lcdwiki_e32r40t_v1', 'AB12-CD3' || n, '1.0.4', 'v1', repeat(n::text, 64), 'paired', now()
    from (select id, row_number() over (order by name collate "C")::int as n from public.counter_tills where workspace_id = pg_temp.u(101)) t;
  insert into public.till_terminal_leases (id, workspace_id, terminal_id, till_id, lease_hash, request_expires_at)
  select pg_temp.u(341), workspace_id, id, till_id, repeat('1', 64), now() + interval '5 minutes' from public.till_terminals where id = pg_temp.u(331);
  insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at, purpose, tag_item_id, place_kind, place_id)
  select pg_temp.u(330 + v.n), pg_temp.u(101), t.till_id, pg_temp.u(335 + v.n), t.board_profile, 'AB12-CD3' || v.n, t.firmware, t.protocol, repeat(v.n::text, 64), 'paired', now(), v.p, v.i, v.k, v.w
    from public.till_terminals t, (values (3, 'price_tag', pg_temp.u(311), null, null), (4, 'seat_display', null, 'seat', pg_temp.u(831))) v(n, p, i, k, w)
   where t.id = pg_temp.u(331);
  update public.till_terminals set last_seen_at = now(), pending_payment = '{"request_id": "r", "receipt_id": "s", "amount_minor": "4000", "currency": "EUR"}', pending_since = now() where id = pg_temp.u(332);
  insert into public.till_terminal_leases (id, workspace_id, terminal_id, till_id, lease_hash, request_expires_at, member_id, user_id, auth_session_id, granted_at, expires_at)
  select pg_temp.u(342), workspace_id, id, till_id, repeat('2', 64), now(), pg_temp.u(201), pg_temp.u(1), pg_temp.u(343), now(), now() + interval '1 hour'
    from public.till_terminals where id = pg_temp.u(332);
  perform pg_temp.ask('a place chosen for the till', pg_temp.u(1), format('counter_selling_places_v1(%L)', pg_temp.u(101)));
  perform pg_temp.ask('nothing on the shelves', pg_temp.u(1), format('counter_item_lots_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(311), current_setting('t.till')));
  perform pg_temp.act(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')', pg_temp.u(101), pg_temp.u(680 + n), jsonb_build_array(jsonb_build_object(
    'item_id', pg_temp.u(311), 'quantity', '5', 'from', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier'),
    'to', pg_temp.u(321), 'new_lot', jsonb_build_object('code', 'L-' || n, 'expires_on', v_today + n * 5 - 6, 'total_cost_minor', 100)))))
    from generate_series(1, 3) n;
  perform pg_temp.ask('three lots, one past its date', pg_temp.u(1), format('counter_item_lots_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(311), current_setting('t.till')));
end
$cases$;

-- ── a day at the till ──────────────────────────────────────────────
do $cases$
declare
  c_line constant text := '{"description": "Item", "quantity": "2", "unit_price": "10.00", "supply": "general",
    "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}';
  v_body constant text := format('{"till_id": "%s", "source_ref": "%%s", "note": "For later", "lines": [%s, %s]}', current_setting('t.till'), c_line, c_line);
  v_draft constant text := format('counter_receipt_draft_v1(%L, %%L, null, null, %%L::jsonb)', pg_temp.u(101));
  v_final constant text := format('counter_receipt_finalize_v1(%L, %%L, %%L, 1, %%L::jsonb)', pg_temp.u(101));
  v_expected constant text := format('counter_session_expected_v1(%L, %%L)', pg_temp.u(101));
  v_close constant text := format('counter_session_close_v1(%L, %%L, %%L, %%s, null, %%L, 0)', pg_temp.u(101));
  v_session text; v_first jsonb; v_second jsonb; v_goods jsonb; v_tender jsonb; v_day jsonb;
begin
  v_session := pg_temp.ask('opened', pg_temp.u(1), format('counter_session_open_v1(%L, %L, %L, 1000, null)', pg_temp.u(101), pg_temp.u(673), current_setting('t.till'))) ->> 'session_id';
  perform pg_temp.ask('nothing sold yet', pg_temp.u(1), format(v_expected, v_session));
  v_first := pg_temp.ask('two lines', pg_temp.u(1), format(v_draft, pg_temp.u(674), format(v_body, 'a')));
  perform pg_temp.ask('paid in cash', pg_temp.u(1), format(v_final, pg_temp.u(675), v_first ->> 'receipt_id', '[{"kind": "cash", "amount_minor": 4000}]'));
  v_second := pg_temp.act(pg_temp.u(1), 'select public.' || format(v_draft, pg_temp.u(676), format(v_body, 'b')))::jsonb;
  v_tender := pg_temp.ask('a card is asked for', pg_temp.u(1), format('counter_tender_request_v1(%L, %L, %L, ''card'', 4000)', pg_temp.u(101), pg_temp.u(677), v_second ->> 'receipt_id'));
  perform pg_temp.ask('a card not answered yet', pg_temp.u(1), format(v_expected, v_session));
  perform pg_temp.ask('accepted', pg_temp.u(1), format('counter_tender_resolve_v1(%L, %L, %L, ''accepted'', ''ref-1'')', pg_temp.u(101), pg_temp.u(678), v_tender ->> 'tender_id'));
  perform pg_temp.ask('paid by card', pg_temp.u(1), format(v_final, pg_temp.u(679), v_second ->> 'receipt_id', format('[{"tender_id": "%s"}]', v_tender ->> 'tender_id')));
  v_goods := pg_temp.act(pg_temp.u(1), 'select public.' || format(v_draft, pg_temp.u(691), format('{"till_id": "%1$s", "source_ref": "c", "lines": [%2$s, %3$s]}',
    current_setting('t.till'), format('{"item_id": "%s", "quantity": "7"}', pg_temp.u(311)), format('{"item_id": "%s", "quantity": "1"}', pg_temp.u(311)))))::jsonb;
  perform pg_temp.ask('goods with their lots', pg_temp.u(1), format(v_final, pg_temp.u(692), v_goods ->> 'receipt_id', '[{"kind": "cash", "amount_minor": 1200}]'));
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature)
  values (pg_temp.u(513), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'A-3', 'T', '[]', 5000, 'EUR', 'Company', 'Answers', 'Person', 'sig');
  perform pg_temp.ask('a part of an invoice', pg_temp.u(1), format('counter_invoice_payment_v1(%L, %L, %L, %L, 2000, ''[{"kind": "cash", "amount_minor": 2000}]'')',
    pg_temp.u(101), pg_temp.u(693), v_session, pg_temp.u(513)));
  perform pg_temp.ask('four boards, one sold on', pg_temp.u(1), format('till_terminals_v1(%L)', pg_temp.u(101)));
  perform pg_temp.ask('open', pg_temp.u(1), format('counter_readiness_v1(%L, %L)', pg_temp.u(101), current_setting('t.till')));
  perform pg_temp.ask('a difference with its reason', pg_temp.u(1), format(v_close, pg_temp.u(694), v_session, 7000, 'miscount'));
  perform pg_temp.ask('closed', pg_temp.u(1), format(v_expected, v_session));
  -- the second till had a short day too, and nothing was missing in it
  v_session := pg_temp.act(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 1000, null) ->> ''session_id''', pg_temp.u(101), pg_temp.u(715),
    (select id from public.counter_tills where workspace_id = pg_temp.u(101) and name = 'Till 2')));
  perform pg_temp.ask('nothing missing', pg_temp.u(1), format(v_close, pg_temp.u(716), v_session, 1000, ''));
  update public.workspaces set feature_flags = feature_flags || '{"counterDayClose": true}' where id = pg_temp.u(101);
  v_day := pg_temp.ask('two sessions, two rates', pg_temp.u(1), format('counter_day_close_v1(%L, %L, null, %L)', pg_temp.u(101), pg_temp.u(695), public.workspace_today(pg_temp.u(101))));
  perform pg_temp.ask('two sessions, two rates', pg_temp.u(1), format('counter_day_report_v1(%L, %L)', pg_temp.u(101), v_day ->> 'day_close_id'));
end
$cases$;

-- ── a business whose receipts a security device signs ──────────────
do $cases$
declare
  v_till text;
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_regime_confirmed_at, live_since, feature_flags)
  select pg_temp.u(102), 'Signed', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered', now(), now(), w.feature_flags
    from public.workspaces w where w.id = pg_temp.u(101);
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
  values (pg_temp.u(211), pg_temp.u(102), pg_temp.u(1), true, true, 'active') on conflict do nothing;
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
  values (pg_temp.u(302), pg_temp.u(102), 'Standard', 19, 'S', true, 'standard');
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(102), 'counter.fiscal_obligation', '"register_required"');
  insert into public.counter_tse_connections (workspace_id, tss_id, environment) values (pg_temp.u(102), pg_temp.u(351), 'live');
  v_till := pg_temp.act(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, ''Till 1'', null, true) ->> ''till_id''', pg_temp.u(102), pg_temp.u(711)));
  perform pg_temp.act(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, ''Till 2'', null, true)', pg_temp.u(102), pg_temp.u(712)));
  perform pg_temp.ask('two tills, papers missing', pg_temp.u(1), format('counter_readiness_v1(%L)', pg_temp.u(102)));
  perform pg_temp.ask('one till, papers missing', pg_temp.u(1), format('counter_readiness_v1(%L, %L)', pg_temp.u(102), v_till));
  perform pg_temp.act(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 0, null)', pg_temp.u(102), pg_temp.u(713), v_till));
  insert into public.counter_tse_clients (workspace_id, till_id, client_id, serial_number)
  select workspace_id, id, gen_random_uuid(), 'serial' from public.counter_tills where workspace_id = pg_temp.u(102);
  perform pg_temp.ask('to be signed', pg_temp.u(1), format('counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)', pg_temp.u(102), pg_temp.u(714), format(
    '{"till_id": "%s", "source_ref": "d", "lines": [{"description": "Item", "quantity": "1", "unit_price": "10.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}', v_till)));
  insert into public.counter_tse_outages (workspace_id, till_id, started_at, reason)
  select workspace_id, id, now(), 'no answer' from public.counter_tills where workspace_id = pg_temp.u(102);
  perform pg_temp.ask('the device does not answer', pg_temp.u(1), format('counter_readiness_v1(%L)', pg_temp.u(102)));
end
$cases$;

select pg_temp.answers_hold();
select * from finish();
rollback;
