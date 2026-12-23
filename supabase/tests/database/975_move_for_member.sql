-- SPDX-License-Identifier: AGPL-3.0-or-later
-- (1327) who runs the desk moves a booking of somebody else and gives it new times: the booking keeps its id and its holder
-- is told once, by name of who did it, with the place and the times before. A person without the right, the desk of another
-- business and a booking that does not exist all read DKK29. A rental (DKK46), a started booking (DKK43) and one that waits
-- for a decision (DKK44) keep their place; a place hidden from the holder is unknown; the holder's quota counts. The same
-- request sent twice moves once. The assistant keeps to the person's own bookings, and names the invoice before it cancels
-- a booking whose rent stands on one. rental_charges_invoiced_v1 answers for the bookings it is asked about. Rolled back.
-- utc-date: the hours are UTC hours 9 to 18 of a day three days ahead; the workspace is in Paris (UTC+1 or +2), so
-- each window lies inside one Paris day whatever the season, and every hour of every day is open.
begin;
create function public.test_google_identity() returns trigger language plpgsql as $g$
begin
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
  values (gen_random_uuid(), 'google-' || new.id, new.id,
          jsonb_build_object('sub', 'google-' || new.id), 'google', now(), now());
  return new;
end
$g$;
create trigger zz_test_google_identity after insert on auth.users
  for each row execute function public.test_google_identity();
select plan(44);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000005465' || p)::uuid $$;
create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.ws')::uuid $$;
create function pg_temp.at(p_hours numeric) returns timestamptz language sql as $$
  select date_trunc('day', now() + interval '3 days') + make_interval(secs => p_hours * 3600) $$;
create function pg_temp.act_as(p_user text, p_client text default null) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', pg_temp.u(p_user), 'role', 'authenticated', 'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')),
    'aal', 'aal2', 'client_id', p_client))::text, true);
  execute 'set local role authenticated';
end $$;
-- 'moved', or the refusal's code and words: [p_user] moves booking [p_res] to seat [p_seat], to the hours when given
create function pg_temp.moves(p_user text, p_res text, p_seat text, p_from numeric default null, p_to numeric default null,
                              p_req text default null) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(p_user);
  begin
    perform public.move_reservation(pg_temp.u(p_res), coalesce(pg_temp.u(p_req), gen_random_uuid()),
      p_seat_id => pg_temp.u(p_seat),
      p_starts_at => case when p_from is null then null else pg_temp.at(p_from) end,
      p_ends_at => case when p_to is null then null else pg_temp.at(p_to) end);
    v := 'moved';
  exception when others then v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return v;
end $$;
-- 'changed', or the refusal's code and words: [p_user] gives booking [p_res] the hours
create function pg_temp.times(p_user text, p_res text, p_from numeric, p_to numeric) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(p_user);
  begin
    perform public.update_reservation(pg_temp.u(p_res), pg_temp.at(p_from), pg_temp.at(p_to));
    v := 'changed';
  exception when others then v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return v;
end $$;
-- where booking [p_res] stands: its seat, its hours and its status
create function pg_temp.state(p_res text) returns text language sql as $$
  select coalesce(right(r.seat_id::text, 2), '-') || ' ' || (extract(epoch from r.starts_at - pg_temp.at(0)) / 3600)::int || '-'
         || (extract(epoch from r.ends_at - pg_temp.at(0)) / 3600)::int || ' ' || r.status
    from public.reservations r where r.id = pg_temp.u(p_res) $$;
-- what the holder of booking [p_res] was told of changes: who did it, then the seat and the hours before
create function pg_temp.told(p_res text) returns text language sql as $$
  select coalesce(string_agg(right(e.actor_member_id::text, 2) || ' tells ' || right(e.subject_member_id::text, 2) || ' was '
           || coalesce(right(e.payload -> 'moved_from' ->> 'seat_id', 2), '-') || ' '
           || (extract(epoch from (e.payload -> 'moved_from' ->> 'starts_at')::timestamptz - pg_temp.at(0)) / 3600)::int || '-'
           || (extract(epoch from (e.payload -> 'moved_from' ->> 'ends_at')::timestamptz - pg_temp.at(0)) / 3600)::int,
           ', ' order by e.payload ->> 'starts_at', e.payload -> 'moved_from' ->> 'starts_at'), 'nothing')
    from public.events e
   where e.reservation_id = pg_temp.u(p_res) and e.type = 'reservation' and e.action = 'modified' $$;
