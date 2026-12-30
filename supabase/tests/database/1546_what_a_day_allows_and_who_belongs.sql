-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1546: what a function decides or shows by the day, one test for each kind of consequence: a right and its last day, how long something is
-- kept or valid, who belongs, the day of an answer and of a mail, the end of a setting; and that a real business reads nothing of a
-- business that had a chosen date. Business 1 stands on 10 February 2031, 2 is a test in real time, 3 is real. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15461000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
declare v text; begin execute p_sql into v; return v; exception when others then return 'ERR ' || sqlstate || ' ' || sqlerrm; end $f$;
create function pg_temp.day(p timestamptz) returns text language sql stable as $f$ select to_char(p at time zone 'Europe/Paris', 'YYYY-MM-DD') $f$;
-- some rows are put in alone, without the rules that made them; their two evidence columns are filled all the same
do $d$ declare t regclass; begin
  for t in select g.tgrelid from pg_trigger g where g.tgname = 'zz_system_columns_stamp' and g.tgrelid::regclass::text ~ '^(public\.)?(sessions|session_(bookings|practitioners|practitioner_engagements|practitioner_engagement_suppliers)|workspace_whatsapp_groups|workspace_whatsapp_group_marks|suppliers|session_leaders|party_links|invoice_email_sends|organisations)$'
  loop execute format('alter table %s enable always trigger zz_system_columns_stamp', t); end loop;
end $d$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days-1@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + w), 'Synthetic ' || w, case w when 3 then 'prod' else 'dev' end, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
  '{"systemDate": true, "services": true, "sessions": true, "moneyTab": true, "invoicing": true, "purchases": true, "purchaseOrders": true, "salesOrders": true, "interWorkspaceOrders": true, "partyLinks": true, "billingCustomers": true, "suppliers": true}'
from generate_series(1, 3) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(210 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 3) w;
insert into public.members (id, workspace_id, status) select pg_temp.u(220 + w), pg_temp.u(100 + w), 'customer' from generate_series(1, 3) w;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), '2031-02-10 10:00+01', '2031-02-10 10:00+01', pg_temp.u(1));
select set_config('deskilo.clock', '', true);

-- ── a right and its last day ──
create temp table asked as select w, pg_temp.try(format('select public.record_rights_request(%L, %L, ''access'', '''', ''2031-02-10 09:00+01'')', pg_temp.u(100 + w), pg_temp.u(210 + w))) as said from generate_series(1, 2) w;
select is((select said::jsonb ->> 'due_on' from asked where w = 1 and said like '{%'), '2031-03-10', 'a request about somebody''s data that came this morning is taken on the chosen day, and is due a month later');
select matches((select said from asked where w = 2), '^ERR ', 'in real time the same moment lies ahead and is refused');
create temp table mine as select w, pg_temp.try(format('select public.submit_rights_request(%L, ''access'', '''', %L)', pg_temp.u(100 + w), pg_temp.u(700 + w))) as said from generate_series(1, 2) w;
select is((select pg_temp.day((said::jsonb ->> 'received_at')::timestamptz) || ' ' || (said::jsonb ->> 'due_on') from mine where w = 1), '2031-02-10 2031-03-10', 'one that a person makes themselves is not overdue the moment it comes');
select is((select (said::jsonb ->> 'received_at')::timestamptz from mine where w = 2), now(), 'and is real where no date was chosen');

-- ── how long something is kept, and how long a check is good ──
select is((select string_agg(pg_temp.try(format('select public.retention_assess(%L, null, ''{invoice}'', ''2024-03-01'') ->> ''disposition'' = ''retain''', pg_temp.u(100 + w))), ' ' order by w) from generate_series(1, 2) w),
  'false true', 'an invoice of March 2024 need not be kept any more on the chosen day, and still is in real time');
insert into public.retention_holds (workspace_id, doc_class, reason, placed_by) select pg_temp.u(100 + w), 'invoice', 'Synthetic', pg_temp.u(1) from generate_series(1, 2) w;
select is((select string_agg(pg_temp.day(placed_at), ' ' order by workspace_id) from public.retention_holds where workspace_id in (pg_temp.u(101), pg_temp.u(102))), '2031-02-10 ' || pg_temp.day(now()), 'a hold is placed on the day of its business');
select public.record_workspace_export(pg_temp.u(100 + w), repeat('a', 64), 1) from generate_series(1, 2) w;
create temp view recent as select w, (select bool_or(e.value::text like '%"recent_export"%') from jsonb_array_elements(public.workspace_readiness(pg_temp.u(100 + w))) e) as is_recent from generate_series(1, 2) w;
select is((select string_agg(is_recent::text, ' ' order by w) from recent), 'true true', 'an export of today is recent');
select set_config('request.jwt.claims', '', true);
select public.record_vies_check(pg_temp.u(220 + w), 'FR40303265045', 'valid', 'synthetic', '') from generate_series(1, 2) w;
select is((select string_agg(pg_temp.day(vies_checked_at), ' ' order by workspace_id) from public.members where id in (pg_temp.u(221), pg_temp.u(222))), '2031-02-10 ' || pg_temp.day(now()), 'a VAT number is checked on the day of the business');
select is((select string_agg(public.member_vies_verified(pg_temp.u(220 + w), 'FR40303265045')::text, ' ' order by w) from generate_series(1, 2) w), 'true true', 'and is good from then on');
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
update public.workspace_clocks set chosen_at = '2033-02-10 10:00+01', stands_at = '2033-02-10 10:00+01' where workspace_id = pg_temp.u(101);
select set_config('deskilo.clock', '', true);
select is((select string_agg(public.member_vies_verified(pg_temp.u(220 + w), 'FR40303265045')::text, ' ' order by w) from generate_series(1, 2) w), 'false true', 'two years on the check is too old, for the other business it is of today');
select is((select string_agg(is_recent::text, ' ' order by w) from recent), 'false true', 'and so is the export');
update public.workspace_clocks set chosen_at = '2031-02-10 10:00+01', stands_at = '2031-02-10 10:00+01' where workspace_id = pg_temp.u(101);
select set_config('deskilo.clock', '', true);

