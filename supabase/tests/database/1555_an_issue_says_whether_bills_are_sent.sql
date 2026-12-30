-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The check before an invoice is issued says whether the business has a platform that sends its bills: yes or no, in both
-- of its answers, and nothing else about it. Whoever issues hears it without the right to the platform; whoever may not
-- issue hears nothing. Rolled back.
begin;
select plan(12);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001555' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'sending1555' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, street, city, postal_code, role_permissions)
values (pg_temp.u(101), 'Paris 1555', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'not_subject', '{"invoicing": true}',
        '1 rue de la Paix', 'Paris', '75002', '{"admin": ["viewFinances", "issueInvoices"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', now()),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', now()),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', now());
-- one customer who can be billed, and one with no address
insert into public.members (id, workspace_id, managed_name, status, subscription_pct, overage_policy, joined_at)
values (pg_temp.u(301), pg_temp.u(101), 'Client', 'active', 100, 'blocked', '2026-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Nowhere', 'active', 100, 'blocked', '2026-01-01');
insert into public.managed_identities (workspace_id, member_id, identity)
values (pg_temp.u(101), pg_temp.u(301),
        public.managed_identity_clean('{"first_name": "Ada", "last_name": "Client", "street": "2 rue du Bac", "city": "Paris", "postal_code": "75007"}'));
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (pg_temp.u(101), 0, 100, 3500, 1000);

-- Runs one call as the person p_who and answers its result, or the code of its refusal.
create function pg_temp.as_person(p_who int, p_sql text) returns text language plpgsql as $f$
declare v_out text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v_out;
  execute 'reset role';
  return v_out;
exception when others then
  execute 'reset role';
  return sqlstate;
end $f$;
-- The check of the September bill of the customer p_customer, asked by p_who.
create function pg_temp.checked(p_who int, p_customer int) returns text language sql as $$
  select pg_temp.as_person(p_who, format('select public.invoice_issue_draft(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_customer), '2026-09'))
$$;

select is(pg_temp.as_person(2, format('select public.has_permission(%1$L, %2$L) and not public.has_permission(%1$L, %3$L)',
    pg_temp.u(101), 'issueInvoices', 'manageIntegrations')), 'true',
  'the second person issues invoices and may not set up the platform');

select is(pg_temp.checked(2, 301)::jsonb -> 'missing', '[]'::jsonb, 'a bill that can be issued');
select is(pg_temp.checked(2, 301)::jsonb -> 'sending_in_use', 'false'::jsonb, 'with no platform stored its check says no');
select isnt(pg_temp.checked(2, 302)::jsonb -> 'missing', '[]'::jsonb, 'a bill with an essential missing');
select is(pg_temp.checked(2, 302)::jsonb -> 'sending_in_use', 'false'::jsonb, 'and its check says no too');

insert into public.einvoice_credentials (workspace_id, provider, config)
values (pg_temp.u(101), 'generic', '{"endpoint": "https://platform.example.test/in", "auth_value": "vault"}');
select is(pg_temp.checked(2, 301)::jsonb -> 'sending_in_use', 'true'::jsonb, 'with a platform stored the check says yes');
select is(pg_temp.checked(2, 302)::jsonb -> 'sending_in_use', 'true'::jsonb, 'also where an essential is missing');
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(pg_temp.checked(2, 301)::jsonb) k),
  'missing,parties,sending_in_use', 'it says nothing else about the platform');
select ok(pg_temp.checked(2, 301) !~ 'platform\.example|auth_value|generic', 'neither its name, its address nor its access');
select is(pg_temp.as_person(2, format('select public.einvoice_status(%L)::text', pg_temp.u(101))), 'DKN01',
  'the platform itself stays closed to who may not set it up');
select is(pg_temp.checked(3, 301), 'DKN01', 'who may not issue invoices is refused, and hears nothing of the platform');

delete from public.einvoice_credentials where workspace_id = pg_temp.u(101);
select is(pg_temp.checked(2, 301)::jsonb -> 'sending_in_use', 'false'::jsonb, 'once the platform is taken away the check says no again');

select * from finish();
rollback;
