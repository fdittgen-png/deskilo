-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The countries stored before the one country rule are brought to it where they can be, and what is left is counted.
--   * Sites stored with `fr`, ` DE `, `France`, `Allemagne` and `Atlantis` (values the rule refuses, written the way an
--     old row holds them: the check set aside, no trigger) read FR, DE, FR, DE after the upgrade; Atlantis stays as it
--     was, and the audit counts it once. A billing customer's `fr` becomes FR; its `zz`, a code of no list, stays.
--   * A second run changes nothing.
--   * A new write of Atlantis is refused, as an update and as a new site.
--   * An issued invoice with its legal snapshot and a sent quote's frozen revision, naming countries the way they were
--     written then, are byte-identical after the upgrade: a document is evidence of what was stated when it was made.
-- The upgrade below is the migration's own text, verbatim. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005098' || lpad(n::text, 4, '0'))::uuid;
$$;
-- every byte of the records that must not move: the invoice row, its legal snapshot, the quote's frozen revision
create function pg_temp.frozen() returns text language sql as $f$
  select coalesce(md5((select i::text from public.invoices i where i.id = pg_temp.u(401))), 'no invoice')
      || '|' || coalesce(md5((select i.legal_snapshot::text from public.invoices i where i.id = pg_temp.u(401))), 'no snapshot')
      || '|' || coalesce(md5((select r::text from public.customer_quote_revisions r where r.id = pg_temp.u(502))), 'no revision')
$f$;
-- the audit as the service role asks it
create function pg_temp.audit_rows() returns table (table_name text, column_name text, non_conforming bigint)
language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  return query select a.table_name, a.column_name, a.non_conforming from public.country_values_audit() a;
  perform set_config('request.jwt.claims', '', true);
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner5098@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Values 5098', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'dev', '{"invoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, status) values
  (pg_temp.u(203), pg_temp.u(101), 'customer'), (pg_temp.u(204), pg_temp.u(101), 'customer');

create temp table audit_before as select * from pg_temp.audit_rows();

-- rows as they were stored before the rule: its check set aside and no trigger run (so the business the system
-- columns' stamp would name is given), then the check put back as the
-- rule added it
alter table public.sites drop constraint sites_country_code_check;
alter table public.billing_parties drop constraint billing_parties_country_code_check;
set local session_replication_role = replica;
insert into public.sites (id, workspace_id, company_id, name, country_code) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(101), 'Lower', 'fr'),
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(101), 'Spaced', ' DE '),
  (pg_temp.u(603), pg_temp.u(101), pg_temp.u(101), 'Named', 'France'),
  (pg_temp.u(604), pg_temp.u(101), pg_temp.u(101), 'Named in French', 'Allemagne'),
  (pg_temp.u(605), pg_temp.u(101), pg_temp.u(101), 'Nowhere', 'Atlantis');
insert into public.billing_parties (member_id, workspace_id, company_id, company, country_code) values
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(101), 'Lower SA', 'fr'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(101), 'Unknown SA', 'zz');
set local session_replication_role = origin;
alter table public.sites add constraint sites_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
alter table public.billing_parties add constraint billing_parties_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;

-- an invoice issued before the rule, to the customer whose country was stored as `fr`: its parties name the countries
-- as they were typed, its legal snapshot too
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                             currency, member_name, workspace_name, issuer_name, signature, parties, legal_snapshot)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-5098', 'T', '[]'::jsonb, 12000, 'EUR',
        'Lower SA', 'Values 5098', 'Owner', 'sig', '{"seller": {"country": "fr"}, "buyer": {"country": " de "}}',
        '{"buyer": {"country": "fr"}, "seller": {"country": "France"}}');
-- a quote sent before the rule, its revision frozen
insert into public.customer_quotes (id, workspace_id, subject_member_id, reference, status)
values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(203), 'QUO-5098', 'sent');
insert into public.customer_quote_revisions (id, quote_id, workspace_id, revision, status, issued_on, valid_until, lines,
                                             frozen, content_digest, sent_at, sent_by_member_id)
values (pg_temp.u(502), pg_temp.u(501), pg_temp.u(101), 1, 'sent', '2026-01-10', '2026-02-10', '[]'::jsonb,
        '{"totals": {"total_cents": 100}, "buyer": {"country_code": "fr"}, "seller": {"country_code": "France"}}'::jsonb,
        'x', now(), pg_temp.u(201));
create temp table before_upgrade as
  select pg_temp.frozen() as digest,
         (select legal_snapshot::text from public.invoices where id = pg_temp.u(401)) as snapshot;

