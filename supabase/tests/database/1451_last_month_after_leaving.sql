-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1451: the last month of somebody who left is invoiced, once.
--  * by hand, by the run, and a wrong one is replaced; a month that began after the last day is refused, plan and use;
--  * whether somebody was there in a month, for somebody who came back or left twice, who erased the membership, who only asked;
--  * the lines of the last month are the same before and after the leaving: share, agreed price, pause;
--  * what the run cannot issue is kept with its reason and shown, also for a case nobody thought of;
--  * the bills of a month name who left and still owes it, beside the members and with the part that may be invoiced;
--  * an invoice makes no customer, opens no access and reads nothing that was erased. Rolled back.
begin;
select plan(66);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005658' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'last-month-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 40) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Last month ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000',
       'vat_registered', 'FR123456789', 'REG-FR', now(), '{"subscription_advance_days": 0, "usage_auto": true, "usage_when_zero": true}',
       '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true, "standaloneInvoicing": true,
         "services": true, "invoiceCreditNotes": true, "priceNegotiations": true, "billingCustomers": true}'
  from generate_series(1, 3) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 3) n on conflict do nothing;
delete from public.fee_bands where workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
select pg_temp.u(100 + n), b.a, b.z, b.fee, 1000 from generate_series(1, 3) n, (values (0, 50, 2500), (50, 100, 4000)) b(a, z, fee);
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR',
       street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 40) n);
-- the first day of the month p_months from this one, and that month in words
create function pg_temp.first(p_months int default 0) returns date language sql as $f$
  select (date_trunc('month', public.workspace_today(pg_temp.u(101))) + make_interval(months => p_months))::date $f$;
create function pg_temp.month(p_months int) returns text language sql as $f$ select to_char(pg_temp.first(p_months), 'YYYY-MM') $f$;
create function pg_temp.join_(p_ws int, p_member int, p_user int, p_joined timestamptz default now() - interval '2 years')
returns void language sql as $f$
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at,
                              customer_capacity)
  values (pg_temp.u(p_member), pg_temp.u(p_ws), pg_temp.u(p_user), p_user = 1, p_user = 1, 'active', 100, 'blocked', p_joined,
          case when p_user = 1 then null else 'business' end)
$f$;
-- a change of status recorded for p_on, and the status it leaves
create function pg_temp.applied(p_member int, p_on date, p_from text, p_to text) returns void language plpgsql as $f$
begin
  perform set_config('deskilo.term_change_applying', 'on', true);
  perform set_config('deskilo.member_return', pg_temp.u(p_member)::text, true);
  insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, applied_on, state, source)
  select m.workspace_id, m.id, 'status', p_from, p_to, p_on, p_on, 'applied', 'immediate' from public.members m where m.id = pg_temp.u(p_member);
  update public.members set status = p_to where id = pg_temp.u(p_member);
  perform set_config('deskilo.term_change_applying', '', true);
  perform set_config('deskilo.member_return', '', true);
end $f$;
-- 15.00 of use in the month p_months from this one
create function pg_temp.used(p_member int, p_months int) returns void language sql as $f$
  insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
  select m.workspace_id, m.id, 'charge', 'service', 'Synthetic use', 1500, pg_temp.month(p_months), 20 from public.members m where m.id = pg_temp.u(p_member)
$f$;
-- by hand, by whoever issues invoices: what became of it
create function pg_temp.issue(p_member int, p_months int, p_kind text) returns text language plpgsql as $f$
declare
  a text;
begin
  select pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L, null, false, %L)', m.workspace_id, m.id,
                                  pg_temp.month(p_months), p_kind)) into a from public.members m where m.id = pg_temp.u(p_member);
  if a like 'ERR%' then return a; end if;
  return (select i.total_cents from public.invoices i where i.id::text = a);
end $f$;
-- the invoices of a person that stand: month from this one, kind, total
create function pg_temp.invoices(p_member int) returns text language sql as $f$
  select coalesce(string_agg(i.kind || ' ' || case i.period when pg_temp.month(-1) then 'last' when pg_temp.month(0) then 'this' else i.period end
                             || ' ' || i.total_cents, ', ' order by i.kind, i.period), 'none')
    from public.invoices i where i.member_id = pg_temp.u(p_member) and i.voided_at is null
