-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4540 -- the upgrade of 0999 (#4514) over a business in the shape before it: the reasons of cash in and out of a till drawer
-- were the words of the setting `counter.cash_reasons`, separated by commas, and the business had no reason records. The words
-- typed hold the odd ones: one word twice ('Tips', ' tips '), empty and blank places between commas, a built-in code in another
-- case ('Expense'), words no built-in reason matches ('Bank deposit', 'Café'), one with no letter a code is made of ('€€€'),
-- #4554 one longer than 60 characters and two alike in their first 36 (the setting's 200 characters in all).
-- A second business never set the words and starts from the built-in ones. The blocks between the UPGRADE markers are 0999's own
-- text (test/lint/master_upgrade_fixtures_test.dart holds them verbatim); the assertions read that every word typed is a reason
-- of its business, named as typed, serving the drawer's two kinds, the twice-typed word once, and the setting gone. Rolled back.
begin;
select plan(11);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004540' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.reasons(p_ws int) returns text language sql stable as $f$
  select string_agg(code || case when builtin then '' else '=' || name end, ',' order by sort_order, code)
    from public.counter_cash_reasons where workspace_id = pg_temp.u(p_ws)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'upgrade4540b@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(111), 'Upgrade 4540 till A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"counterTillSessions": true}'),
  (pg_temp.u(112), 'Upgrade 4540 till B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"counterTillSessions": true}');

-- ── the shape before 0999: the words of a setting, no reason records ──
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('counter.cash_reasons', 'text', '"change,expense,other"'::jsonb, null, 200, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'till sessions (#4367)', 'The reasons a person may give for money paid into or out of the drawer, separated by commas (for example change, expense, other).')
on conflict (key) do nothing;
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(111), 'counter.cash_reasons', to_jsonb('change, Tips,, tips ,Bank deposit,   ,Expense,€€€,Café,Float topped up from the safe after the early bank run: today,Cash paid to suppliers at back door: eggs,Cash paid to suppliers at back door: milk'::text));
delete from public.counter_cash_reasons where workspace_id in (pg_temp.u(111), pg_temp.u(112));
create temp table typed as
  select btrim(w) as word from unnest(string_to_array('change, Tips,, tips ,Bank deposit,   ,Expense,€€€,Café,Float topped up from the safe after the early bank run: today,Cash paid to suppliers at back door: eggs,Cash paid to suppliers at back door: milk', ',')) w where btrim(w) <> '';

-- BEGIN UPGRADE 0999_counter_cash_reasons.sql
-- The built-in reasons, as a business starts with them.
create or replace function public.counter_cash_reasons_builtin()
returns table (code text, processes text[], sort_order integer) language sql immutable set search_path = '' as $fn$
  values ('change', array['paid_in', 'paid_out'], 10),
         ('expense', array['paid_out'], 20),
         ('counting_error', array['count_difference'], 30),
         ('other', array['paid_in', 'paid_out', 'count_difference'], 40)
$fn$;
revoke execute on function public.counter_cash_reasons_builtin() from public, anon, authenticated;

-- A business's reasons: the built-in ones it lacks, then every word of its old setting that is none of them, kept whole
-- (up to the setting's 200 characters); a word typed twice is one reason, and words alike at the start get codes of their own.
create or replace function public.counter_cash_reasons_seed(p_workspace_id uuid, p_words text)
returns void language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_word text;
  v_slug text;
  v_base text;
  v_code text;
  v_n integer;
  v_position integer := 100;
begin
  insert into public.counter_cash_reasons (workspace_id, code, builtin, processes, sort_order)
  select p_workspace_id, b.code, true, b.processes, b.sort_order from public.counter_cash_reasons_builtin() b
  on conflict (workspace_id, code) do nothing;
  foreach v_word in array coalesce(string_to_array(p_words, ','), '{}') loop
    v_word := btrim(v_word);
    continue when v_word = '';
    v_slug := coalesce(nullif(btrim(regexp_replace(lower(v_word), '[^a-z0-9]+', '_', 'g'), '_'), ''), 'reason_' || v_position);
    -- a built-in code typed in any case is that reason; a word typed twice is the reason it already is
    continue when exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id
                            and ((r.builtin and r.code = v_slug) or lower(r.name) = lower(v_word)));
    v_base := rtrim(left(v_slug, 36), '_');
    v_code := v_base;
    v_n := 1;
    while exists (select 1 from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and r.code = v_code) loop
      v_n := v_n + 1;
      v_code := v_base || '_' || v_n;
    end loop;
    insert into public.counter_cash_reasons (workspace_id, code, builtin, name, processes, sort_order)
    values (p_workspace_id, v_code, false, v_word, array['paid_in', 'paid_out'], v_position);
    v_position := v_position + 10;
  end loop;
end;
$fn$;
revoke execute on function public.counter_cash_reasons_seed(uuid, text) from public, anon, authenticated;

-- Every business, now: its setting's words (or the built-in ones), then the setting removed.
do $migration$
declare
  w record;
begin
  for w in select id from public.workspaces loop
    perform public.counter_cash_reasons_seed(w.id, public.setting_value(w.id, 'counter.cash_reasons') #>> '{}');
  end loop;
end
$migration$;
-- END UPGRADE
-- BEGIN UPGRADE 0999_counter_cash_reasons.sql
delete from public.setting_values where key = 'counter.cash_reasons';
delete from public.setting_definitions where key = 'counter.cash_reasons';
-- END UPGRADE

-- ── nothing typed is lost ──
select is((select count(*) from typed t
            where not exists (select 1 from public.counter_cash_reasons r
                               where r.workspace_id = pg_temp.u(111)
                                 and ((r.builtin and r.code = lower(t.word)) or lower(r.name) = lower(t.word))))::int, 0,
  'every word typed is a reason of the business, by its built-in code or by its name');
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and not builtin
            and not exists (select 1 from typed t where t.word = name))::int, 0,
  'and each reason of the business''s own carries a name exactly as it was typed');

-- ── the odd ones ──
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and lower(name) = 'tips')::int, 1,
  'a word typed twice is one reason');
select is((select name from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and code = 'tips'), 'Tips',
  'named as it was first typed');
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and not builtin and lower(name) = 'expense')::int, 0,
  'a built-in code typed in another case is the built-in reason, not a second one');
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and name = '€€€' and code ~ '^[a-z0-9_]{1,40}$')::int, 1,
  'a word with no letter of a code is still a reason, under a code of its own');
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111) and not builtin
            and processes <> array['paid_in', 'paid_out'])::int, 0,
  'the business''s own reasons serve money paid in and paid out, as the words did');
select is((select count(*) from public.counter_cash_reasons where workspace_id = pg_temp.u(111)
            and name = 'Float topped up from the safe after the early bank run: today')::int, 1,
  '#4554 a word longer than 60 characters is a reason, kept whole');
select is((select string_agg(code, ',' order by code) from public.counter_cash_reasons where workspace_id = pg_temp.u(111)
            and name like 'Cash paid to suppliers at back door: %'),
  'cash_paid_to_suppliers_at_back_door,cash_paid_to_suppliers_at_back_door_2',
  '#4554 two words alike in their first 36 characters are two reasons, each under a code of its own');
select is(pg_temp.reasons(112), 'change,expense,counting_error,other',
  'a business that never typed the words starts from the built-in reasons');
select is((select count(*) from public.setting_definitions where key = 'counter.cash_reasons')::int
          + (select count(*) from public.setting_values where key = 'counter.cash_reasons')::int, 0,
  'the setting is gone: its words are reasons now');

select * from finish();
rollback;
