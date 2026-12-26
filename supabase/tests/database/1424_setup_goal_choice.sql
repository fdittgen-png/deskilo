-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The owner says what the business does first: the choice counts while its function is on, the kind only suggests, and a
-- quote and an hour of work are goals like the others. After each "ready" the action itself is done. Rolled back.
begin;
select plan(61);

create temp table held (name text primary key, value text);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001423' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.g(p_name text) returns text language sql as $$ select value from held where name = p_name $$;
create function pg_temp.keep(p_name text, p_value text) returns text language sql as $$
  insert into held values (p_name, p_value) on conflict (name) do update set value = excluded.value returning value $$;
-- the person [p_who] runs [p_sql]: its answer, or the code and the words of its refusal
create function pg_temp.says(p_who int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', 'refused', sqlstate, sqlerrm, nullif(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- what the owner reads about the goal [p_goal] of [p_place]: the state, the missing piece and its step
create function pg_temp.can(p_place text, p_goal text) returns text language sql as $f$
  select pg_temp.says(1, format($q$select concat_ws(' ', a ->> 'state', a ->> 'missing', a ->> 'step')
    from public.setup_goal_ready_v1(%L, %L) a$q$, pg_temp.g(p_place), p_goal)) $f$;
create function pg_temp.person(p_place text, p_name text) returns text language sql as $f$
  select pg_temp.keep(p_name, pg_temp.says(1, format('select public.create_managed_member(%L, %L, ''{}'', 100)::text', pg_temp.g(p_place),
    jsonb_build_object('first_name', p_name, 'last_name', 'Client', 'street', '2 rue du Test', 'city', 'Paris', 'postal_code', '75002', 'country_code', 'FR')))) $f$;
-- the business becomes one of the kind [p_kind], with that kind's functions and the ones of the two new goals
create function pg_temp.becomes(p_place text, p_kind text) returns text language plpgsql as $f$
declare k public.business_kinds;
begin
  select * into k from public.business_kinds where code = p_kind;
  k.feature_profile := k.feature_profile || '{"membersDirectory": true, "managedProfiles": true, "invoicing": true, "standaloneInvoicing": true,
    "customerQuotes": true, "projectTime": true, "billingCustomers": true}';
  return pg_temp.says(1, format('select public.apply_business_kind_v1(%L, %L, %L, '''', %L, %L, %L)::text', pg_temp.g(p_place), gen_random_uuid(), p_kind,
    k.profile_version, k.profile_digest, k.feature_profile));
end
$f$;
-- the owner's choice, written the way every setting is
create function pg_temp.chooses(p_who int, p_goal text) returns text language sql as $f$
  select pg_temp.says(p_who, format('select public.set_setting(%L, ''business.first_goal'', %L::jsonb, null) ->> ''status''', pg_temp.g('work'), to_jsonb(p_goal))) $f$;
-- the owner's choice, made in the guide itself
create function pg_temp.picks(p_who int, p_goal text) returns text language sql as $f$
  select pg_temp.says(p_who, format('select public.setup_goal_choose_v1(%L, %L) ->> ''status''', pg_temp.g('work'), p_goal)) $f$;
-- how often a setting of the business was written, as the audit has it
create function pg_temp.written() returns bigint language sql as $f$
  select count(*) from public.database_authority_audit a where a.action = 'setting_set' and a.actor = 'member:' || pg_temp.u(1)
     and a.detail ->> 'key' = 'business.first_goal' and a.detail ->> 'workspace_id' = pg_temp.g('work') $f$;
create function pg_temp.first() returns jsonb language sql as $f$
  select pg_temp.says(1, format('select (public.workspace_setup_status(%L) -> ''first_goal'')::text', pg_temp.g('work')))::jsonb $f$;
-- the goal that counts and whether the owner chose it
create function pg_temp.goal() returns text language sql as $f$
  select concat_ws(' ', coalesce(f ->> 'goal', 'no goal'), f ->> 'chosen') from pg_temp.first() f $f$;
-- a function of the business, on or off
create function pg_temp.turns(p_feature text, p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb) || jsonb_build_object(p_feature, p_on) where id = pg_temp.g('work')::uuid $f$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Europe/Paris')::date $$;
create function pg_temp.project(op text, more jsonb) returns text language sql as $f$
  select pg_temp.says(1, format('select public.project_work_v1(%L, %L, %L)::text', pg_temp.g('work'), op, more)) $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'choice' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