$f$;
create function pg_temp.night(p_ws int) returns int language sql as $f$ select public.billing_business_run(pg_temp.u(p_ws)) $f$;
-- the run of business p_ws started so many months ago and has looked through the last month
create function pg_temp.looked(p_ws int, p_months int) returns void language sql as $f$
  insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days)
  values (pg_temp.u(p_ws), pg_temp.first() - 1, pg_temp.first(-p_months), 0)
  on conflict (workspace_id) do update set looked_through = excluded.looked_through, started_on = excluded.started_on
$f$;
do $$ begin
  perform pg_temp.join_(101, 200 + n, n) from generate_series(1, 31) n;
  perform pg_temp.join_(102, 300 + n, n) from generate_series(1, 12) n;
  perform pg_temp.used(200 + n, -1), pg_temp.used(200 + n, 0) from generate_series(2, 31) n;
  perform pg_temp.used(300 + n, -1) from generate_series(2, 12) n where n <> 5;
end $$;
-- 229 and 230 are members of the other business too: their profile stays filled when they erase the membership here
do $$ begin perform pg_temp.join_(102, 300 + n, n) from generate_series(29, 30) n; end $$;
update public.profiles set display_name = 'Elsewhere', first_name = 'Elsewhere', last_name = 'Elsewhere', street = 'Elsewhere Street', city = 'Elsewhere',
       email = 'elsewhere@example.test', phone = '+33 1 99 99 99 99', legal_id = 'REG-ELSEWHERE'
 where id in (pg_temp.u(29), pg_temp.u(30), pg_temp.u(31));
create temp table made as select count(*) as parties from public.billing_parties;

-- ── by hand ──
do $$ begin perform pg_temp.applied(202, pg_temp.first(), 'active', 'exited'); end $$;
select is(pg_temp.issue(202, -1, 'subscription') || ' ' || pg_temp.issue(202, -1, 'usage') || ' ' || pg_temp.issue(202, -1, 'usage'),
  '4000 1500 ERR DKI07', 'the last month of somebody who left is invoiced once');
select is(pg_temp.issue(202, 0, 'usage'), '1500', 'the day of leaving is a day they were there: a month whose first day it was is owed too');
do $$ begin perform pg_temp.applied(203, pg_temp.first() - 1, 'active', 'exited'); end $$;
select is(pg_temp.issue(203, 0, 'subscription') || ', ' || pg_temp.issue(203, 0, 'usage') || ', ' || pg_temp.issue(203, 0, 'full'),
  'ERR DKN04, ERR DKN04, ERR DKN04', 'a month that began after the last day is refused, plan and use');
select is(pg_temp.issue(203, -1, 'full'), '5500', 'the month of the last day is invoiced whole, fee and use on one invoice');
do $$ begin perform pg_temp.applied(204, pg_temp.first(-1), 'active', 'exited'), pg_temp.applied(205, pg_temp.first(-1) - 1, 'active', 'exited'); end $$;
select is(pg_temp.issue(204, -1, 'subscription') || ', ' || pg_temp.issue(205, -1, 'subscription') || ', ' || pg_temp.issue(205, -1, 'usage'),
  '4000, ERR DKN04, ERR DKN04', 'one day of the month is enough, the day before it is not');

-- ── a wrong one is replaced ──
create temp table wrong as select pg_temp.issue(206, -1, 'usage') as usage_total, pg_temp.issue(206, -1, 'subscription') as fee_total;
do $$ begin perform pg_temp.applied(206, pg_temp.first() - 3, 'active', 'exited'); perform pg_temp.used(206, -1); end $$;
create function pg_temp.replace_(p_member int, p_kind text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.create_invoice_replacement_v1(p_workspace_id => %L, p_member_id => %L, p_period => %L, p_replaces => %L, p_request_id => %L, p_kind => %L)',
           i.workspace_id, i.member_id, i.period, i.id, gen_random_uuid(), p_kind))
    from public.invoices i where i.member_id = pg_temp.u(p_member) and i.kind = p_kind and i.voided_at is null
$f$;
create temp table replaced as select pg_temp.replace_(206, 'usage') as u, pg_temp.replace_(206, 'subscription') as s;
select is((select (u like 'ERR%') || ' ' || (s like 'ERR%') from replaced) || ' ' || pg_temp.invoices(206), 'false false subscription last 4000, usage last 3000',
  'an invoice of the last month is replaced after they left, with the use it lacked');
