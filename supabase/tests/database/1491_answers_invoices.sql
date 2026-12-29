-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The answers the app reads its invoices and payments from: each noted name is there, of its kind, empty or missing only where
-- the notes say so. The notes are contracts/consumer/answers/invoices.json; they stand in the block below, which the tool writes.
-- Each case is asked as the person the app asks it as, on a small business that is rolled back.
begin;
select plan(39);

-- answers: written by dart run tool/consumer_answers.dart --write, from here
create temp table answer_notes (notes jsonb) on commit drop;
insert into answer_notes values ($notes${
"apply_payment_to_invoices": {"cases":["a payment on an invoice"],"paths":{"(answer)":"object","invoices":"number","left_cents":"number"}},
"business_receivables_page_v1": {"cases":["open invoices","more on the next page","nothing in the currency"],"paths":{"(answer)":"object","next":{"kind":"object","empty":["nothing in the currency","open invoices"]},"next.id":"text","next.issued_at":"text","rows":{"kind":"list","least":{"more on the next page":1,"open invoices":2}},"rows[]":"object","rows[].awaiting_cents":"number","rows[].currency":"text","rows[].due_on":"text","rows[].invoice_id":"text","rows[].issued_at":"text","rows[].member_id":"text","rows[].member_name":"text","rows[].number":"text","rows[].refund_waiting_cents":"number","rows[].state":"text","rows[].still_due_cents":"number","rows[].total_cents":"number"}},
"customer_statement_v1": {"cases":["open invoices, payments and a credit","no invoice"],"paths":{"(answer)":"object","as_of":"text","currencies":{"kind":"list","least":{"open invoices, payments and a credit":2}},"currencies[]":"object","currencies[].balance_cents":"number","currencies[].credits":"list","currencies[].credits[]":"object","currencies[].credits[].category":"text","currencies[].credits[].description":"text","currencies[].credits[].ledger_id":"text","currencies[].credits[].left_cents":"number","currencies[].credits[].on":"text","currencies[].currency":"text","currencies[].invoices":{"kind":"list","least":{"open invoices, payments and a credit":1}},"currencies[].invoices[]":"object","currencies[].invoices[].allocations":"list","currencies[].invoices[].allocations[]":"object","currencies[].invoices[].allocations[].amount_cents":"number","currencies[].invoices[].allocations[].awaiting_approval":"flag","currencies[].invoices[].allocations[].on":"text","currencies[].invoices[].allocations[].payment_id":"text","currencies[].invoices[].credited":"flag","currencies[].invoices[].due_on":"text","currencies[].invoices[].invoice_id":"text","currencies[].invoices[].issued_at":"text","currencies[].invoices[].number":"text","currencies[].invoices[].state":"text","currencies[].invoices[].still_due_cents":"number","currencies[].invoices[].total_cents":"number","currencies[].still_due_cents":"number","currencies[].unapplied_cents":"number","member_id":"text"}},
"invoice_email_state_v1": {"cases":["no sender is set","nothing sent yet","available with two sends","no address"],"paths":{"(answer)":"object","address_problem":"text","available":"flag","reason":"text","recipient":"text","sends":{"kind":"list","least":{"available with two sends":2}},"sends[]":"object","sends[].created_at":"text","sends[].finished_at":{"kind":"text","empty":["available with two sends"]},"sends[].id":"text","sends[].invoice_id":"text","sends[].kind":"text","sends[].reason":"text","sends[].recipient":"text","sends[].state":"text"}},
"issue_standalone_invoice_v1": {"cases":["issued","asked again"],"paths":{"(answer)":"object","invoice_id":"text","number":"text","replayed":"flag"}},
"member_account": {"cases":["nothing yet","invoices and payments"],"paths":{"(answer)":"object","credit_cents":"number","net_position_cents":"number","open_invoices":{"kind":"list","least":{"invoices and payments":2}},"open_invoices[]":"object","open_invoices[].invoice_id":"text","open_invoices[].number":"text","open_invoices[].paid_cents":"number","open_invoices[].period":{"kind":"text","empty":["invoices and payments"]},"open_invoices[].remaining_cents":"number","open_invoices[].total_cents":"number","open_total_cents":"number","refunds_due_cents":"number"}},
"member_statement": {"cases":["two charges and two payments","a price of their own"],"paths":{"(answer)":"object","accessory_supplement_cents":"number","balance_cents":"number","credits_cents":"number","desk_supplement_cents":"number","discount_percent":"number","extra_half_days":"number","fee_cents":"number","granted_half_days":"number","included_half_days":"number","level_supplement_cents":"number","negotiated":"object","negotiated.active":"flag","negotiated.applied":"flag","negotiated.default_fee_cents":"number","negotiated.default_overage_fee_cents":"number","negotiated.discount_percent":{"kind":"number","empty":["two charges and two payments"]},"negotiated.fee_cents":{"kind":"number","empty":["two charges and two payments"]},"negotiated.overage_fee_cents":{"kind":"number","empty":["two charges and two payments"]},"negotiated.valid_from":{"kind":"text","empty":["two charges and two payments"]},"office_supplement_cents":"number","open_days":"number","overage_cents":"number","overage_policy":"text","overage_rate_cents":"number","period":"text","remaining_half_days":"number","subscription_pct":"number","used_half_days":"number"}},
"payment_credentials_status": {"cases":["no provider","two providers"],"paths":{"(answer)":"object","*":"object","*.configured":"flag","*.public":"object","*.secret_keys":{"kind":"list","least":{"two providers":2}},"*.secret_keys[]":"text"}},
"payment_invoice_capacity_v1": {"cases":["a payment not used yet","a payment used in part"],"paths":{"(answer)":{"kind":"list","least":{"a payment not used yet":2,"a payment used in part":2}},"[]":"object","[].can_take":"flag","[].invoice_id":"text","[].still_due_cents":"number"}},
"preview_invoice": {"cases":["two charges and two payments","a price of their own"],"paths":{"(answer)":"object","lines":{"kind":"list","least":{"a price of their own":1,"two charges and two payments":2}},"lines[]":"object","lines[].amount_cents":"number","lines[].kind":"text","lines[].label":"text","lines[].quantity":"number","lines[].vat_percent":"number","total_cents":"number"}},
"preview_standalone_invoice_v1": {"cases":["a draft without lines","a business without address and number","two lines"],"paths":{"(answer)":"object","missing":{"kind":"list","least":{"a business without address and number":2,"a draft without lines":1}},"missing[]":"text","preview":{"kind":"object","empty":["a business without address and number","a draft without lines"]},"preview.currency":"text","preview.lines":{"kind":"list","least":{"two lines":2}},"preview.lines[]":"object","preview.lines[].amount_cents":"number","preview.lines[].commercial":"object","preview.lines[].commercial.*":"several kinds","preview.lines[].commercial.*.*":"several kinds","preview.lines[].commercial.description":"text","preview.lines[].kind":"text","preview.lines[].label":"text","preview.lines[].quantity":"number","preview.lines[].vat_category":"text","preview.lines[].vat_percent":"number","preview.total_cents":"number","preview.vat_totals":{"kind":"list","least":{"two lines":2}},"preview.vat_totals[]":"object","preview.vat_totals[].category":"text","preview.vat_totals[].gross_cents":"number","preview.vat_totals[].net_cents":"number","preview.vat_totals[].percent":"number","preview.vat_totals[].vat_cents":"number"},"not_seen":["preview.lines[].commercial.*.role","preview.lines[].net_cents","preview.lines[].sells","preview.lines[].source_number","preview.lines[].tax_cents","preview.lines[].text"]},
"request_invoice_issue_v1": {"cases":["the first month","asked again","it waits for approval"],"paths":{"(answer)":"object","event_id":{"kind":"text","missing":["asked again","the first month"]},"invoice_id":{"kind":"text","missing":["it waits for approval"]},"pending":"flag"}},
"resolve_invoice_email_v1": {"cases":["the second did not arrive"],"paths":{"(answer)":"object","created_at":"text","finished_at":"text","id":"text","invoice_id":"text","kind":"text","reason":"text","recipient":"text","state":"text"}},
"take_invoice_payment_v1": {"cases":["a part of an invoice","the rest of it","asked again","it waits for approval"],"paths":{"(answer)":"object","due_after_cents":"number","excess_cents":"number","invoice_id":"text","matched_cents":"number","payment_id":"text","replayed":"flag","state":"text","waiting_event_id":{"kind":"text","empty":["a part of an invoice","asked again","the rest of it"]}}}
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
  perform pg_temp.a_business('{"invoicing": true, "moneyTab": true, "standaloneInvoicing": true, "invoiceEmail": true}');
  update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
         (pg_temp.u(302), pg_temp.u(101), 'Reduced 10 %', 10, 'S', false, true, '2000-01-01') on conflict do nothing;
  -- what a month is billed from: two charges and two payments for u(202)
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, period, amount_cents, description, vat_percent) values
    (pg_temp.u(501), pg_temp.u(101), pg_temp.u(202), 'charge', 'service', '2026-09', 1250, 'Locker', 20),
    (pg_temp.u(502), pg_temp.u(101), pg_temp.u(202), 'charge', 'service', '2026-09', 1200, 'Coffee', 10),
    (pg_temp.u(503), pg_temp.u(101), pg_temp.u(202), 'credit', 'payment', '2026-09', 500, 'Paid ahead', null),
    (pg_temp.u(504), pg_temp.u(101), pg_temp.u(202), 'credit', 'payment', '2026-09', 700, 'Paid ahead again', null);
  -- a price of their own for u(203)
  insert into public.price_negotiations (workspace_id, member_id, fee_cents, overage_fee_cents, discount_percent, valid_from, status)
  values (pg_temp.u(101), pg_temp.u(203), 900, 100, 5, '2026-01-01', 'active');
end
$seed$;

-- ── invoices written by hand ───────────────────────────────────────
do $cases$
declare
  c_line constant text := '{"description":"Consulting","quantity":"1","unit_price":"100","basis":"net","supply":"general",
     "base_quantity":"1","unit":{"code":"hour","label":"h","un_ece_code":"HUR"}}';
  v_reduced constant text := replace(c_line, '{"desc', format('{"vat_rate_id":"%s","desc', pg_temp.u(302)));
  v_empty text; v_full text; v_second text; v_third text; v_today date := public.workspace_today(pg_temp.u(101));
  v_save constant text := 'select public.save_standalone_invoice_draft_v1(%1$L, null, null, %2$L, %4$L, %4$L::date + 30, '
    ''''', '''', %3$L::jsonb) ->> ''draft_id''';