do $d$ begin
  perform pg_temp.keep('work', pg_temp.says(1, format('select public.create_workspace_once(%L, ''Choice'', ''FR'', ''EUR'', ''Europe/Paris'')::text', gen_random_uuid())));
  perform pg_temp.keep('kind', pg_temp.becomes('work', 'freelancer'));
end $d$;

-- ── the choice ──────────────────────────────────────────────────────────────────────────────────────────
select doesnt_match(pg_temp.g('kind'), 'refused', 'a freelancer');
select is(pg_temp.goal(), 'invoice false', 'nobody chose: the kind suggests the invoice');
select is(pg_temp.first() -> 'choices' -> 0 || (pg_temp.first() -> 'choices' -> 1) || (pg_temp.first() -> 'choices' -> 2), '["invoice", "quote", "time"]'::jsonb,
  'the goals of the kind stand first, in their order');
select is(pg_temp.chooses(1, 'quote'), 'saved', 'the owner chooses the quote');
select is(pg_temp.goal(), 'quote true', 'the quote counts');
select is(pg_temp.first() -> 'steps', '["legal_identity"]'::jsonb, 'with its step');
do $d$ begin perform pg_temp.keep('kind', pg_temp.becomes('work', 'salon')); end $d$;
select doesnt_match(pg_temp.g('kind'), 'refused', 'the business becomes a salon');
select is(pg_temp.goal(), 'quote true', 'the goal the owner chose counts, and stays after another kind is chosen');
select ok((pg_temp.first() -> 'choices') ->> 0 = 'appointment' and pg_temp.first() -> 'choices' ? 'quote',
  'the salon''s own goals come first now, and the quote is still among them: ' || (pg_temp.first() ->> 'choices'));
do $d$ begin perform pg_temp.keep('kind', pg_temp.becomes('work', 'freelancer')); perform pg_temp.turns('customerQuotes', false); end $d$;
select is(pg_temp.goal(), 'invoice false', 'its function is off: the suggestion counts');
select ok(not pg_temp.first() -> 'choices' ? 'quote', 'and the quote is nothing to choose');
select is(public.setting_value(pg_temp.g('work')::uuid, 'business.first_goal'), '"quote"'::jsonb, 'the choice stays stored');
select ok(not public.feature_effective(pg_temp.g('work')::uuid, 'customerQuotes'), 'and switches nothing on');
do $d$ begin perform pg_temp.turns('customerQuotes', true); end $d$;
select is(pg_temp.goal(), 'quote true', 'its function is on again: the choice counts again');
select is(pg_temp.chooses(1, 'none'), 'saved', 'the owner wants no goal');
select is(pg_temp.goal(), 'no goal true', 'the guide names none');
select is(pg_temp.first() -> 'can', 'null'::jsonb, 'nothing is checked');
select is(pg_temp.first() -> 'next', 'null'::jsonb, 'and none comes next');
select ok(jsonb_array_length(pg_temp.first() -> 'choices') >= 3, 'and there is still something to choose from');
select matches(pg_temp.chooses(1, 'fly'), 'refused', 'a code that does not exist is not stored');
update public.setting_values set value = '"fly"' where workspace_id = pg_temp.g('work')::uuid and key = 'business.first_goal' and valid_to is null;
select is(pg_temp.goal(), 'invoice false', 'one that stands there all the same counts as no choice');
select is(pg_temp.chooses(1, ''), 'saved', 'the choice is taken back');
select is(pg_temp.goal(), 'invoice false', 'and the kind suggests again');