-- ── the end of a setting ──
create temp table one_setting as select d.key, d.default_value from public.setting_definitions d where 'workspace' = any (d.scopes) and public.configuration_setting_travels(d.key) and d.type = 'int' order by d.key limit 1;
select public.store_setting(pg_temp.u(100 + w), s.key, s.default_value, '', pg_temp.u(1)) from one_setting s, generate_series(1, 2) w;
create temp table closed as select w, pg_temp.try(format('select public.configuration_settings_import(%L, ''{}'', ''[]'', ''mirror'')', pg_temp.u(100 + w))) as said from generate_series(1, 2) w;
select is((select string_agg(pg_temp.day(v.valid_to), ' ' order by v.workspace_id) from public.setting_values v, one_setting s where v.key = s.key and v.workspace_id in (pg_temp.u(101), pg_temp.u(102))),
  '2031-02-10 ' || pg_temp.day(now()), 'a setting that a taken-over configuration closes ends on the day of the business, not before it began');

-- ── who belongs to the group of a class ──
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
select pg_temp.u(300 + w * 10 + k), pg_temp.u(100 + w), 'Class ' || k, 1500, 60, 'class', 12, 'on_site' from generate_series(1, 2) w, generate_series(1, 3) k;
set local session_replication_role = replica;
insert into public.session_practitioners (id, workspace_id, display_name) select pg_temp.u(900 + w), pg_temp.u(100 + w), 'Synthetic' from generate_series(1, 2) w;
-- of each business: class 1 is in two days, 2 was two days ago, 3 was a month ago
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, occupied, capacity, origin, state)
select pg_temp.u(400 + w * 10 + k), pg_temp.u(100 + w), pg_temp.u(300 + w * 10 + k), pg_temp.u(900 + w), d.at, d.at + interval '1 hour', tstzrange(d.at, d.at + interval '1 hour'), 12, 'single', 'scheduled'
  from generate_series(1, 2) w, generate_series(1, 3) k, lateral (select case w when 1 then '2031-02-10 09:00+01'::timestamptz else now() end + (array[2, -2, -30])[k] * interval '1 day' as at) d;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) select pg_temp.u(500 + w * 10 + k), pg_temp.u(100 + w), pg_temp.u(400 + w * 10 + k), pg_temp.u(210 + w), 'booked' from generate_series(1, 2) w, generate_series(1, 3) k;
insert into public.workspace_whatsapp_groups (id, workspace_id, name, audience, service_id) select pg_temp.u(600 + w * 10 + k), pg_temp.u(100 + w), 'Class ' || k, 'class', pg_temp.u(300 + w * 10 + k) from generate_series(1, 2) w, generate_series(1, 3) k;
insert into public.workspace_whatsapp_group_marks (workspace_id, group_id, member_id, joined_at) select pg_temp.u(100 + w), pg_temp.u(600 + w * 10 + k), pg_temp.u(210 + w), now() from generate_series(1, 2) w, generate_series(1, 3) k;
set local session_replication_role = origin;
select is((select string_agg(public.whatsapp_group_is_for(g, m)::text, ' ' order by g.name) from public.workspace_whatsapp_groups g join public.members m on m.id = pg_temp.u(210 + w) where g.workspace_id = pg_temp.u(100 + w)),
  'true false false', 'the group of a class is for whoever has a place ahead, business ' || w) from generate_series(1, 2) w;
select is((select string_agg(g.name, ', ' order by g.name) from public.whatsapp_group_to_take_out(pg_temp.u(100 + w)) k join public.workspace_whatsapp_groups g on g.id = k.group_id),
  'Class 3', 'and is left two weeks after the last class, business ' || w) from generate_series(1, 2) w;