-- the assistant of [p_user] runs [p_op]
create function pg_temp.asks(p_user text, p_op text, p_args jsonb) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(p_user, 'claude-test');
  v := public.mcp_execute_v1(current_setting('t.i')::uuid, pg_temp.ws(), p_op, p_args, gen_random_uuid());
  reset role;
  return v;
end $$;
-- the invoices [p_user] reads for the bookings [p_res], each with the amount they may read
create function pg_temp.on_invoice(p_user text, p_res text[]) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(p_user);
  begin
    select coalesce(string_agg((x ->> 'invoice_number') || ' ' || coalesce(x ->> 'amount_cents', 'no amount'), ', '), 'none')
      into v from jsonb_array_elements(public.rental_charges_invoiced_v1(pg_temp.ws(), null,
        (select array_agg(pg_temp.u(r)) from unnest(p_res) r)) -> 'charges') x;
  exception when others then v := sqlstate;
  end;
  reset role;
  return v;
end $$;
-- the refusal of the desk's move of booking 41 to the [p_kind] [p_id] for no time at all, which the rules of time refuse
create function pg_temp.moves_onto(p_kind text, p_id text) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as('a4');
  begin
    execute format('select public.move_reservation(%L, gen_random_uuid(), p_%s_id => %L, p_starts_at => %L, p_ends_at => %L)',
                   pg_temp.u('41'), p_kind, pg_temp.u(p_id), pg_temp.at(9), pg_temp.at(9));
    v := 'moved';
  exception when others then v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return v;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('t.i', public.installation_id()::text, true);
-- a1 the owner; a2 Ines, whose bookings are changed; a3 a member without the right; a4 the desk; a5 the owner of another
-- business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@desk-moves.test', '', now(), now(), now() from unnest(array['a1', 'a2', 'a3', 'a4', 'a5']) s;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
do $$ begin
  perform pg_temp.act_as('a1');
  perform public.finalize_identity_binding();
  perform set_config('t.ws', public.create_workspace('Desk moves', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, true);
  perform pg_temp.act_as('a5');
  perform public.create_workspace('Elsewhere', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null);
  perform pg_temp.act_as('a4');
  perform public.finalize_identity_binding();
  reset role;
end $$;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb) || '{"mcpAccess": true, "placeBooking": true, "spaceRental": true}',
       booking_rules = booking_rules ||
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}'
 where id = pg_temp.ws();
insert into public.members (id, workspace_id, user_id, status, is_admin) values
  (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), 'active', false),
  (pg_temp.u('b3'), pg_temp.ws(), pg_temp.u('a3'), 'active', false),
  (pg_temp.u('b4'), pg_temp.ws(), pg_temp.u('a4'), 'active', true),
  (pg_temp.u('b7'), pg_temp.ws(), null, 'active', false);
insert into public.levels (id, workspace_id, name) values (pg_temp.u('11'), pg_temp.ws(), 'L1');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.ws(), pg_temp.u('11'), 'O1', 0, 0, 10, 10),
  (pg_temp.u('18'), pg_temp.ws(), pg_temp.u('11'), 'O2', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.ws(), pg_temp.u('12'), 1, 1, 6, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u('14'), pg_temp.ws(), pg_temp.u('13'), 1, 1),
  (pg_temp.u('15'), pg_temp.ws(), pg_temp.u('13'), 2, 1),
  (pg_temp.u('16'), pg_temp.ws(), pg_temp.u('13'), 3, 1);
do $$ begin
  perform pg_temp.act_as('a1');
  perform public.set_space_rental_fees_v1(pg_temp.ws(), pg_temp.u('18'), null, '[{"unit":"hour","fee_cents":2400}]');
  reset role;
end $$;