-- ── chosen in the guide, which asks no function of the settings editor ──────────────────────────────────
do $d$ begin perform pg_temp.turns('configurableSettings', false); perform pg_temp.keep('writes', pg_temp.written()::text); end $d$;
select is(pg_temp.picks(1, 'quote') || ', ' || pg_temp.goal(), 'saved, quote true', 'with the settings editor off the owner still chooses the first goal');
select is(pg_temp.written() - pg_temp.g('writes')::bigint, 1::bigint, 'the audit has the same line as for every other setting');
select is(pg_temp.picks(1, 'quote'), 'unchanged', 'the same choice again changes nothing');
select is(pg_temp.written() - pg_temp.g('writes')::bigint, 1::bigint, 'and is no second line');
select is(pg_temp.picks(1, 'fly'), 'refused DKX11 this goal does not exist {"goal": "fly", "problem": "goal"}', 'a goal that does not exist is refused by its code');
select matches(pg_temp.picks(1, null), 'refused DKX11', 'and so is no answer at all');
do $d$ begin perform pg_temp.turns('projectTime', false); end $d$;
select is(pg_temp.picks(1, 'time'), 'refused DKX11 the function of this goal is off {"goal": "time", "problem": "goal_off"}', 'and one whose function is off');
do $d$ begin perform pg_temp.turns('projectTime', true); end $d$;
select is(pg_temp.goal(), 'quote true', 'a refusal keeps the choice');
select is(pg_temp.picks(1, 'none') || ', ' || pg_temp.goal(), 'saved, no goal true', 'no goal is a choice too');
select is(pg_temp.picks(1, '') || ', ' || pg_temp.goal(), 'saved, invoice false', 'and so is the suggestion');
do $d$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2', 'client_id', 'assistant')::text, true); end $d$;
select throws_ok(format('select public.setup_goal_choose_v1(%L, ''quote'')', pg_temp.g('work')), 'DKN01', null, 'an assistant chooses nothing');
do $d$ begin perform set_config('request.jwt.claims', '', true); perform pg_temp.turns('configurableSettings', true); end $d$;

-- ── a quote ─────────────────────────────────────────────────────────────────────────────────────────────
do $d$ begin perform pg_temp.chooses(1, 'quote'); end $d$;
select is(pg_temp.can('work', 'quote'), 'missing no_identity legal_identity', 'a quote needs the seller''s address and number');
update public.workspaces set street = '1 rue du Test', city = 'Paris', postal_code = '75001', legal_id = '30326504500017', vat_id = 'FR40303265045'
 where id = pg_temp.g('work')::uuid;
select is(pg_temp.can('work', 'quote'), 'missing no_vat legal_identity', 'and the answer about VAT, without which it is not sent');
update public.workspaces set vat_regime = 'not_subject', vat_regime_confirmed_at = now() where id = pg_temp.g('work')::uuid;
select is(pg_temp.can('work', 'quote'), 'missing no_customer', 'and somebody to send it to');
do $d$ begin perform pg_temp.keep('buyer', pg_temp.says(1, format('select public.billing_customer_create_v1(%L, %L)::text', pg_temp.g('work'),
  '{"first_name": "Ada", "last_name": "Client", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}'::jsonb))); end $d$;
select is(pg_temp.can('work', 'quote'), 'ready', 'a customer: ready');
do $d$ begin perform pg_temp.keep('quote', pg_temp.says(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, %L, '''', '''', ''Work'', %L) ->> ''quote_id''',
    pg_temp.g('work'), pg_temp.g('buyer'), pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1',
      'unit_price', '60', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "H87"}'::jsonb))))); end $d$;
select is(pg_temp.first() -> 'reached', 'false'::jsonb, 'a draft is no quote that was sent');
select matches(pg_temp.says(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.g('work'), pg_temp.g('quote'),
  (select draft_version from public.customer_quote_revisions where quote_id::text = pg_temp.g('quote')))), '^\{.*reference', 'after ready the quote is sent');
select is((pg_temp.first() ->> 'reached') || ' ' || (pg_temp.first() -> 'can'), 'true null', 'and the goal has happened');
with b as (insert into public.sample_data_batches (workspace_id, request_id) values (pg_temp.g('work')::uuid, gen_random_uuid()) returning id)
insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
select b.id, pg_temp.g('work')::uuid, 'members', pg_temp.g('buyer')::uuid from b;
select is(pg_temp.first() -> 'reached', 'false'::jsonb, 'a quote to a sample customer is none');
delete from public.sample_data_records where record_id = pg_temp.g('buyer')::uuid;