select is((select count(*)::int from public.invoices where member_id = pg_temp.u(206) and voided_at is not null), 2, 'and the two before it are void');

-- ── there in a month ──
-- one letter for each of six months, the last one this month: x there, . not
create function pg_temp.there(p_member int) returns text language sql as $f$
  select string_agg(case when public.member_there_in_month(pg_temp.u(p_member), pg_temp.first(n)) then 'x' else '.' end, '' order by n)
    from generate_series(-5, 0) n
$f$;
do $$ begin
  perform pg_temp.applied(207, pg_temp.first(-4) + 5, 'active', 'exited'), pg_temp.applied(207, pg_temp.first(-2) + 1, 'exited', 'pending'),
          pg_temp.applied(207, pg_temp.first(-2) + 3, 'pending', 'active'), pg_temp.applied(207, pg_temp.first(-1) + 2, 'active', 'exited');
  perform pg_temp.applied(208, pg_temp.first(-2) + 1, 'pending', 'exited');
  perform pg_temp.applied(210, pg_temp.first(-2) + 3, 'pending', 'active'), pg_temp.applied(210, pg_temp.first(-1) + 2, 'active', 'exited');
  perform pg_temp.applied(209, pg_temp.first(-1) + 2, 'active', 'exited');
  update public.members set joined_at = pg_temp.first(-2) + 9 where id = pg_temp.u(209);
  perform set_config('deskilo.term_change_applying', 'on', true);
  update public.members set status = 'exited' where id in (pg_temp.u(211), pg_temp.u(215));
  perform set_config('deskilo.term_change_applying', '', true);
  -- half an hour into this month in Paris is still the last one in UTC
  update public.members set joined_at = (pg_temp.first()::timestamp + interval '30 minutes') at time zone 'Europe/Paris' where id = pg_temp.u(217);
  perform pg_temp.applied(217, pg_temp.first(), 'active', 'exited');
end $$;
select is(pg_temp.there(207), 'xx.xx.', 'left, came back and left again: the month between is not theirs, the others are');
select is(pg_temp.there(208), '......', 'a request that was declined makes nobody a member');
select is(pg_temp.there(209), '...xx.', 'from the month they joined in to the month they left in');
select is(pg_temp.there(210), '...xx.', 'who had to be let in was there from that day');
select is(pg_temp.there(211), '......', 'a leaving whose day was not kept is a no for every month');
select is(pg_temp.there(217), '.....x', 'the months are those of the business''s calendar, not of the server''s');
select is(pg_temp.there(218), 'xxxxxx', 'who never left is there');
select is(pg_temp.issue(207, -3, 'subscription') || ', ' || pg_temp.issue(207, 0, 'subscription') || ', ' || pg_temp.issue(207, -1, 'subscription'),
  'ERR DKN04, ERR DKN04, 4000', 'somebody who left twice is invoiced for the last month, not for the months without them');
select is(pg_temp.issue(211, -1, 'usage'), 'ERR DKN04', 'without a day of leaving no month is invoiced');
do $$ begin
  perform pg_temp.applied(216, pg_temp.first(-2) + 1, 'active', 'paused'), pg_temp.applied(216, pg_temp.first(-1) + 2, 'paused', 'exited');
  perform pg_temp.applied(212, pg_temp.first(-1) + 2, 'active', 'exited'), pg_temp.applied(212, pg_temp.first(-1) + 4, 'exited', 'pending');
end $$;
select is(pg_temp.issue(216, -1, 'subscription') || ', ' || pg_temp.issue(216, -1, 'usage'), 'ERR DKN04, 1500',
  'who left out of a pause owes the use of the month and no fee');
select is(pg_temp.issue(212, 0, 'usage') || ', ' || pg_temp.issue(212, -1, 'usage'), 'ERR DKN04, 1500',
  'a request to come back that waits hides nothing of the last month');