-- BEGIN UPGRADE 1246_country_values.sql
-- The code [p_value] stands for, or null when it stands for none: trimmed, an empty value stays empty; a code of the
-- postal list in either case is that code; a postal country's name in one of the five languages, read without case, is
-- its code when exactly one country carries that name.
create or replace function pg_temp.country_code_of(p_value text)
returns text language sql stable as $fn$
  with typed as (select btrim(p_value, E' \t\r\n') as v)
  select case
    when typed.v = '' then ''
    when public.country_known(upper(typed.v), 'postal') then upper(typed.v)
    else (select min(t.country)
            from public.tax_reference t
            cross join lateral jsonb_each_text(t.value -> 'names') n
           where t.domain = 'postal_country' and lower(n.value) = lower(typed.v)
          having count(distinct t.country) = 1)
  end
  from typed
$fn$;

-- Brings every stored country of [p_tables] that is outside the rule to the code it stands for, and returns how many
-- rows changed. Bounded: only a row the rule refuses is read, and only one whose value stands for a code is written,
-- so a second run changes nothing. The write goes through the tables' own triggers (the normalisation, the reference
-- check, the system columns' stamp): the code written is one of the postal list, so none of them refuses it.
create or replace function pg_temp.country_values_normalise(p_tables text[])
returns int language plpgsql as $fn$
declare
  v_table text;
  v_rows int;
  v_total int := 0;
begin
  foreach v_table in array p_tables loop
    execute format(
      'update public.%I set country_code = pg_temp.country_code_of(country_code)
        where not public.country_code_ok(country_code, true)
          and pg_temp.country_code_of(country_code) is not null', v_table);
    get diagnostics v_rows = row_count;
    v_total := v_total + v_rows;
  end loop;
  return v_total;
end;
$fn$;
-- END UPGRADE

-- ── CO-7, the stored values ──
select ok(pg_temp.country_values_normalise(array['sites', 'billing_parties']) >= 5,
  'the upgrade writes every planted value a code stands for');
select is((select country_code from public.sites where id = pg_temp.u(601)), 'FR', 'fr becomes FR');
select is((select country_code from public.sites where id = pg_temp.u(602)), 'DE', ' DE  becomes DE: trimmed');
select is((select country_code from public.sites where id = pg_temp.u(603)), 'FR', 'France becomes FR: a name in English or French');
select is((select country_code from public.sites where id = pg_temp.u(604)), 'DE', 'Allemagne becomes DE: a name in French');
select is((select country_code from public.sites where id = pg_temp.u(605)), 'Atlantis', 'Atlantis stays as it was stored');
select is((select country_code from public.billing_parties where member_id = pg_temp.u(203)), 'FR',
  'a billing customer''s fr becomes FR');
select is((select country_code from public.billing_parties where member_id = pg_temp.u(204)), 'zz',
  'a billing customer''s zz, a code of no list, stays as it was stored');
select is(pg_temp.country_values_normalise(array['sites', 'billing_parties']), 0, 'a second run changes nothing');

create temp table audit_after as select * from pg_temp.audit_rows();
select is(
  (select a.non_conforming - b.non_conforming from audit_after a join audit_before b using (table_name, column_name)
    where table_name = 'sites' and column_name = 'country_code'),
  1::bigint, 'the audit counts Atlantis once');
select is(
  (select a.non_conforming - b.non_conforming from audit_after a join audit_before b using (table_name, column_name)
    where table_name = 'billing_parties' and column_name = 'country_code'),
  1::bigint, 'and the billing customer''s zz once');

-- a new write of Atlantis is refused
select throws_ok(format('update public.sites set country_code = %L where id = %L', 'Atlantis', pg_temp.u(601)),
  'DKX08', null, 'a site is not moved to Atlantis');
select throws_ok(format('insert into public.sites (workspace_id, name, country_code) values (%L, %L, %L)',
  pg_temp.u(101), 'New', 'Atlantis'), 'DKX08', null, 'nor is a new site created there');

-- ── CO-8, what was issued or frozen ──
select is((select digest from before_upgrade) !~ 'no ', true, 'the frozen records exist before the upgrade');
select is(pg_temp.frozen(), (select digest from before_upgrade),
  'the invoice, its legal snapshot and the frozen revision are byte-identical after the upgrade');
select is((select parties #>> '{seller,country}' from public.invoices where id = pg_temp.u(401)), 'fr',
  'the issued invoice still names the seller''s country as it was written');
select is((select legal_snapshot::text from public.invoices where id = pg_temp.u(401)), (select snapshot from before_upgrade),
  'its legal snapshot is the one it was issued with');
select is((select frozen #>> '{seller,country_code}' from public.customer_quote_revisions where id = pg_temp.u(502)), 'France',
  'and the frozen revision names its own');

select * from finish();
rollback;