-- ── the goal after the one that has happened ────────────────────────────────────────────────────────────
do $d$ begin perform pg_temp.chooses(1, 'quote'); end $d$;
select is(pg_temp.first() ->> 'next', 'invoice', 'the quote is sent: the first goal of the kind comes next');
do $d$ declare d jsonb; begin
  d := pg_temp.says(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.g('work'), pg_temp.g('buyer'),
    pg_temp.today(), pg_temp.today() + 30, jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1',
      'unit_price', '60', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "H87"}'::jsonb))))::jsonb;
  perform pg_temp.keep('invoice', pg_temp.says(1, format('select public.issue_standalone_invoice_v1(%L, %L, %L, %L) ->> ''invoice_id''',
    pg_temp.g('work'), d ->> 'draft_id', d ->> 'revision', gen_random_uuid())));
end $d$;
select ok(exists (select 1 from public.invoices i where i.id::text = pg_temp.g('invoice')), 'an invoice is issued: ' || pg_temp.g('invoice'));
select is(pg_temp.first() ->> 'next', 'time', 'a goal that has happened is passed over');
do $d$ begin perform pg_temp.turns('projectTime', false); end $d$;
select ok(coalesce(pg_temp.first() ->> 'next', '') <> 'time', 'and so is one whose function is off');
do $d$ begin perform pg_temp.turns('projectTime', true); end $d$;

-- ── an hour of work ─────────────────────────────────────────────────────────────────────────────────────
do $d$ begin perform pg_temp.chooses(1, 'time'); end $d$;
select is(pg_temp.goal() || ' ' || (pg_temp.first() -> 'steps'), 'time true []', 'time has no step of the guide');
select is(pg_temp.can('work', 'time'), 'missing no_project', 'no project yet');
select is(pg_temp.first() -> 'next', 'null'::jsonb, 'before it has happened nothing comes next');
select matches(pg_temp.project('create', jsonb_build_object('id', pg_temp.u(41), 'title', 'Website', 'category', 'Web', 'customer', pg_temp.g('buyer'),
  'starts', pg_temp.today() + 7)), '^\{', 'a project that begins next week');
select is(pg_temp.can('work', 'time'), 'missing no_open_project', 'no project is open today');
update public.freelance_projects set starts = pg_temp.today() - 7, closed_on = pg_temp.today() where id = pg_temp.u(41);
select is(pg_temp.can('work', 'time'), 'missing no_open_project', 'a closed one is not open either');
select matches(pg_temp.project('add', jsonb_build_object('id', pg_temp.u(42), 'project', pg_temp.u(41), 'kind', 'Time', 'label', 'Work', 'day', pg_temp.today() - 1,
  'minutes', 60, 'sell', 80)), 'refused DKG11 .*closed', 'as the record itself says');
update public.freelance_projects set closed_on = null where id = pg_temp.u(41);
select is(pg_temp.can('work', 'time'), 'ready', 'an open project: ready');
select is(pg_temp.first() -> 'reached', 'false'::jsonb, 'nothing is recorded yet');
select is(pg_temp.project('add', jsonb_build_object('id', pg_temp.u(43), 'project', pg_temp.u(41), 'kind', 'Time', 'label', 'Work', 'day', pg_temp.today() - 1,
  'at_time', (pg_temp.today() - 1 + time '10:00') at time zone 'Europe/Paris', 'minutes', 60, 'sell', 80)), '{}', 'after ready the time is recorded');
select is((pg_temp.first() ->> 'reached') || ' ' || (pg_temp.first() -> 'can'), 'true null', 'and the goal has happened');

-- ── a member without the right ──────────────────────────────────────────────────────────────────────────
insert into public.members (workspace_id, user_id, status) values (pg_temp.g('work')::uuid, pg_temp.u(2), 'active');
select matches(pg_temp.chooses(2, 'quote'), 'refused .*not allowed', 'who does not configure the business chooses nothing');
select matches(pg_temp.picks(2, 'quote'), 'refused DKN01', 'not in the guide either');
select is(pg_temp.goal(), 'time true', 'and nothing changed');
select matches(pg_temp.says(2, format('select public.setup_goal_ready_v1(%L, ''time'')::text', pg_temp.g('work'))), 'refused DKN01',
  'who does not configure the business reads nothing of it');

select * from finish();
rollback;