begin
  v_empty := pg_temp.act(pg_temp.u(1), format(v_save, pg_temp.u(101), pg_temp.u(202), '[]', v_today));
  v_full := pg_temp.act(pg_temp.u(1), format(v_save, pg_temp.u(101), pg_temp.u(202), '[' || c_line || ',' || v_reduced || ']', v_today));
  v_second := pg_temp.act(pg_temp.u(1), format(v_save, pg_temp.u(101), pg_temp.u(202), '[' || c_line || ']', v_today));
  v_third := pg_temp.act(pg_temp.u(1), format(v_save, pg_temp.u(101), pg_temp.u(202), '[' || c_line || ']', v_today));
  perform pg_temp.ask('a draft without lines', pg_temp.u(1), format('preview_standalone_invoice_v1(%L, %L, 1)', pg_temp.u(101), v_empty));
  update public.workspaces set street = '', city = '', address = '', legal_id = '', vat_id = '' where id = pg_temp.u(101);
  perform pg_temp.ask('a business without address and number', pg_temp.u(1), format('preview_standalone_invoice_v1(%L, %L, 1)', pg_temp.u(101), v_full));
  update public.workspaces set street = 'Street 2', city = 'Paris', address = 'Street 2, 75001 Paris', legal_id = '30326504500014', vat_id = 'FR40303265045'
   where id = pg_temp.u(101);
  perform pg_temp.ask('two lines', pg_temp.u(1), format('preview_standalone_invoice_v1(%L, %L, 1)', pg_temp.u(101), v_full));
  perform pg_temp.ask('issued', pg_temp.u(1), format('issue_standalone_invoice_v1(%L, %L, 1, %L)', pg_temp.u(101), v_full, pg_temp.u(601)));
  perform pg_temp.ask('asked again', pg_temp.u(1), format('issue_standalone_invoice_v1(%L, %L, 1, %L)', pg_temp.u(101), v_full, pg_temp.u(601)));
  perform pg_temp.act(pg_temp.u(1), format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)', pg_temp.u(101), v_second, pg_temp.u(602)));
  perform pg_temp.act(pg_temp.u(1), format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)', pg_temp.u(101), v_third, pg_temp.u(608)));