-- ── the terms of the last month, before and after the leaving ──
create function pg_temp.lines(p_member int, p_months int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select (public.preview_invoice(%L, %L, %L) -> ''lines'')::text', pg_temp.u(101), pg_temp.u(p_member), pg_temp.month(p_months)))
$f$;
insert into public.price_negotiations (workspace_id, member_id, fee_cents, discount_percent, valid_from, status)
values (pg_temp.u(101), pg_temp.u(219), 3300, 10, pg_temp.first(-1), 'active');
insert into public.member_term_changes (workspace_id, member_id, kind, from_pct, to_pct, due_on, applied_on, state, source)
values (pg_temp.u(101), pg_temp.u(218), 'share', 100, 50, pg_temp.first(), pg_temp.first(), 'applied', 'scheduled');
update public.members set subscription_pct = 50 where id = pg_temp.u(218);
delete from public.member_term_changes where member_id = pg_temp.u(218) and source = 'immediate';
do $$ begin perform pg_temp.applied(220, pg_temp.first(), 'active', 'paused'); end $$;
-- due this month, and the job of that day has not come by
insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state, source)
values (pg_temp.u(101), pg_temp.u(221), 'share', 50, pg_temp.first(), 'scheduled', 'scheduled');
insert into public.member_term_changes (workspace_id, member_id, kind, to_status, due_on, state, source)
values (pg_temp.u(101), pg_temp.u(222), 'status', 'paused', pg_temp.first(), 'scheduled', 'scheduled'),
       (pg_temp.u(101), pg_temp.u(223), 'status', 'paused', pg_temp.first(1), 'scheduled', 'scheduled');
create temp table lines_before as select n, m, pg_temp.lines(n, m) as l from generate_series(218, 223) n, generate_series(-1, 0) m;
grant select on lines_before to authenticated;
select is((select string_agg((l::jsonb -> 0 ->> 'kind') || ' ' || (l::jsonb -> 0 ->> 'amount_cents'), ', ' order by n, m) from lines_before),
  'subscription 4000, subscription 2500, subscription 3300, subscription 3300, subscription 4000, service 1500, subscription 4000, subscription 2500, subscription 4000, service 1500, subscription 4000, subscription 4000',
  'the share, the agreed price and the pause are those of the first day of each month');
update public.members set status = 'exited' where id in (select pg_temp.u(n) from generate_series(218, 223) n);
select is((select count(*)::int from lines_before b where b.l is distinct from pg_temp.lines(b.n, b.m)), 0,
  'the lines of the last month and of this one are the same after they left');
select is((select string_agg(c.state, ' ' order by c.due_on, c.member_id) from public.member_term_changes c
            where c.member_id in (pg_temp.u(221), pg_temp.u(222), pg_temp.u(223)) and c.source = 'scheduled'),
  'applied applied cancelled', 'what was due stays in force, what was to come is cancelled');
-- a pause from the first of the month, left on that same day
do $$ begin perform pg_temp.applied(224, pg_temp.first(), 'active', 'paused'), pg_temp.applied(224, pg_temp.first(), 'paused', 'exited'); end $$;
select is(pg_temp.issue(224, 0, 'subscription'), 'ERR DKN04', 'leaving on the day a pause began brings no fee back');

-- ── the statement after the last day ──
create function pg_temp.fee(p_member int, p_months int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select (s ->> ''fee_cents'') || ''/'' || (s ->> ''balance_cents'') from public.member_statement(%L, %L) s', pg_temp.u(p_member), pg_temp.month(p_months)))
$f$;
select is(pg_temp.fee(205, -2) || ' ' || pg_temp.fee(205, -1) || ' ' || pg_temp.fee(205, 1), '4000/-4000 0/-1500 0/0',
  'no fee is stated for a month that began after the last day; what was booked to it stays');
select is(pg_temp.fee(207, -3) || ' ' || pg_temp.fee(207, -2), '0/0 4000/-4000', 'nor for the month between two memberships of somebody who left');
select is(pg_temp.fee(211, -2), '4000/-4000', 'where the day of leaving is not known the statement says what it said');
select is(pg_temp.fee(225, 1), '4000/-4000', 'a member''s next month is stated as before');
-- a month invoiced in advance and left before it began keeps what the invoice says
create temp table ahead as select pg_temp.issue(226, 0, 'subscription') as a;
do $$ begin perform pg_temp.applied(226, pg_temp.first() - 1, 'active', 'exited'); end $$;
select is((select a from ahead) || ' ' || pg_temp.fee(226, 0), '4000 4000/-5500', 'an invoice written before they left keeps its fee in the statement');

-- ── who the invoice is for ──
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, street, postal_code, city, country_code, legal_id)
values (pg_temp.u(227), pg_temp.u(101), 'Kept', 'Customer', '9 Party Street', '2000', 'Harbour', 'FR', 'REG-KEPT');
update made set parties = parties + 1;
do $$ begin perform pg_temp.applied(227, pg_temp.first() - 2, 'active', 'exited'); end $$;
create temp table access as select pg_temp.run_as(1, format('select public.billing_access_invite_v1(%L, %L, %L) ->> ''code''', pg_temp.u(101), pg_temp.u(227), pg_temp.u(900))) as code;
create temp table taken as select pg_temp.run_as(27, format('select public.billing_access_accept_v1(%L)', code)) as a from access;
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1))::text, true);
  perform public.billing_access_end_all(pg_temp.u(227), 'synthetic');
  perform set_config('request.jwt.claims', '', true);