-- a3 holds S2 from 11 to 12. Ines: 41 on S1 from 11 to 12 (the one the desk changes); 42 on S1, reserved, started an hour
-- ago; 44 on S1 from 15 to 16, with a decision pending on it. 46 on S3 is of a person without an account
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status) values
  (pg_temp.u('31'), pg_temp.ws(), pg_temp.u('b3'), pg_temp.u('15'), pg_temp.at(11), pg_temp.at(12), 'reserved'),
  (pg_temp.u('41'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('14'), pg_temp.at(11), pg_temp.at(12), 'reserved'),
  (pg_temp.u('42'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('14'), now() - interval '1 hour', now() + interval '1 hour',
   'reserved'),
  (pg_temp.u('44'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('14'), pg_temp.at(15), pg_temp.at(16), 'reserved'),
  (pg_temp.u('46'), pg_temp.ws(), pg_temp.u('b7'), pg_temp.u('16'), pg_temp.at(11), pg_temp.at(12), 'reserved');
-- the office O2 rented out: 45 to Ines, 47 to the desk's own person, whose rent stands on an invoice
insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, rented, rental_unit) values
  (pg_temp.u('45'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('18'), pg_temp.at(13), pg_temp.at(14), 'reserved', true, 'hour'),
  (pg_temp.u('47'), pg_temp.ws(), pg_temp.u('b4'), pg_temp.u('18'), pg_temp.at(15), pg_temp.at(16), 'reserved', true, 'hour');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature)
select pg_temp.u(i.id), pg_temp.ws(), c.member_id, pg_temp.u('b4'), i.number, 'Rent',
       jsonb_build_array(jsonb_build_object('commercial', jsonb_build_object('line_id', 'l1', 'reservation_charge_id', c.id,
         'amounts', jsonb_build_object('gross_minor', 2400)))),
       2400, 'EUR', 'A', 'Desk moves', 'Desk', 'sig'
  from (values ('51', '45', 'F-2026-0011'), ('52', '47', 'F-2026-0012')) i(id, res, number)
  join public.reservation_charges c on c.reservation_id = pg_temp.u(i.res);
update public.reservation_charges c set invoice_id = i.id
  from public.invoices i where i.lines @> jsonb_build_array(jsonb_build_object('commercial', jsonb_build_object('reservation_charge_id', c.id)));
update public.events set status = 'pending' where reservation_id = pg_temp.u('44') and action = 'created';

-- the desk's own person has an assistant, which may change and cancel bookings
do $$ begin
  perform public.operator_grant_database_admin(pg_temp.u('a1'));
  perform pg_temp.act_as('a1');
  perform public.decide_mcp_eligibility(pg_temp.u('a4'), pg_temp.u('c4'), true);
  perform public.save_mcp_policy(pg_temp.ws(), 0, gen_random_uuid(), true, array['update_reservation', 'cancel_reservation'], 'own');
  reset role;
end $$;
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id = pg_temp.u('a4') and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations)
select c.id, pg_temp.ws(), array['update_reservation', 'cancel_reservation']
  from public.mcp_connections c where c.local_user_id = pg_temp.u('a4');

-- ── nobody without the right ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.moves('a3', '41', '16', 13, 14), 'DKK29 not your reservation', 'a member without the right moves nobody''s booking');
select is(pg_temp.times('a3', '41', 13, 14), 'DKK29 not your reservation', 'nor gives it new times');
select is(pg_temp.moves('a5', '41', '16', 13, 14), 'DKK29 not your reservation', 'the owner of another business moves nothing here');
select is(pg_temp.times('a5', '41', 13, 14), 'DKK29 not your reservation', 'nor gives it new times');
select is(pg_temp.moves('a4', '99', '16'), 'DKK29 not your reservation', 'a booking that does not exist reads the same');
select is(pg_temp.told('41'), 'nothing', 'and nobody was told anything');