-- ── the day of an answer between two businesses, and of a mail ──
set local session_replication_role = replica;
insert into public.suppliers (id, workspace_id, supplier_number, name) select pg_temp.u(450 + w), pg_temp.u(100 + w), '1', 'Mats' from generate_series(1, 2) w;
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_at, decided_at)
values (pg_temp.u(801), pg_temp.u(101), 'supplier', pg_temp.u(451), pg_temp.u(102), 'confirmed', gen_random_uuid(), now(), now()), (pg_temp.u(802), pg_temp.u(102), 'supplier', pg_temp.u(452), pg_temp.u(101), 'confirmed', gen_random_uuid(), now(), now());
insert into public.invoice_email_sends (id, workspace_id, invoice_id, kind, state, recipient, language, actor_member_id)
select pg_temp.u(850 + w), pg_temp.u(100 + w), pg_temp.u(860 + w), 'first', 'pending', 'synthetic@example.test', 'en', pg_temp.u(210 + w) from generate_series(1, 2) w;
set local session_replication_role = origin;
select is((select string_agg(coalesce(pg_temp.day((x.j::jsonb ->> 'auto_accept_since')::timestamptz), x.j), ' ' order by w) from generate_series(1, 2) w, lateral (select pg_temp.try(format('select public.set_counterpart_auto_v1(%L, %L, true, %L)', pg_temp.u(100 + w), pg_temp.u(800 + w), gen_random_uuid())) j) x),
  '2031-02-10 ' || pg_temp.day(now()), 'taking over by itself is on since the day of the business that switched it on, also when the other stands on another day');
select set_config('request.jwt.claims', '', true);
set local session_replication_role = replica; -- there is no invoice behind the mail
select public.finish_invoice_email(pg_temp.u(850 + w), 'accepted', 'synthetic', '') from generate_series(1, 2) w;
set local session_replication_role = origin;
select is((select string_agg(pg_temp.day(finished_at), ' ' order by workspace_id) from public.invoice_email_sends where id in (pg_temp.u(851), pg_temp.u(852))), '2031-02-10 ' || pg_temp.day(now()), 'an invoice went out by e-mail on the day of its business');
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);

-- ── a real business reads nothing of a business that had a chosen date ──
set local session_replication_role = replica;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) select pg_temp.u(910 + w), pg_temp.u(100 + w), pg_temp.u(900 + w), 'contractor', '2026-01-01' from generate_series(1, 2) w;
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) select pg_temp.u(910 + w), pg_temp.u(100 + w), pg_temp.u(450 + w) from generate_series(1, 2) w;
insert into public.party_links (id, workspace_id, subject_kind, practitioner_id, supplier_id, target_workspace_id, state, request_id, requested_at, decided_at, hours_shared_at, hours_shared_from)
select pg_temp.u(920 + w * 2 + k), pg_temp.u(100 + w), case k when 0 then 'teacher' else 'supplier' end, case k when 0 then pg_temp.u(900 + w) end, case k when 1 then pg_temp.u(450 + w) end, pg_temp.u(103), 'confirmed', gen_random_uuid(), now(), now(),
  case k when 0 then now() end, case k when 0 then date '2026-01-01' end from generate_series(1, 2) w, generate_series(0, 1) k;
insert into public.session_leaders (workspace_id, session_id, practitioner_id, engagement_id, role, position)
select pg_temp.u(100 + w), pg_temp.u(400 + w * 10 + 2), pg_temp.u(900 + w), pg_temp.u(910 + w), 'teacher', 1 from generate_series(1, 2) w;
update public.sessions set state = 'completed' from generate_series(1, 2) w where id = pg_temp.u(400 + w * 10 + 2);
insert into public.organisations (id, name, head_workspace_id) values (pg_temp.u(950), 'Synthetic', pg_temp.u(103));
update public.workspaces set organisation_id = pg_temp.u(950) where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
set local session_replication_role = origin;
create temp table hours as select w, public.party_link_hours_v1(pg_temp.u(103), pg_temp.u(100 + w), d.day - 10, d.day) -> 0 as j from generate_series(1, 2) w, lateral (select public.workspace_today(pg_temp.u(100 + w)) as day) d;
select is((select string_agg(jsonb_array_length(j -> 'classes') || coalesce(' ' || (j ->> 'missing'), ''), ', ' order by w) from hours), '0 chosen_date, 1', 'the hours of a teacher on a chosen date do not reach a real business, those of another test business do');
select is((select string_agg(coalesce((select l.value ->> 'hours_missing' from jsonb_array_elements(public.party_links_v1(pg_temp.u(100 + w), 'teacher')) l), 'nothing'), ', ' order by w) from generate_series(1, 2) w), 'chosen_date, nothing', 'and the business that shares them is told why');
select is((select string_agg(h.value ->> 'name', ', ' order by h.value ->> 'name' collate "C") from jsonb_array_elements(public.organisation_overview_v1(pg_temp.u(950), to_char(now(), 'YYYY-MM'), to_char(now(), 'YYYY-MM')) -> 'houses') h), 'Synthetic 2, Synthetic 3', 'the overview of a real organisation leaves the business with a chosen date out');
select is((select count(*)::int from public.tax_reference t where t.domain in ('eu_member', 'retention', 'vat_id_pattern') and (t.valid_to is not null and t.valid_to > '2020-02-01' or t.valid_from > '2026-12-01')), 0,
  'the tables of a country that are read without a business have one version for every day a test can stand on; with a second one their functions need the day handed in');
select * from finish();
rollback;