end $$;
select is(concat_ws(', ', (select a like 'ERR%' from taken), pg_temp.issue(227, -1, 'subscription')), 'f, 4000', 'somebody kept as a customer is invoiced for the last month');
select is((select concat_ws(', ', i.member_name, i.parties #>> '{buyer,street}') from public.invoices i where i.member_id = pg_temp.u(227)), 'Kept CUSTOMER, 9 Party Street',
  'to the name and address they are kept with as a customer, not those of their profile');
select is((select count(*) || ' ' || count(*) filter (where revoked_at is null) from public.billing_access_grants where financial_subject_id = pg_temp.u(227)), '1 0',
  'the access they had stays ended after the invoice');
-- somebody who erased the membership: the day of the erasure is their last day, and nothing of theirs is read back
create temp table gone as select pg_temp.run_as(28, format('select public.erase_my_membership(%L)', pg_temp.u(101))) as a;
select is(pg_temp.there(228) || ' ' || pg_temp.issue(228, -1, 'subscription'), 'xxxxxx ERR DKI01 buyer_name,buyer_address,buyer_tax_id',
  'an invoice for somebody who erased the membership is refused and names what is missing');
insert into public.client_record_disposals (workspace_id, member_id, action, cause, disposed_by_member_id)
values (pg_temp.u(101), pg_temp.u(215), 'erase', 'membership_erasure', pg_temp.u(215));
alter table public.client_record_disposals disable trigger user;
update public.client_record_disposals set disposed_at = (pg_temp.first(-1) + 2)::timestamp + interval '12 hours' where member_id = pg_temp.u(228);
alter table public.client_record_disposals enable trigger user;
select set_config('deskilo.records_joining', 'on', true);
update public.members set joined_into = pg_temp.u(225) where id = pg_temp.u(215);
select set_config('deskilo.records_joining', '', true);
select is(pg_temp.there(228) || ' ' || pg_temp.there(215), 'xxxxx. ......',
  'the day of an erasure is the last day; it says nothing about a joined record that was out before');
select is((select display_name || first_name || street from public.profiles where id = pg_temp.u(28)), '', 'and the profile stays empty');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, street, postal_code, city, country_code, legal_id)
values (pg_temp.u(230), pg_temp.u(101), 'Kept', 'Record', '9 Party Street', '2000', 'Harbour', 'FR', 'REG-KEPT');
update made set parties = parties + 1;
update public.billing_parties set email = 'kept@example.test' where member_id = pg_temp.u(230);
-- an invoice of the time before, for the letters about it
create temp table before_erasing as select pg_temp.issue(n, 0, 'usage') as a from (values (229), (230)) v(n);
update public.profiles set email = 'left@example.test' where id = pg_temp.u(3);
create temp table gone_here as select n, pg_temp.run_as(n, format('select public.erase_my_membership(%L)', pg_temp.u(101))) as a from generate_series(29, 31) n;
-- what of the profile stands in a text
create function pg_temp.leaks(p_text text) returns text language sql as $f$
  select coalesce(string_agg(w, ' '), 'nothing') from unnest(array['Elsewhere', 'elsewhere', '99 99', 'REG-ELSEWHERE']) w where p_text like '%' || w || '%'
$f$;
create function pg_temp.overview(p_ws int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.billing_run_overview_v1(%L)', pg_temp.u(p_ws)))
$f$;
select is((select first_name from public.profiles where id = pg_temp.u(29)) || ' ' || pg_temp.issue(229, -1, 'subscription') || ' ' || pg_temp.issue(229, -1, 'usage'),
  'Elsewhere ERR DKI01 buyer_name,buyer_address,buyer_tax_id ERR DKI01 buyer_name,buyer_address,buyer_tax_id',
  'after an erased membership the profile a second membership keeps filled is not used: the missing details are named');
select is(pg_temp.leaks(pg_temp.lines(229, -1)) || ' of ' || jsonb_array_length(pg_temp.lines(229, -1)::jsonb), 'nothing of 2', 'the preview states the amounts and nothing of the profile');
do $$ begin perform pg_temp.looked(101, 3); perform pg_temp.night(101); end $$;
select is((select string_agg(x ->> 'kind' || ' ' || (x ->> 'code'), ', ') from jsonb_array_elements(pg_temp.overview(101)::jsonb -> 'not_issued') x
            where x ->> 'member_id' = pg_temp.u(229)::text and x ->> 'period' = pg_temp.month(-1)), 'usage customer_details_missing', 'the run keeps the refusal and shows it');
select is(pg_temp.leaks(pg_temp.overview(101)), 'nothing', 'without a name, address, e-mail or phone of the profile');
select is(pg_temp.issue(230, -1, 'subscription'), '4000', 'an invoice after an erased membership uses the details the business kept');
select is((select pg_temp.leaks(to_jsonb(i)::text) || ', ' || i.member_name from public.invoices i where i.member_id = pg_temp.u(230) and i.kind = 'subscription' and i.period = pg_temp.month(-1)),
  'nothing, Kept RECORD', 'and nothing of the profile');
-- where the letters about the invoices of a person go, as the reminder and the e-mail of the invoice are answered too
create function pg_temp.letters_to(p_member int) returns text language sql as $f$
  select string_agg(distinct concat_ws(' ', coalesce(public.invoice_customer_address(i.id) ->> 'address', 'none'),
           pg_temp.run_as(1, format('select coalesce(nullif(public.reminder_email_target_v1(%L, %L) ->> ''recipient'', ''''), ''none'')', i.workspace_id, i.id)),
           pg_temp.run_as(1, format('select coalesce(nullif(public.invoice_email_state_v1(%L, %L) ->> ''recipient'', ''''), ''none'')', i.workspace_id, i.id))), ', ')
    from public.invoices i where i.member_id = pg_temp.u(p_member)
$f$;
select is(pg_temp.letters_to(229), 'none none none', 'no letter finds the address of a profile that a second membership keeps filled');
select is(pg_temp.letters_to(230), 'kept@example.test kept@example.test kept@example.test', 'a letter goes to the address the business kept');
select is(pg_temp.letters_to(203), 'left@example.test left@example.test left@example.test', 'who left without erasing anything is reached as before');
select is((select string_agg(p.proname, ' ' order by p.proname) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prosrc not like '%member_profile_closed(%'
              and p.proname in ('create_invoice', 'standalone_invoice_buyer', 'billing_customer_name', 'member_einvoice_address', 'invoice_customer_address',
                                'invoice_document_language', 'bank_statement_candidates', 'bank_statement_lines_v1', 'allocate_bank_line_v1', 'move_payment_credit_v1')),
  null, 'every reader of a customer''s profile for an invoice, a letter or a payment asks whether it is closed');
do $$ begin perform pg_temp.applied(231, public.workspace_today(pg_temp.u(101)), 'exited', 'pending'), pg_temp.applied(231, public.workspace_today(pg_temp.u(101)), 'pending', 'active'); end $$;
update public.profiles set first_name = 'Elsewhere', last_name = 'Elsewhere', street = '4 Street', city = 'Capital', postal_code = '1000', country_code = 'FR',
       legal_id = 'REG-CUSTOMER' where id = pg_temp.u(31);
create temp table returned as select pg_temp.issue(231, -1, 'subscription') as a;
select is((select a from returned) || ' ' || (select i.member_name from public.invoices i where i.member_id = pg_temp.u(231) and i.kind = 'subscription'),
  '4000 Elsewhere ELSEWHERE', 'who came back after an erasure is invoiced by their profile as any member');
select is((select count(*) from public.billing_parties), (select parties from made), 'no invoice made anybody a customer');

-- ── the run ──
create function pg_temp.refusals(p_ws int) returns text language sql as $f$
  select coalesce(string_agg(right(x ->> 'member_id', 3) || ' ' || (x ->> 'kind') || ' ' || (x ->> 'code'), ', ' order by x ->> 'member_id', x ->> 'kind'), 'none')
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.billing_run_overview_v1(%L)', pg_temp.u(p_ws)))::jsonb -> 'not_issued') x
$f$;
update public.profiles set street = '', city = '', postal_code = '', address = '' where id in (pg_temp.u(7), pg_temp.u(8));
do $$ begin
  perform pg_temp.applied(303, pg_temp.first() - 1, 'active', 'exited'), pg_temp.applied(304, pg_temp.first(), 'active', 'exited'),
          pg_temp.applied(305, pg_temp.first() - 1, 'active', 'exited'), pg_temp.applied(306, pg_temp.first(-1) - 1, 'active', 'exited'),
          pg_temp.applied(307, pg_temp.first() - 1, 'active', 'exited'),
          pg_temp.applied(309, pg_temp.first() - 5, 'active', 'exited'), pg_temp.applied(309, pg_temp.first() - 4, 'exited', 'pending');
  perform pg_temp.looked(102, 0);
end $$;
select ok(pg_temp.night(102) > 0, 'the first night of a business that starts this month issues');
select is(pg_temp.invoices(302) || ' / ' || pg_temp.invoices(303) || ' / ' || pg_temp.invoices(304), 'subscription this 4000 / none / subscription this 4000',
  'the fee of this month, also of who was there on its first day, and nothing of the months before the business started');
select is(pg_temp.refusals(102), '308 subscription customer_details_missing', 'and says nothing about them');
do $$ begin perform pg_temp.looked(102, 3); end $$;
select ok(pg_temp.night(102) > 0, 'the run of a business that has been running issues the use of the last month');
select is(pg_temp.invoices(302) || ' / ' || pg_temp.invoices(303) || ' / ' || pg_temp.invoices(304),
  'subscription this 4000, usage last 1500 / usage last 1500 / subscription this 4000, usage last 1500', 'of who stays and of who left alike');
select is(pg_temp.invoices(305) || ' / ' || pg_temp.invoices(306), 'none / none',
  'without use no invoice of zero for somebody who left, and none for a month that began after the last day');
select is(pg_temp.invoices(309), 'usage last 1500', 'who left and asks to come back is invoiced for the last month');
select is(pg_temp.refusals(102), '307 usage customer_details_missing, 308 subscription customer_details_missing, 308 usage customer_details_missing',
  'what could not be issued stands in the list, of somebody who left as of a member');
update public.members set status = 'exited' where id = pg_temp.u(308);
select is(pg_temp.refusals(102), '307 usage customer_details_missing, 308 subscription customer_details_missing, 308 usage customer_details_missing',
  'and stays there when the member leaves');
update public.profiles set street = '2 Synthetic Street', city = 'Capital', postal_code = '1000' where id in (pg_temp.u(7), pg_temp.u(8));
select is(pg_temp.night(102) || ' ' || pg_temp.invoices(307) || ' / ' || pg_temp.invoices(308) || ' / ' || pg_temp.refusals(102),
  '3 usage last 1500 / subscription this 4000, usage last 1500 / none', 'the night after the address is entered issues all three');
select is(pg_temp.night(102), 0, 'and the next night none');

-- ── the list to invoice ──
do $$ begin
  perform pg_temp.join_(103, 401, 1);
  perform pg_temp.join_(103, 400 + n, n), pg_temp.used(400 + n, -1), pg_temp.used(400 + n, 0) from generate_series(2, 9) n;
  perform pg_temp.applied(403, pg_temp.first(-1), 'active', 'exited');
  perform pg_temp.applied(404, pg_temp.first(-2) + 3, 'active', 'paused');
  perform pg_temp.applied(404, pg_temp.first(-1) + 9, 'paused', 'exited');
  perform pg_temp.applied(405, pg_temp.first(-1) - 1, 'active', 'exited');
  perform pg_temp.applied(406, pg_temp.first(-1) + 4, 'active', 'exited');
  perform pg_temp.applied(406, pg_temp.first(-1) + 6, 'exited', 'pending');
  perform pg_temp.applied(407, pg_temp.first(), 'active', 'exited');
  perform pg_temp.applied(408, pg_temp.first(-1) + 4, 'active', 'exited');
  perform pg_temp.applied(408, pg_temp.first(-1) + 6, 'exited', 'active');
end $$;
-- the bills of a month asked for the people p_ids: each with part, total and, of who left, the last day in days from that month's first
create function pg_temp.bills(p_months int, p_list text, p_ids int[]) returns text language plpgsql as $f$
declare a text;
begin
  select pg_temp.run_as(1, format('select public.preview_invoices_v1(%L, %L, %L::uuid[])', pg_temp.u(103), pg_temp.month(p_months),
                                  array(select pg_temp.u(i) from unnest(p_ids) i))) into a;
  if a like 'ERR%' then return a; end if;
  return (select coalesce(string_agg(right(l ->> 'member_id', 3) || coalesce(' ' || (l ->> 'kind'), '') || ' ' || coalesce(l ->> 'total_cents', 'failed')
                                     || coalesce(' day ' || ((l ->> 'until')::date - pg_temp.first(p_months)), ''), ', ' order by l ->> 'member_id'), 'none')
            from jsonb_array_elements(a::jsonb -> p_list) l);
end $f$;
select is(pg_temp.bills(-1, 'left', array[402]), '403 full 5500 day 0, 404 usage 1500 day 9, 406 full 5500 day 4, 407 full 5500 day ' || (pg_temp.first() - pg_temp.first(-1)),
  'who left and still owes the month is named with it: the plan as on its first day, and the use alone of who was paused then');
select is(pg_temp.bills(0, 'left', array[402]), '407 full 5500 day 0', 'and for this month only who left in it');
select is(pg_temp.bills(1, 'left', array[402]), 'none', 'and for a month that began after the last day nobody');
select is(pg_temp.bills(-1, 'left', '{}'), pg_temp.bills(-1, 'left', array[402]), 'also of a business that asks for no member');
select is(pg_temp.bills(-1, 'members', array[402, 403, 405, 408]), '402 5500, 403 5500, 408 5500',
  'under the members nobody who left before the month has a bill, who came back has one');
select is(pg_temp.bills(0, 'members', array[402, 403, 405, 407]), '402 5500, 407 5500', 'also of a month with use that was entered after they left');
select is((select l ->> 'name' from jsonb_array_elements(pg_temp.run_as(1, format('select public.preview_invoices_v1(%L, %L, ''{}'')', pg_temp.u(103), pg_temp.month(-1)))::jsonb -> 'left') l
            where l ->> 'member_id' = pg_temp.u(403)::text), public.billing_customer_name(pg_temp.u(403)), 'with the name an invoice of theirs carries');
select is(pg_temp.run_as(2, format('select public.preview_invoices_v1(%L, %L, ''{}'')', pg_temp.u(103), pg_temp.month(-1))), 'ERR DKN01', 'not for a member');
select is(pg_temp.bills(-2, 'left', array[402]), '403 full 4000 day ' || (pg_temp.first(-1) - pg_temp.first(-2)) || ', 404 full 4000 day ' || (pg_temp.first(-1) + 9 - pg_temp.first(-2))
  || ', 405 full 4000 day ' || (pg_temp.first(-1) - 1 - pg_temp.first(-2)) || ', 406 full 4000 day ' || (pg_temp.first(-1) + 4 - pg_temp.first(-2))
  || ', 407 full 4000 day ' || (pg_temp.first() - pg_temp.first(-2)), 'a month before is asked for by the same rule, whoever left since');

-- ── a case nobody thought of ──
-- the invoice says no to somebody who was there and has use: before, neither the run nor the list said a word
do $$ begin
  perform pg_temp.join_(102, 300 + n, n), pg_temp.used(300 + n, -1) from generate_series(13, 14) n;
  perform pg_temp.applied(313, pg_temp.first() - 1, 'active', 'exited');
end $$;
create or replace function public.member_billable_in(p_member_id uuid, p_period text, p_kind text)
returns boolean language sql stable security definer set search_path = public as $f$ select p_member_id not in ('00000000-0000-4000-8000-000056580313', '00000000-0000-4000-8000-000056580314') $f$;
select is(pg_temp.night(102) || ' ' || pg_temp.refusals(102), '0 313 usage refused, 314 usage refused', 'whatever the reason, what is owed and not issued is kept and shown');
select * from finish();
rollback;
