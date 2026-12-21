-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The country rule holds new writes; what was issued or frozen before it stays byte for byte as it was.
--   * An issued invoice with its legal snapshot, and a sent quote's frozen revision, each naming its countries the way
--     they were written then (a lower-case seller country, a buyer country with spaces), are read whole before and
--     after the business, its customer and its owner write their countries through the rule.
--   * None of them is rewritten: a document is evidence of what was stated when it was made.
-- Rolled back.
begin;
select plan(7);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005097' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]; the SQLSTATE of its refusal, or 'written' when it was not refused
create function pg_temp.door(n int, p_sql text) returns text language plpgsql as $f$
declare v text := 'written';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
  exception when others then
    v := sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- every byte of the records that must not move: the invoice row, its legal snapshot, the quote's frozen revision
create function pg_temp.frozen() returns text language sql as $f$
  select md5((select i::text from public.invoices i where i.id = pg_temp.u(401)))
      || '|' || md5((select i.legal_snapshot::text from public.invoices i where i.id = pg_temp.u(401)))
      || '|' || md5((select r::text from public.customer_quote_revisions r where r.id = pg_temp.u(502)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'frozen5096@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Frozen 5096', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'dev', '{"invoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, status) values (pg_temp.u(203), pg_temp.u(101), 'customer');
insert into public.billing_parties (member_id, workspace_id, company, country_code) values (pg_temp.u(203), pg_temp.u(101), 'Client SA', 'DE');

-- an invoice issued before the rule: its parties name the countries as they were typed
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                             currency, member_name, workspace_name, issuer_name, signature, parties)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-5096', 'T', '[]'::jsonb, 12000, 'EUR',
        'Client SA', 'Frozen 5096', 'Owner', 'sig', '{"seller": {"country": "fr"}, "buyer": {"country": " de "}}');
-- a quote sent before the rule, its revision frozen
insert into public.customer_quotes (id, workspace_id, subject_member_id, reference, status)
values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(203), 'QUO-5096', 'sent');
insert into public.customer_quote_revisions (id, quote_id, workspace_id, revision, status, issued_on, valid_until, lines,
                                             frozen, content_digest, sent_at, sent_by_member_id)
values (pg_temp.u(502), pg_temp.u(501), pg_temp.u(101), 1, 'sent', '2026-01-10', '2026-02-10', '[]'::jsonb,
        '{"totals": {"total_cents": 100}, "buyer": {"country_code": "fr"}, "seller": {"country_code": "France"}}'::jsonb,
        'x', now(), pg_temp.u(201));

create temp table before_rule as select pg_temp.frozen() as digest;

-- the business, its customer and its owner write their countries through the rule
select is(pg_temp.door(1, format('select public.save_workspace_settings(%L, null, %L::jsonb)', pg_temp.u(101), '{"country_code": "fr"}')),
  'written', 'the business saves its country in lower case');
select is(pg_temp.door(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb)', pg_temp.u(101), pg_temp.u(203),
  '{"company": "Client SA", "country_code": " it "}')), 'written', 'its customer moves to Italy');
select is(pg_temp.door(1, 'update public.profiles set country_code = ''be'' where id = auth.uid()'), 'written',
  'its owner states Belgium');
select is((select country_code from public.billing_parties where member_id = pg_temp.u(203)), 'IT',
  'the customer''s country is stored by the rule');

select is(pg_temp.frozen(), (select digest from before_rule), 'the invoice, its legal snapshot and the frozen revision are byte-identical');
select is((select parties #>> '{seller,country}' from public.invoices where id = pg_temp.u(401)), 'fr',
  'the issued invoice still names the seller''s country as it was written');
select is((select frozen #>> '{seller,country_code}' from public.customer_quote_revisions where id = pg_temp.u(502)), 'France',
  'and the frozen revision its own');

select * from finish();
rollback;