-- ── the desk moves it ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.moves('a4', '41', '15'), 'DKK26 the place is already reserved in that period', 'a taken place is taken for the desk too');
select is(pg_temp.moves('a4', '41', '16', 13, 14, 'd1'), 'moved', 'the desk moves the booking of Ines, who has no right to book');
select is(pg_temp.state('41'), '16 13-14 reserved', 'the same booking stands at the new place and time');
select is(pg_temp.told('41'), 'b4 tells b2 was 14 11-12', 'Ines is told once, by whom, with the place and the time before');
select is(pg_temp.moves('a4', '41', '16', 13, 14, 'd1'), 'moved', 'the same request sent again is answered');
select is(pg_temp.told('41'), 'b4 tells b2 was 14 11-12', 'and moves and tells nothing twice');
select is(pg_temp.moves('a4', '46', '14'), 'moved', 'a booking of a person without an account moves by its place alone');
select is(pg_temp.told('46'), 'b4 tells b7 was 16 11-12', 'and leaves one line that names the desk');

-- ── the desk gives it new times ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.times('a4', '41', 9, 10), 'changed', 'the desk gives the booking new times');
select is(pg_temp.state('41'), '16 9-10 reserved', 'the same booking stands at the new times');
select is(pg_temp.told('41'), 'b4 tells b2 was 16 13-14, b4 tells b2 was 14 11-12', 'and Ines is told of it once more');
select is(pg_temp.times('a4', '41', 9, 10), 'changed', 'the same times again are accepted');
select is(pg_temp.told('41'), 'b4 tells b2 was 16 13-14, b4 tells b2 was 14 11-12', 'and tell nobody anything');

-- ── what stays as it is ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.moves('a4', '45', '14') || ', ' || pg_temp.times('a4', '45', 16, 17),
  'DKK46 a rented booking keeps its place, DKK46 a rented booking keeps its place', 'the desk changes no rental');
select is(pg_temp.moves('a4', '42', '16'), 'DKK43 a booking that has started keeps its place', 'a started booking is not moved');
select is(pg_temp.moves('a4', '44', '16'), 'DKK44 a booking awaiting a decision keeps its place', 'nor one that waits for a decision');
update public.members set status = 'paused' where id = pg_temp.u('b2');
select is(pg_temp.moves('a4', '41', '14') || ', ' || pg_temp.times('a4', '41', 9, 11),
  'DKK27 not an active member, DKK27 not an active member', 'a person who is not active gets no other place and no more time');
update public.members set status = 'active' where id = pg_temp.u('b2');

select is(pg_temp.times('a4', '44', 15, 17), 'DKK44 a booking awaiting a decision keeps its place and times',
  'the desk gives one that waits for a decision no new times');
select is(pg_temp.times('a2', '44', 15, 17), 'DKK44 a booking awaiting a decision keeps its place and times',
  'nor does its holder');
insert into public.reservations (id, workspace_id, member_id, level_id, starts_at, ends_at, status) values
  (pg_temp.u('48'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('11'), pg_temp.at(18), pg_temp.at(21), 'reserved');
update public.workspaces set feature_flags = feature_flags || '{"levelBooking": true, "adminLevelAssign": false}' where id = pg_temp.ws();
select is(pg_temp.times('a4', '48', 18, 22), 'DKK35 admins may not assign level reservations here',
  'the times of a whole level pass the gate its place passes');


-- ── a whole space whose bookings need an approval ───────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"adminLevelAssign": true}' where id = pg_temp.ws();
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.ws(), 'space_reservation')
on conflict do nothing;
insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, checked_in_at) values
  (pg_temp.u('49'), pg_temp.ws(), pg_temp.u('b3'), pg_temp.u('18'), now() - interval '1 hour', now() + interval '1 hour',
   'checked_in', now());
select is(pg_temp.times('a2', '48', 18, 22) || ', ' || pg_temp.times('a4', '48', 17, 21),
  'DKK45 a whole space that needs an approval does not grow, DKK45 a whole space that needs an approval does not grow',
  'neither its holder nor the desk makes it longer');
