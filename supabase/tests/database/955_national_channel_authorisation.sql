-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Live issuing through a national channel opens with the operator's evidence, and nobody who issues is closed (1280).
--  * The state before: every country and channel the earlier rule accepted, on a test and on a production acceptance,
--    with and without a stored connection, a changed connection, and a site that issues under its own tax number. That
--    rule is kept here word for word as the oracle: whoever it lets issue still issues after the file's own update.
--  * An acceptance recorded afterwards opens nothing, over a marked row included.
--  * The evidence holds for its issuer and its connection, only the operator with a second factor records it, and it
--    ends the mark of the issuer it names.
-- Rolled back.
begin;
select plan(41);

create function pg_temp.w(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000051760' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.act(n int, p_aal text default 'aal2') returns void language sql as $$
  select set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.w(n), 'role', 'authenticated', 'aal', p_aal)::text, true) $$;

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.w(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || n || '@nca.test', '',
       now(), now(), now() from unnest(array[90, 91]) n;
-- 90 owns every business; 91 runs the installation and belongs to none of them
insert into public.platform_admins (user_id) values (pg_temp.w(91)) on conflict do nothing;

-- one business per country, environment and connection the earlier rule accepted, and three it refused
create temp table cases (n int, cc text, channel text, env text, connected boolean, what text);
insert into cases
select row_number() over (order by c.cc, e.env, k.connected)::int, c.cc, c.channel, e.env, k.connected,
       c.cc || ', ' || e.env || case when k.connected then ', connected' else ', no stored connection' end
  from (values ('IT', 'it_sdi'), ('ES', 'es_verifactu'), ('PL', 'pl_ksef'), ('RO', 'ro_efactura')) c(cc, channel)
  cross join (values ('sandbox'), ('production')) e(env)
  cross join (values (true), (false)) k(connected);
insert into cases values (17, 'IT', 'it_sdi', 'sandbox', true, 'IT, another connection since the test'),
                         (18, 'IT', 'it_sdi', 'production', true, 'IT, another connection since production'),
                         (19, 'IT', 'it_sdi', 'none', true, 'IT, nothing accepted'),
                         (20, 'IT', 'it_sdi', 'sandbox', true, 'IT, tested only after the change');
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal,vat_id)
select pg_temp.w(n), 'B' || n, cc, case cc when 'PL' then 'PLN' when 'RO' then 'RON' else 'EUR' end, 'Europe/Rome',
       pg_temp.w(90), 'dev', '{"invoicing":true}', '{}', cc || (10000000000 + n) from cases;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members(workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.w(n), pg_temp.w(90), true, true, 'active' from cases on conflict do nothing;
insert into public.einvoice_credentials (workspace_id, provider, config)
select pg_temp.w(n), channel, '{"endpoint":"https://live.example"}' from cases where connected;
-- a site of the first Italian test business issues under its own tax number
insert into public.sites (id, workspace_id, name, is_default, country_code, vat_id)
select pg_temp.w(80), pg_temp.w(n), 'House', false, 'IT', 'IT99999999999'
  from cases where cc = 'IT' and env = 'sandbox' and connected and n < 17;

create function pg_temp.accept(n int, p_env text) returns jsonb language sql as $$
  select public.record_national_channel_acceptance_v1(pg_temp.w(n), c.cc, c.channel, p_env, '{"id":"x"}', clock_timestamp())
    from cases c where c.n = accept.n $$;
do $$ begin perform pg_temp.accept(c.n, c.env) from cases c where c.env <> 'none' and c.n <> 20; end $$;
update public.einvoice_credentials set config = '{"endpoint":"https://other.example"}', updated_at = now() + interval '1 minute'
 where workspace_id in (pg_temp.w(17), pg_temp.w(18));

-- the rule as it stood
create function pg_temp.accepted_before(p_workspace_id uuid, p_country text) returns boolean language sql as $$
  select exists (select 1 from public.national_channel_acceptances a
                  where a.workspace_id = p_workspace_id
                    and a.country_code = upper(btrim(coalesce(p_country, '')))
                    and (a.environment = 'production'
                         or a.receipt ->> 'binding'
                            = public.national_channel_binding(p_workspace_id, a.channel))) $$;
create temp table rule_before as select c.*, pg_temp.accepted_before(pg_temp.w(c.n), c.cc) as issues from cases c;

-- whether the invoice check lets the business issue under these tax numbers
create function pg_temp.can_issue(n int, p_vat text default null) returns boolean language sql as $$
  select not 'seller_country_unsupported' = any (public.invoice_essentials_missing(w.id, null,
    jsonb_build_object('seller', jsonb_build_object('street', 's', 'city', 'c', 'postal_code', '00100',
                         'country', w.country_code, 'vat_regime', 'vat_registered',
                         'vat_id', coalesce(p_vat, w.vat_id), 'legal_id', coalesce(w.legal_id, '')),
                       'buyer', jsonb_build_object('name', 'Buyer', 'street', 's', 'city', 'c', 'country', w.country_code)),
    '[{"category":"S","percent":22,"gross_cents":12200,"net_cents":10000,"vat_cents":2200}]'::jsonb))
    from public.workspaces w where w.id = pg_temp.w(can_issue.n) $$;

select is((select count(*)::int from rule_before where issues), 17, 'the earlier rule let the sixteen and the changed production one issue');
select is((select count(*)::int from cases where pg_temp.can_issue(n)), 0, 'without the update nobody would issue');

-- BEGIN UPGRADE 1280_national_channel_authorisation.sql
update public.national_channel_acceptances a
   set kept_open_binding = case when a.environment = 'production' then '*'
                                else public.national_channel_binding(a.workspace_id, a.channel) end,
       kept_open_issuers = array(select i.issuer from public.national_channel_issuers(a.workspace_id) i
                                  where i.country_code = a.country_code)
 where (a.environment = 'production'
        or a.receipt ->> 'binding' = public.national_channel_binding(a.workspace_id, a.channel))
   and exists (select 1 from public.national_channel_issuers(a.workspace_id) i where i.country_code = a.country_code);
-- END UPGRADE

-- one line per case, so a closed business is named
select is(pg_temp.can_issue(b.n), b.issues, 'after the update as before: ' || b.what) from rule_before b order by b.n;
select ok(pg_temp.can_issue((select n from rule_before where cc = 'IT' and env = 'sandbox' and connected and n < 17), 'IT99999999999'),
          'the site that issued under its own tax number still does');
select ok(not pg_temp.can_issue((select n from rule_before where cc = 'IT' and env = 'sandbox' and connected and n < 17), 'IT77777777777'),
          'an issuer that did not issue then does not start on the mark');

-- afterwards an acceptance opens nothing
do $$ begin perform pg_temp.accept(20, 'sandbox'), pg_temp.accept(17, 'sandbox'), pg_temp.accept(19, 'production'); end $$;
select ok(not pg_temp.can_issue(20), 'a first test accepted afterwards opens nothing');
select ok(not pg_temp.can_issue(17), 'nor one of a business whose earlier test no longer held');
select ok(not pg_temp.can_issue(19), 'nor a production acceptance the operator did not record');
create temp table it as select n from rule_before where cc = 'IT' and env = 'sandbox' and connected and n < 17;
update public.einvoice_credentials set updated_at = now() + interval '1 minute' where workspace_id = (select pg_temp.w(n) from it);
do $$ begin perform pg_temp.accept((select n from it), 'sandbox'); end $$;
select ok(not pg_temp.can_issue((select n from it)), 'a new test over a marked row does not carry the mark to a new connection');

-- the operator, and nobody else
-- utc-date: days off the edge on purpose, so the day of the business and the UTC day give the same answer
create function pg_temp.authorise(n int, p_connection text default null, p_reference text default 'AUT-1', p_day date default current_date - 1)
returns text language plpgsql as $$
declare v_detail text; v_code text; w public.workspaces;
begin
  select * into w from public.workspaces x where x.id = pg_temp.w(authorise.n);
  perform public.instance_national_channel_authorise_v1(w.id, w.country_code, w.vat_id, coalesce(w.legal_id, ''),
    coalesce(p_connection, (select public.national_channel_connection(w.id, c.channel) from cases c where c.n = authorise.n)),
    p_reference, p_day);
  return 'recorded';
exception when sqlstate 'DKI10' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return v_detail::jsonb ->> 'reason';
when raise_exception then
  return 'refused';
end $$;
select pg_temp.act(90);
select is(pg_temp.authorise(20), 'refused', 'the business''s owner does not record the evidence');
select pg_temp.act(91, 'aal1');
select is(pg_temp.authorise(20), 'refused', 'nor the operator without the second factor');
select pg_temp.act(91);
select is(pg_temp.authorise(20, repeat('0', 64)), 'connection_changed', 'a connection other than the one shown is refused');
select is(pg_temp.authorise(20, null, ' '), 'reference', 'evidence without its reference is refused');
-- utc-date: days off the edge on purpose, so the day of the business and the UTC day give the same answer
select is(pg_temp.authorise(20, null, 'AUT-1', current_date + 3), 'day', 'nor a day to come');
select is(pg_temp.authorise((select n from rule_before where cc = 'PL' and env = 'sandbox' and not connected)), 'connection_missing',
          'nor a business without a connection');
select is(pg_temp.authorise(20), 'recorded', 'the operator records it');
select ok(pg_temp.can_issue(20) and not pg_temp.can_issue(20, 'IT77777777777'), 'it opens live issuing for that issuer only');
select ok(not has_table_privilege('authenticated', 'public.national_channel_authorisations', 'insert')
          and not has_table_privilege('authenticated', 'public.national_channel_acceptances', 'update'),
          'no client writes the evidence or a mark');

-- what each side reads
select is((select public.national_channel_states(pg_temp.w(20)) #>> '{0,state}'), 'authorised', 'the business reads that it is authorised');
select ok(exists (select 1 from jsonb_array_elements(public.instance_national_channels_v1()) e
                   where e ->> 'state' = 'kept_open' and (e ->> 'workspace_id')::uuid = pg_temp.w((select n from rule_before
                     where cc = 'RO' and env = 'sandbox' and connected))),
          'the operator reads who issues without evidence');
update public.einvoice_credentials set updated_at = now() + interval '2 minutes' where workspace_id = pg_temp.w(20);
select ok(not pg_temp.can_issue(20), 'a credential saved since closes it');
select is((select public.national_channel_states(pg_temp.w(20)) #>> '{0,state}'), 'changed', 'and the business reads why');

select * from finish();
rollback;