end
$cases$;

-- ── what a member owes ─────────────────────────────────────────────
do $cases$
declare
  v_first uuid := (select id from public.invoices where workspace_id = pg_temp.u(101) and currency = 'EUR' order by number collate "C" limit 1);
  v_second uuid := (select id from public.invoices where workspace_id = pg_temp.u(101) and currency = 'EUR' order by number collate "C" desc limit 1);
  v_third uuid := (select id from public.invoices where workspace_id = pg_temp.u(101) and currency = 'EUR' order by number collate "C" offset 1 limit 1);
  v_today date := public.workspace_today(pg_temp.u(101));
  v_rest int;
begin
  -- an invoice in another currency, so that a statement has two
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at)
  values (pg_temp.u(511), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'A-1', 'T', '[]', 12000, 'CHF', 'Company', 'Answers', 'Person',
          'sig', now() - interval '5 days');
  select total_cents - 1000 into v_rest from public.invoices where id = v_first;
  perform pg_temp.ask('two charges and two payments', pg_temp.u(1), format('preview_invoice(%L, %L, ''2026-09'')', pg_temp.u(101), pg_temp.u(202)));
  perform pg_temp.ask('a price of their own', pg_temp.u(1), format('preview_invoice(%L, %L, ''2026-09'')', pg_temp.u(101), pg_temp.u(203)));
  perform pg_temp.ask('two charges and two payments', pg_temp.u(2), format('member_statement(%L, ''2026-09'')', pg_temp.u(202)));
  perform pg_temp.ask('a price of their own', pg_temp.u(3), format('member_statement(%L, ''2026-09'')', pg_temp.u(203)));
  perform pg_temp.ask('open invoices', pg_temp.u(1), format('business_receivables_page_v1(%L, ''EUR'')', pg_temp.u(101)));
  perform pg_temp.ask('more on the next page', pg_temp.u(1), format('business_receivables_page_v1(%L, ''EUR'', p_limit => 1)', pg_temp.u(101)));
  perform pg_temp.ask('nothing in the currency', pg_temp.u(1), format('business_receivables_page_v1(%L, ''USD'')', pg_temp.u(101)));
  perform pg_temp.ask('a part of an invoice', pg_temp.u(1), format('take_invoice_payment_v1(%L, %L, 1000, ''cash'', %L, '''', %L)', pg_temp.u(101), v_first, v_today, pg_temp.u(603)));
  perform pg_temp.ask('the rest of it', pg_temp.u(1), format('take_invoice_payment_v1(%L, %L, %s, ''bank_transfer'', %L, ''Thanks'', %L)', pg_temp.u(101), v_first, v_rest, v_today, pg_temp.u(604)));
  perform pg_temp.ask('asked again', pg_temp.u(1), format('take_invoice_payment_v1(%L, %L, %s, ''bank_transfer'', %L, ''Thanks'', %L)', pg_temp.u(101), v_first, v_rest, v_today, pg_temp.u(604)));
  perform pg_temp.act(pg_temp.u(1), format('select public.take_invoice_payment_v1(%L, %L, 1000, ''cash'', %L, '''', %L)', pg_temp.u(101), v_third, v_today, pg_temp.u(609)));
  insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
  perform pg_temp.ask('it waits for approval', pg_temp.u(1), format('take_invoice_payment_v1(%L, %L, 1000, ''cash'', %L, '''', %L)', pg_temp.u(101), v_third, v_today, pg_temp.u(606)));
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  perform pg_temp.ask('open invoices, payments and a credit', pg_temp.u(2), format('customer_statement_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(202), v_today));
  perform pg_temp.ask('no invoice', pg_temp.u(3), format('customer_statement_v1(%L, %L, %L)', pg_temp.u(101), pg_temp.u(203), v_today));
  perform pg_temp.ask('a payment not used yet', pg_temp.u(1), format('payment_invoice_capacity_v1(%L, %L)', pg_temp.u(101), pg_temp.u(503)));
  perform pg_temp.ask('a payment on an invoice', pg_temp.u(1), format('apply_payment_to_invoices(%L, %L, %L::jsonb, %L)', pg_temp.u(101), pg_temp.u(503),
    jsonb_build_array(jsonb_build_object('invoice_id', v_second, 'amount_cents', 300)), 'Agreed'));
  perform pg_temp.ask('a payment used in part', pg_temp.u(1), format('payment_invoice_capacity_v1(%L, %L)', pg_temp.u(101), pg_temp.u(503)));
  perform pg_temp.ask('nothing yet', pg_temp.u(3), format('member_account(%L)', pg_temp.u(203)));
  perform pg_temp.ask('the first month', pg_temp.u(1), format('request_invoice_issue_v1(%L, %L, ''2026-09'', %L)', pg_temp.u(101), pg_temp.u(202), pg_temp.u(605)));
  perform pg_temp.ask('asked again', pg_temp.u(1), format('request_invoice_issue_v1(%L, %L, ''2026-09'', %L)', pg_temp.u(101), pg_temp.u(202), pg_temp.u(605)));
  perform pg_temp.ask('invoices and payments', pg_temp.u(2), format('member_account(%L)', pg_temp.u(202)));
  -- a business that approves its invoices answers with the request instead
  insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_issue', 1);
  perform pg_temp.ask('it waits for approval', pg_temp.u(1), format('request_invoice_issue_v1(%L, %L, ''2026-08'', %L)', pg_temp.u(101), pg_temp.u(203), pg_temp.u(607)));
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  perform pg_temp.ask('no provider', pg_temp.u(1), format('payment_credentials_status(%L)', pg_temp.u(101)));
  insert into public.payment_credentials (workspace_id, provider, config) values
    (pg_temp.u(101), 'stripe', '{"publishable_key": "p", "secret_key": "s"}'), (pg_temp.u(101), 'paypal', '{"client_id": "c", "client_secret": "s"}');
  perform pg_temp.ask('two providers', pg_temp.u(1), format('payment_credentials_status(%L)', pg_temp.u(101)));
end
$cases$;

-- ── an invoice by e-mail ───────────────────────────────────────────
do $cases$
declare
  v_first uuid := (select id from public.invoices where workspace_id = pg_temp.u(101) and currency = 'EUR' order by number collate "C" limit 1);
  v_second uuid := (select id from public.invoices where workspace_id = pg_temp.u(101) and currency = 'EUR' order by number collate "C" desc limit 1);
  v_ask constant text := format('invoice_email_state_v1(%L, %%L)', pg_temp.u(101));
  v_begin constant text := format('select public.begin_invoice_email_v1(%L, %%L, %%L, ''fr'', %%L)', pg_temp.u(101));
begin
  perform pg_temp.ask('no sender is set', pg_temp.u(1), format(v_ask, v_first));
  perform pg_temp.act(pg_temp.u(1), format('select public.save_business_mail_sender_v1(%L, ''billing@answers.test'', ''Answers'', ''fixture_key_562201'', null)', pg_temp.u(101)));
  perform pg_temp.ask('nothing sent yet', pg_temp.u(1), format(v_ask, v_first));
  perform pg_temp.act(pg_temp.u(1), format(v_begin, v_first, 'first', pg_temp.u(701)));
  perform public.finish_invoice_email(pg_temp.u(701), 'accepted', 'prov-1', '');
  perform pg_temp.act(pg_temp.u(1), format(v_begin, v_first, 'resend', pg_temp.u(702)));
  perform pg_temp.ask('available with two sends', pg_temp.u(1), format(v_ask, v_first));
  perform public.finish_invoice_email(pg_temp.u(702), 'unconfirmed', '', '');
  perform pg_temp.ask('the second did not arrive', pg_temp.u(1), format('resolve_invoice_email_v1(%L, %L, false)', pg_temp.u(101), pg_temp.u(702)));
  update auth.users set email = null where id = pg_temp.u(2);
  update public.profiles set email = '' where id = pg_temp.u(2);
  perform pg_temp.ask('no address', pg_temp.u(1), format(v_ask, v_second));
end
$cases$;

select pg_temp.answers_hold();

-- ── what a changed function is found by ────────────────────────────
-- A copy of invoice_email_state_v1 with p_from replaced by p_to, asked for the first invoice in the case p_name: what the notes
-- of the real one say to its answer. A text that does not stand in the function is an error, so no change can be planted in vain.
create function pg_temp.changed(p_name text, p_changes text[]) returns text language plpgsql as $f$
declare
  v_text text := replace(pg_get_functiondef('public.invoice_email_state_v1(uuid, uuid)'::regprocedure), 'invoice_email_state_v1', 'a_changed_copy');
  v_answer jsonb;
begin
  for i in 1 .. array_length(p_changes, 1) by 2 loop
    if strpos(v_text, p_changes[i]) = 0 then raise exception 'not in the function: %', p_changes[i]; end if;
    v_text := replace(v_text, p_changes[i], p_changes[i + 1]);
  end loop;
  execute v_text;
  grant execute on function public.a_changed_copy(uuid, uuid) to authenticated;
  v_answer := pg_temp.ask(p_name, pg_temp.u(1), format('a_changed_copy(%L, %L)', pg_temp.u(101),
    (select invoice_id from public.invoice_email_sends where id = pg_temp.u(701))));
  return (select string_agg(d, '; ') from answer_notes, pg_temp.answer_differs(notes -> 'invoice_email_state_v1' -> 'paths', p_name,
                                                                              '(answer)', '(answer)', v_answer) d);
end
$f$;
select is(pg_temp.changed('no address', array[$$'recipient', coalesce(v_recipient, '')$$, $$'recipient', v_recipient$$]),
          'recipient: noted text, came empty', 'a value that is empty on one branch only is found there');
update auth.users set email = 'person2@answers.test' where id = pg_temp.u(2);
update public.profiles set email = 'person2@answers.test' where id = pg_temp.u(2);
select is(pg_temp.changed('available with two sends', array[$$'recipient', coalesce(v_recipient, '')$$, $$'recipient', v_recipient$$]),
          null, 'and the other branch keeps the notes');
select is(pg_temp.changed('available with two sends', array[$$'available', v_on$$, $$'usable', v_on$$,
                          'invoice_email_send_json(s.id)', $$invoice_email_send_json(s.id) || '{"available": true}'$$]),
          'available: noted, came without it', 'a name that moved into the elements of a list is found, though its word stays in the text');
select is(pg_temp.changed('available with two sends', array['invoice_email_send_json(s.id)',
                          format('invoice_email_send_json(s.id) - case when s.id = %L then ''id'' else '''' end', pg_temp.u(702))]),
          'sends[2].id: noted, came without it', 'a name that only the second element lost is found');
select is(pg_temp.changed('available with two sends', array[$$'available', v_on$$, $$'added', 1, 'available', v_on$$,
                          'invoice_email_send_json(s.id)', $$invoice_email_send_json(s.id) || '{"added": null}'$$]),
          null, 'a name that was only added passes');
-- That function has no number; the account of a member has.
create function public.a_changed_account(p_member_id uuid) returns jsonb language sql as $f$
  select a || jsonb_build_object('credit_cents', a ->> 'credit_cents') from public.member_account(p_member_id) a
$f$;
grant execute on function public.a_changed_account(uuid) to authenticated;
select is((select string_agg(d, '; ') from answer_notes, pg_temp.answer_differs(notes -> 'member_account' -> 'paths', 'nothing yet', '(answer)',
             '(answer)', pg_temp.ask('nothing yet', pg_temp.u(3), format('a_changed_account(%L)', pg_temp.u(203)))) d),
          'credit_cents: noted number, came text', 'a number that became text is found');
select * from finish();
rollback;