select is(pg_temp.times('a3', '49', 20, 21), 'DKK45 a whole space that needs an approval does not grow', 'nor one that runs');
select is(pg_temp.times('a2', '48', 18, 20), 'changed', 'its holder makes it shorter');
select is(pg_temp.times('a4', '48', 19, 20), 'changed', 'and so does the desk');
select is(pg_temp.state('48'), '- 19-20 reserved', 'inside the time it had');
select is(pg_temp.times('a4', '41', 9, 11), 'changed', 'a single seat gets more time as before');
select is(pg_temp.times('a4', '41', 9, 10), 'changed', 'and less');

-- ── a place the desk may not see ────────────────────────────────────────────────────────────────────────────────────
-- the desk holds no right over the sites; Ines is the audience of the room in the other building, the desk is not
update public.workspaces set role_permissions = coalesce(role_permissions, '{}') || '{"admin": ["manageReservations"]}'
 where id = pg_temp.ws();
insert into public.levels (id, workspace_id, name, kind) values (pg_temp.u('21'), pg_temp.ws(), 'Annex', 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('22'), pg_temp.ws(), pg_temp.u('21'), 'A1', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('23'), pg_temp.ws(), pg_temp.u('22'), 1, 1, 6, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u('24'), pg_temp.ws(), pg_temp.u('23'), 1, 1);
insert into public.suppliers (id, workspace_id, name, supplier_number) values (pg_temp.u('25'), pg_temp.ws(), 'Annex owner', 'S-5465');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status)
values (pg_temp.u('26'), pg_temp.ws(), pg_temp.u('22'), pg_temp.u('25'), '2026-01-01', 'EUR', 'active');
insert into public.room_rental_audience (workspace_id, rental_id, member_id)
values (pg_temp.ws(), pg_temp.u('26'), pg_temp.u('b2'));
select is(pg_temp.moves_onto('seat', '24') || ', ' || pg_temp.moves_onto('seat', '99'),
  'DKK41 unknown seat, DKK41 unknown seat', 'a seat hidden from the desk reads as one that does not exist');
select is((select string_agg(distinct pg_temp.moves_onto(k.kind, k.id), ', ')
             from (values ('desk', '23'), ('office', '22'), ('level', '21'), ('desk', '99'), ('office', '99'), ('level', '99')) k(kind, id)),
  'DKK22 place not bookable as a whole', 'so do a desk, an office and a level, before any rule of time');
select matches(pg_temp.moves_onto('seat', '16'), '^DKK09 ', 'a seat the desk sees meets the rules of time');

-- ── the assistant ───────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.asks('a4', 'update_reservation', jsonb_build_object('reservation_id', pg_temp.u('41'),
    'starts_at', pg_temp.at(11), 'ends_at', pg_temp.at(12))) ->> 'status', 'not_found',
  'the assistant of a person with the right does not find somebody else''s booking');
select is(pg_temp.state('41'), '16 9-10 reserved', 'and changes nothing');
do $$ begin perform set_config('t.first', pg_temp.asks('a4', 'cancel_reservation',
  jsonb_build_object('reservation_id', pg_temp.u('47')))::text, true); end $$;
select ok(current_setting('t.first')::jsonb ->> 'status' = 'conflict'
    and current_setting('t.first')::jsonb -> 'data' ->> 'reason' like '%stands on invoice F-2026-0012,%',
  'the assistant names the invoice the rent stands on');
select is(pg_temp.state('47'), '- 15-16 reserved', 'before anything is cancelled');
select is(pg_temp.asks('a4', 'cancel_reservation', jsonb_build_object('reservation_id', pg_temp.u('47'),
    'expected_state', current_setting('t.first')::jsonb -> 'data' ->> 'state_digest')) ->> 'status', 'completed',
  'and cancels once the person still wants it');

-- ── the invoice of the bookings asked about ─────────────────────────────────────────────────────────────────────────
select is(pg_temp.on_invoice('a1', array['45']) || ' / ' || pg_temp.on_invoice('a1', array['41', '46']),
  'F-2026-0011 2400 / none', 'the invoice of the named bookings and of no other');
select is(pg_temp.on_invoice('a2', array['45', '47']), 'F-2026-0011 2400', 'a person reads the invoice of their own booking');
select is(pg_temp.on_invoice('a3', array['45', '47']), 'none', 'and of nobody else''s');

select * from finish();
rollback;
