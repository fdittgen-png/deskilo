-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4144 (0806): every server function that runs with its definer's rights and
-- reads reservations, seats, desks, offices or levels applies their reading
-- rules (room_visible, level_visible, desk_room_visible,
-- reservation_place_visible, place_visible_to, booking_place_hidden) or is listed below with the
-- tables it reads and what it returns. Read from the database itself, keyed
-- by signature. The list is closed: a new reader fails until it applies the
-- rules or is listed; an entry fails when its function no longer exists,
-- reads other tables, or now applies the rules.
-- test/lint/definer_event_readers_test.dart checks each listed signature
-- against the effective contract.
begin;
select plan(7);

create temp table listed (sig text primary key, tables text not null, reason text not null check (length(reason) > 0));
insert into listed (sig, tables, reason) values
  ('me_bookings_page(uuid,timestamp with time zone,timestamp with time zone,uuid,text,timestamp with time zone,uuid)', 'desks,levels,offices,reservations,seats',
      'the bookings of the person it is given, for my_reservations_page_v1 and the certified apps; no client may call it'),
  ('me_calendar_page(uuid,timestamp with time zone,timestamp with time zone,timestamp with time zone,text,integer)', 'reservations',
   'one person''s own bookings across the businesses they belong to (#4735): their own rows, never another member''s; no client calls it, only me_calendar_v1 (the caller) and the feed (its address''s person)'),
  ('my_booking_invoice_v1(uuid)', 'reservations',
      'the invoice of a booking of the person who asks, and of no other'),
  ('use_catalogue_put_credit_use(member_credit_uses)', 'reservations',
   'writes: mirrors a carnet use into the catalogue (#4718), returns nothing, callable by the service role only'),
  ('use_catalogue_rebalance(uuid,timestamp with time zone,uuid)', 'reservations',
   'writes: spends and gives back a member-month''s passes from the catalogue (#4718), returns nothing, callable by the service role only'),
  ('analytics_seat_reopen(uuid)', 'desks,offices,seats',
   'callable by the service role only'),
  ('assert_one_place(reservations)', 'reservations',
   'the rule of a new booking: refuses or says nothing, names no booking of anybody; its trigger and the joining of two records call it'),
  ('assert_reservation_limit(uuid)', 'reservations',
   'the rule of a new booking: refuses or says nothing but the limit; its trigger and the joining of two records call it'),
  ('record_places_fit(uuid,uuid[])', 'reservations',
   'answers yes or no whether a member could hold bookings that would move to them, and takes its trial back; only the joining calls it'),
  ('reservation_agreed(uuid)', 'reservations',
   'answers yes or no whether something is agreed on a booking; only joining and separating two records call it'),
  ('assert_place_free(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid)', 'desks,offices,reservations,seats',
   'callable by the service role only'),
  ('assert_seat_not_blocked(uuid,timestamp with time zone,timestamp with time zone)', 'seats',
   'callable by the service role only'),
  ('booking_prices(uuid,timestamp with time zone,timestamp with time zone)', 'reservations',
   'the members'' billing under the finance right; a usage names what was used'),
  ('check_in_reservation(uuid)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('check_out_reservation(uuid)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('clear_sample_data(uuid,uuid)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('complete_check_out(uuid)', 'reservations',
   'callable by the service role only'),
  ('convert_to_series(uuid,text,timestamp with time zone,timestamp with time zone,timestamp with time zone)', 'reservations',
   'writes a booking: returns an id, nothing, or a refusal about the booking the caller makes'),
  ('create_invoice(uuid,uuid,text,uuid,boolean,text,boolean,text,text,text)', 'desks,levels,offices,reservations,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('create_sample_data(uuid,uuid)', 'desks,levels,offices,reservations,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('delete_plan_object(text,uuid)', 'desks,levels,offices,reservations,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the sites right'),
  ('enforce_booking_rules(uuid,timestamp with time zone,timestamp with time zone,boolean,uuid)', 'seats',
   'callable by the service role only'),
  ('ensure_usage_records(uuid,text)', 'reservations',
   'callable by the service role only'),
  ('goods_sale_country(uuid)', 'desks,levels,offices,seats',
   'callable by the service role only: the country of the site the sale place stands on'),
  ('goods_sale_postal(uuid)', 'desks,levels,offices,seats',
   'callable by the service role only: the postal code of the site the sale place stands on'),
  ('configuration_places(uuid)', 'desks,levels,offices,seats',
   'callable by the service role only: the paths of the plan a configuration names a place by'),
  ('configuration_plan_here(uuid,jsonb,jsonb)', 'desks,levels,offices,seats',
   'callable by the service role only: whether a seat of the arriving plan stands here with its station already, which it names itself'),
  ('export_floor_plan(uuid)', 'desks,levels,offices,seats',
   'callable by the service role only'),
  ('export_my_data(uuid)', 'reservations',
   'returns only the caller''s own bookings'),
  ('import_floor_plan_v2(uuid,jsonb,jsonb)', 'levels,reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the sites right'),
  ('import_floor_plan_v3(uuid,jsonb,jsonb)', 'levels,reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the sites or the configuration right'),
  ('import_floor_plan(uuid,jsonb)', 'levels,reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the sites right'),
  ('booking_floors(uuid,uuid[])', 'reservations',
   'callable by the service role only'),
  ('kpi_capacity_rooms(uuid,uuid,tstzmultirange)', 'desks,offices,reservations,seats',
   'callable by the service role only'),
  ('kpi_capacity_seats(uuid,timestamp with time zone,timestamp with time zone,uuid,tstzmultirange,tstzmultirange)', 'reservations',
   'callable by the service role only'),
  ('site_figures_v1(uuid,text,text)', 'reservations',
   'figures under their own reading rights, which name sites and no booking or room'),
  ('kpi_cost_allocation(uuid,text,text)', 'desks,levels,offices,seats',
   'figures under their own reading right, which name the rooms they are about'),
  ('kpi_resource_counts(uuid,timestamp with time zone,timestamp with time zone,uuid)', 'desks,offices,reservations,seats',
   'callable by the service role only'),
  ('kpi_sales_quality(uuid,text,text)', 'offices',
   'figures under their own reading right, which name the rooms they are about'),
  ('level_has_conflict(uuid,timestamp with time zone,timestamp with time zone)', 'desks,offices,reservations,seats',
   'callable by the service role only'),
  ('mcp_own_reservation(mcp_call_context,jsonb)', 'reservations',
   'callable by the service role only'),
  ('member_credit_uses_in_period(uuid,timestamp with time zone,timestamp with time zone)', 'reservations',
   'callable by the service role only'),
  ('member_month_units(uuid,text)', 'reservations',
   'callable by the service role only'),
  ('member_months_extra_half_days(uuid,uuid[],text[])', 'reservations',
   'callable by the service role only'),
  ('member_pause_money(uuid,date,date)', 'reservations',
   'callable by the service role only'),
  ('member_statement(uuid,text)', 'desks,levels,offices,reservations',
   'money figures of a member under the finance right; no place'),
  ('merge_floor_plan(uuid,jsonb)', 'desks,levels,offices,seats',
   'callable by the service role only'),
  ('message_ref_workspace(text,uuid)', 'desks,levels,offices,reservations,seats',
   'callable by the service role only'),
  ('my_businesses_summary_v1()', 'reservations',
   'a count of today''s bookings in each business the caller runs; no place'),
  ('place_feedback_member(uuid,text,uuid)', 'desks,levels,offices,seats',
   'callable by the service role only'),
  ('plan_media_orphans(uuid,integer)', 'levels',
   'under the sites right; returns stored file names, no place'),
  ('preview_invoices_v1(uuid,text,uuid[])', 'reservations',
   'under viewFinances or issueInvoices: whether a person has a booking near the month, only to decide whether their bill is computed; no place, no booking'),
  ('preview_my_erasure(uuid)', 'reservations',
   'counts of the caller''s own records'),
  ('lease_place_bookable(uuid,uuid)', 'desks,levels,offices,seats',
   'whether the plan lets anybody book a place a lease covers: yes or no and no place''s name; no client calls it, only the lease''s own functions'),
  ('lease_places_standing(uuid,text[],uuid[],timestamp with time zone,timestamp with time zone)', 'reservations',
   'the time and the place of the bookings on what a lease covers, without the person, for who reads or writes the lease under the finance or the lease right; no client calls it, only the lease''s own functions'),
  ('site_offices_on(uuid,uuid,date)', 'offices',
   'the ids of the offices of a site, without a name, by which the share of a site is spread; no client calls it, only the cost allocation, for who reads it under the finance and the analysis right'),
  ('floor_site_on(uuid,uuid,date)', 'levels',
   'the id and the name of the site a floor belongs to on a day; no client calls it, only the way up and the functions that place a cost or a booking'),
  ('floor_site_spans(uuid)', 'levels',
   'the sites the floors had with their days; no client calls it, only the lease''s own functions, the cost allocation and the read of the floors under the sites right'),
  ('place_path(uuid,text,uuid,date)', 'desks,levels,offices,seats',
   'the names from the site down to a place; no client calls it, only the lease''s own functions and the read of where the storage places stand, for who reads the stock under the stock rights'),
  ('lease_place_spot(uuid,text,uuid)', 'desks,levels,offices,seats',
   'the names of the places a lease covers, for who reads or writes the lease under the finance or the lease right; no client calls it, only the lease''s own functions'),
  ('purchase_place_name(purchase_lines)', 'desks,levels,offices,seats',
   'callable by the service role only'),
  ('rebalance_member_credits(uuid,timestamp with time zone,uuid)', 'reservations',
   'callable by the service role only'),
  ('reorder_levels(uuid,uuid[],uuid[])', 'levels',
   'under the sites right (the owner holds every right)'),
  ('request_reservation_deletion(uuid,text)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on (the callers own booking)'),
  ('reservation_counts_for_usage(reservations,jsonb,text)', 'reservations',
   'callable by the service role only'),
  ('reservation_request_outcome(uuid,uuid)', 'reservations',
   'the caller''s own request'),
  ('reservation_site(reservations)', 'levels',
   'callable by the service role only'),
  ('reservation_uses_seat_quota(reservations)', 'seats',
   'callable by the service role only'),
  ('reset_workspace(uuid)', 'desks,levels,offices,reservations,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('revoke_guest_pass(uuid,uuid,uuid)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('room_rental_json(room_rentals)', 'offices',
   'callable by the service role only'),
  ('room_rentals_v1(uuid)', 'levels,offices',
   'under the sites or the finance right, which read the rentals'' terms'),
  ('room_visible(uuid)', 'levels,offices',
   'the reading rule itself: whether the caller sees a room'),
  ('save_cost_allocation_rule_v1(uuid,uuid,integer,jsonb,uuid)', 'desks,levels,offices,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on'),
  ('save_room_rental_v1(uuid,uuid,uuid,date,date,text,bigint,text,text,uuid,integer,boolean,boolean)', 'levels,offices',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the right to manage the rooms'),
  ('seat_is_resource(uuid)', 'seats',
   'callable by the service role only'),
  ('set_level_kind_v1(uuid,uuid,text)', 'desks,levels,offices,reservations,seats',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on, under the right to manage the rooms'),
  ('set_level_site(uuid,uuid,date)', 'levels',
   'under the sites right'),
  ('price_rule_place_ours(uuid,text,uuid)', 'desks,levels,offices,seats',
   'callable by the service role only'),
  ('set_space_rental_fees_v1(uuid,uuid,uuid,jsonb)', 'levels,offices',
   'writes or checks: returns nothing, or a refusal about what the caller acts on, under the billing right (#4690)'),
  ('site_rental_book_v1(uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,jsonb)', 'levels',
   'writes or checks: books every floor of one building through space_rental_book_v2, returns the reservations'' ids and the total, or a refusal, under the billing right (command_actor, #4994)'),
  ('rental_charge_line(jsonb,reservation_charges)', 'reservations',
   'callable by the service role only: the invoice line of a rental, with its place and its time, for an invoice issued under the billing right'),
  ('booking_change_told(reservations,uuid,uuid[])', 'reservations',
   'callable by no client: writes into the event of a change who made it and what the booking was, returns nothing'),
  ('mcp_op_cancel_reservation(mcp_call_context,jsonb)', 'reservations',
   'callable by no client: reads the person''s own booking alone, for the invoice its rent stands on'),
  ('rental_charges_open_v1(uuid,uuid)', 'reservations',
   'the customers'' billing under the billing right: a rental to be invoiced names its place and its time'),
  ('cancel_series(uuid,timestamp with time zone)', 'reservations',
   'a write of the caller''s own series: whether what is left of it is a place rented out, which the business ends; nothing is returned'),
  ('reservation_charge_by_itself(reservation_charges)', 'reservations',
   'callable by no client: whether the booking of a charge is a place rented out, yes or no'),
  ('reservation_charge_counts(reservation_charges)', 'reservations',
   'callable by the service role only: whether the booking of a charge still counts, yes or no'),
  ('space_rental_place_held(uuid,text,uuid,tstzrange)', 'reservations',
   'checks, callable by no client: whether a place is held then, by a booking, a class or a reservation of its room, never by whom or what for; space_rental_series_preview_v1 asks it under the billing right (space_rental_gate)'),
  ('space_rental_book_v1(uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone)', 'levels,offices',
   'writes or checks: returns the rental''s id and price, or a refusal about what the caller acts on, under the billing right (#4690)'),
  ('till_terminal_kiosk_v1(uuid,text)', 'desks,offices,reservations,seats',
   'callable by the service role only, for a paired kiosk (#4761): its level''s places by name, each Free or Taken with the booking''s times and the next booking today; no member, no booking id'),
  ('till_terminal_seat_v1(uuid,text)', 'desks,offices,reservations,seats',
   'callable by the service role only, for a paired seat display: its one place''s name, Free or Taken with the booking''s times, and the next booking today; no member, no booking id'),
  ('update_reservation(uuid,timestamp with time zone,timestamp with time zone)', 'reservations',
   'writes or checks: returns an id, nothing, or a refusal about what the caller acts on (the callers own booking)'),
  ('upsert_usage_record(uuid)', 'reservations',
   'callable by the service role only'),
  ('usage_records_read_v1(uuid,text,uuid)', 'reservations',
   'the members'' billing under the finance right; a usage names what was used'),
  ('member_workspaces_without_external_level()', 'levels',
   'the caller''s own businesses that have no external level; no place'),
  ('workspace_has_external_level(uuid)', 'levels',
   'one yes or no for the business, to its members; no place'),
  ('setup_goal_place_free(uuid,integer,timestamp with time zone,timestamp with time zone)', 'desks,levels,offices,reservations,seats',
   'callable by no client: whether any place is free at a time, yes or no; no place and no booking is named'),
  ('setup_goal_place_missing(uuid)', 'desks,levels,offices,seats',
   'callable by no client: the word for what is missing before a place can be booked; no place is named'),
  ('setup_price_stored(uuid)', 'desks,levels,offices',
   'callable by the service role only: whether the business has stored a price anywhere, yes or no; no place is named'),
  ('workspace_readiness(uuid)', 'reservations,seats',
   'counts under the configuration right; no place'),
  ('linked_rentals_v1(uuid)', 'reservations',
   'the bookings a business made as a linked customer, for whoever manages its purchases: place, times and charge of its own bookings, only while the link is confirmed'),
  ('room_booked_spans(uuid,timestamp with time zone,timestamp with time zone)', 'reservations',
   'whoever manages the services: per placed class room, the times its place is booked; no member, no booking, no place (#4690)'),
  ('session_room_takers(uuid,uuid,tstzrange,uuid,uuid,tstzrange)', 'reservations',
   'callable by the service role only; what holds one class room, by its kind and its times; no member, no booking, no place');

-- a function that reads personal_export_tables (export_my_data, #4352) reads every table its rows name, by dynamic SQL
-- the text scan cannot see: those tables count as read
create function pg_temp.readers() returns table (sig text, tables text, applies boolean) language sql stable as $$
  select p.oid::regprocedure::text,
         array_to_string(array(select t from unnest(array['levels','offices','desks','seats','reservations']) t
                                where p.prosrc ~* ('\m(from|join)\s+("?public"?\s*\.\s*)?"?' || t || '"?\M')
                                   or (p.prosrc ~* '\mpersonal_export_tables\M'
                                       and t in (select e.table_name from public.personal_export_tables e)) order by t), ','),
         p.prosrc ~* '\m(room_visible|level_visible|desk_room_visible|reservation_place_visible|place_visible_to|booking_place_hidden)\s*\('
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosecdef and p.prorettype <> 'trigger'::regtype
     and (p.prosrc ~* '\m(from|join)\s+("?public"?\s*\.\s*)?"?(reservations|seats|desks|offices|levels)"?\M'
          or (p.prosrc ~* '\mpersonal_export_tables\M'
              and exists (select 1 from public.personal_export_tables e
                           where e.table_name in ('reservations','seats','desks','offices','levels'))));
$$;

select is((select coalesce(string_agg(r.sig, ', ' order by r.sig), '') from pg_temp.readers() r
            where not r.applies and r.sig not in (select sig from listed)), '',
  'every server function that reads bookings or places applies their reading rules or is listed with what it returns');
select is((select coalesce(string_agg(l.sig || ' (' || l.tables || ' / ' || coalesce(r.tables, 'gone') || ')', ', ' order by l.sig), '')
             from listed l left join pg_temp.readers() r on r.sig = l.sig
            where r.sig is null or r.tables <> l.tables), '',
  'every listed function exists and reads the tables it is listed for');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            join pg_temp.readers() r on r.sig = l.sig where r.applies), '',
  'no listed function applies the rules: it leaves the list');
select is((select string_agg(r.sig, ', ' order by r.sig) from pg_temp.readers() r where r.applies),
  'admin_create_reservation_for(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid), booking_change_grant(uuid), booking_event_visible(uuid,uuid), booking_place_hidden(uuid,uuid,uuid,uuid,uuid), calendar_items(uuid,timestamp with time zone,timestamp with time zone,text[],uuid), cancel_reservation(uuid), create_reservation(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,boolean,uuid,uuid), create_series(uuid,uuid,timestamp with time zone,timestamp with time zone,text,timestamp with time zone,uuid,uuid,uuid), desk_room_visible(uuid), kiosk_act(uuid,text,text,uuid,timestamp with time zone,timestamp with time zone,uuid), kpi_seat_capacity(uuid,timestamp with time zone,timestamp with time zone,uuid), level_visible(uuid), mcp_place_v1(uuid,members,jsonb), mcp_read_v1(uuid,members,text,jsonb), move_reservation(uuid,uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone), my_favorites(uuid), place_visible_to(uuid,uuid,uuid), public_availability_free_places(uuid,timestamp with time zone,timestamp with time zone,text,integer), rental_charges_invoiced_v1(uuid,uuid,uuid[]), reservation_place_visible(uuid,uuid,uuid,uuid,uuid,uuid,boolean), session_room_place_clashes_v1(uuid,uuid), set_seat_block(uuid,timestamp with time zone,timestamp with time zone)',
  'the readers that apply the rules');

create function public.zz_fixture_place_reader(p_ws uuid) returns bigint language sql stable as
  $f$ select count(*) from "reservations" r where r.workspace_id = p_ws $f$;
alter function public.zz_fixture_place_reader(uuid) security definer;
create function public.zz_fixture_place_ruled(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from public.offices o where o.workspace_id = p_ws and public.room_visible(o.id) $f$;
select is((select string_agg(r.sig || ':' || r.tables || ':' || r.applies, ', ' order by r.sig) from pg_temp.readers() r
            where r.sig like 'zz_fixture_place_%'),
  'zz_fixture_place_reader(uuid):reservations:false, zz_fixture_place_ruled(uuid):offices:true',
  'a reader is found whatever its name''s form and however it became definer; the rules are seen in its source');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            where l.reason like 'callable by the service role only%'
              and has_function_privilege('authenticated', l.sig::regprocedure, 'execute')), '',
  'every entry listed as callable by the service role only is not executable by a signed-in client');
-- 104: the bookings of the person who asks, and the invoice one of them stands on (#5547)
-- 102: a configuration names the charging stations of its plan that stand here already (#5862)
-- 101: goods sent abroad ask for the postal code of the place they leave from, and only server functions read it
select ok((select count(*) from listed) = 104, 'the list holds 104 reasoned exceptions');

select * from finish();
rollback;
