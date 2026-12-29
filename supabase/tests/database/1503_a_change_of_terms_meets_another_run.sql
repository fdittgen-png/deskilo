-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A change of a member's terms that only met another run is made by the next one, and nothing is invoiced before it.
--  * a pause and its resume are both due and the pause meets another run: both wait, the change of another member is made, and
--    the next run makes both in their order;
--  * the run of one business ends when a change meets another run: no invoice of it is made, no failure is written, the other
--    businesses go on, and the next run makes the change first and invoices with the new terms;
--  * a person who starts that run, or changes the terms at once, leaves nothing half done;
--  * a refusal by the rules or by a rule of the database is final and takes the resume with it, as before;
--  * an error that ends a run refuses nothing;
--  * a change of a business at rest waits until the business goes on. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005732' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run as the scheduler makes it: its answer, or the code of the error that ended it
create function pg_temp.run(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  execute p_sql into v;
  return v;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- the same as the person with this number
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  v := pg_temp.run(p_sql);
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on function pg_temp.run(text) to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'terms-meet-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 9) n;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 1), country_code = 'FR',
       street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 9) n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, vat_id, legal_id, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Terms ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000',
       'vat_registered', 'FR123456789', 'REG-FR', '{"subscription_advance_days": 0, "usage_auto": false}',
       '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true}' from generate_series(1, 3) n;
-- the first invoice of each waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
delete from public.validation_policies where workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 3) n
on conflict do nothing;
delete from public.fee_bands where workspace_id in (select pg_temp.u(100 + n) from generate_series(1, 3) n);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
select pg_temp.u(100 + n), b.f, b.t, b.fee, 1000 from generate_series(1, 3) n, (values (0, 50, 2000), (50, 100, 4000)) b(f, t, fee);
-- 201 the owner everywhere; 1: 202 to 206; 2: 222 changes its share, 223 does not; 3: 232
create function pg_temp.joins(p_ws int, p_member int, p_user int) returns void language sql as $f$
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
  values (pg_temp.u(p_member), pg_temp.u(p_ws), pg_temp.u(p_user), p_user = 1, p_user = 1, 'active', 100, 'blocked', now() - interval '2 years',
          case when p_user = 1 then null else 'business' end)
$f$;
do $$ begin
  perform pg_temp.joins(101, 200 + n, n) from generate_series(1, 6) n;
  perform pg_temp.joins(102, 220 + n, case n when 1 then 1 else 5 + n end) from generate_series(1, 3) n;
  perform pg_temp.joins(103, 230 + n, case n when 1 then 1 else 7 end) from generate_series(1, 2) n;
end $$;

-- the row of a member named in t.fault cannot be written, with this code
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if position(new.id::text in current_setting('t.fault', true)) > 0 then
    raise exception 'synthetic' using errcode = current_setting('t.code');
  end if;
  return new;
end $f$;
create function pg_temp.broken(p_code text, variadic p_n int[] default '{}') returns void language sql as $f$
  select set_config('t.fault', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true), set_config('t.code', p_code, true);
$f$;
do $$ begin perform pg_temp.broken('40P01'); end $$;
create trigger zz_test_fault before update on public.members for each row execute function pg_temp.fault();

-- a pause since two days whose resume was due yesterday
create function pg_temp.pause(p_member int, p_group int) returns void language sql as $f$
  insert into public.member_term_changes (workspace_id, member_id, kind, to_status, due_on, state, source, group_id)
  select m.workspace_id, m.id, 'status', x.s, public.workspace_today(m.workspace_id) - x.days, 'scheduled', 'scheduled', pg_temp.u(p_group)
    from public.members m, (values ('paused', 2), ('active', 1)) x(s, days) where m.id = pg_temp.u(p_member)
$f$;
create function pg_temp.share(p_member int, p_on date) returns void language sql as $f$
  insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state, source)
  select m.workspace_id, m.id, 'share', 50, p_on, 'scheduled', 'scheduled' from public.members m where m.id = pg_temp.u(p_member)
$f$;
-- the planned changes of a member in their order, with the reason of a refusal
create function pg_temp.changes(p_member int) returns text language sql as $f$
  select string_agg(concat_ws(' / ', c.state, nullif(c.reason, '')), ', ' order by c.due_on, c.seq) from public.member_term_changes c
   where c.member_id = pg_temp.u(p_member) and c.source = 'scheduled'
$f$;
create function pg_temp.stands(p_member int) returns text language sql as $f$
  select m.status || ' ' || m.subscription_pct from public.members m where m.id = pg_temp.u(p_member)
$f$;

-- ── the run over every business ──
do $$ begin
  perform pg_temp.pause(202, 902);
  perform pg_temp.share(203, public.workspace_today(pg_temp.u(101)));
  perform pg_temp.broken('40P01', 202);
end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()'), '1', 'the run makes the one change that meets nobody');
select is(pg_temp.changes(202), 'scheduled, scheduled', 'the pause that met another run waits, and its resume with it');
select is(pg_temp.stands(202) || ', ' || pg_temp.changes(203) || ', ' || pg_temp.stands(203), 'active 100, applied, active 50',
          'the member is as before, the change of the other one is made');
select is(coalesce(current_setting('deskilo.term_change_applying', true), ''), '', 'and nothing else may write terms after it');
do $$ begin perform pg_temp.broken('55P03', 202); end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(202), '0 scheduled, scheduled',
          'a lock that is not given in time is the same');
do $$ begin perform pg_temp.broken('57P01', 202); end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(202), 'ERR 57P01 scheduled, scheduled',
          'a server that shuts down ends the run and refuses nothing');
do $$ begin perform pg_temp.broken('53200', 202); end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(202), 'ERR 53200 scheduled, scheduled',
          'and so does one without memory');
do $$ begin perform pg_temp.broken('40P01'); end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(202) || ' ' || pg_temp.stands(202),
          '2 applied, applied active 100', 'the next run makes both');
select is((select string_agg(c.from_status || ' to ' || c.to_status, ', ' order by c.due_on) from public.member_term_changes c where c.member_id = pg_temp.u(202)),
          'active to paused, paused to active', 'the pause first, then its resume');
select is(pg_temp.run('select public.apply_due_member_term_changes()'), '0', 'and none twice');

-- ── what is refused stays refused ──
do $$ begin
  perform pg_temp.pause(204, 904);
  perform pg_temp.broken('23514', 204);
end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(204), '1 refused / synthetic, cancelled / its pause was refused',
          'a pause that breaks a rule of the database is refused, and its resume goes with it');
do $$ begin
  perform pg_temp.broken('40P01');
  update public.members set status = 'pending' where id = pg_temp.u(205);
  perform pg_temp.pause(205, 905);
end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(205), '1 refused / the member is not active, cancelled / its pause was refused',
          'and so is one the rules of the terms refuse');
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(204), '0 refused / synthetic, cancelled / its pause was refused',
          'no later run takes them up');

-- ── a person who changes the terms at once ──
do $$ begin perform pg_temp.broken('40P01', 206); end $$;
create function pg_temp.pauses_now() returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.schedule_member_pause(%L, %L, null, %L) ->> ''state''', pg_temp.u(206),
                                  public.workspace_today(pg_temp.u(101)), pg_temp.u(906)))
$f$;
select is(pg_temp.pauses_now() || ' ' || coalesce(pg_temp.changes(206), 'nothing planned'), 'ERR 40P01 nothing planned',
          'a person whose pause meets another run is told, and nothing of it stays');
do $$ begin perform pg_temp.broken('40P01'); end $$;
select is(pg_temp.pauses_now() || ' ' || pg_temp.stands(206), 'applied paused 100', 'the same request once more is made');

-- ── the run that makes the invoices ──
create function pg_temp.first() returns date language sql as $f$ select date_trunc('month', public.workspace_today(pg_temp.u(102)))::date $f$;
create function pg_temp.invoices(p_ws int) returns int language sql as $f$
  select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(p_ws) and i.kind = 'subscription'
$f$;
create function pg_temp.total(p_member int) returns bigint language sql as $f$
  select i.total_cents::bigint from public.invoices i where i.member_id = pg_temp.u(p_member) and i.kind = 'subscription'
$f$;
-- the nights since are left out in the second business and the third: the month that has begun is due
do $$ begin
  insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days)
  select pg_temp.u(100 + n), public.workspace_today(pg_temp.u(100 + n)) - case n when 1 then 0 else 40 end,
         public.workspace_today(pg_temp.u(100 + n)) - 40, 0 from generate_series(1, 3) n
  on conflict (workspace_id) do update set looked_through = excluded.looked_through;
  perform pg_temp.share(222, pg_temp.first());
  perform pg_temp.broken('40P01', 222);
end $$;
select is(pg_temp.run(format('select public.apply_due_member_term_changes(%L)', pg_temp.u(102))) || ' ' || pg_temp.changes(222), 'ERR 40P01 scheduled',
          'asked for one business, the collision comes back to whoever asked');
select is(pg_temp.run_as(1, format('select public.sweep_billing_invoices(%L)', pg_temp.u(102))) || ' ' || pg_temp.invoices(102) || ' ' || pg_temp.changes(222),
          '0 0 scheduled', 'who starts the run by hand reads that nothing was issued, and nothing was');
-- how many it issues depends on the day: the resume above is invoiced when it fell on the first of a month
select is(pg_temp.run('select public.sweep_billing_invoices()') !~ 'ERR', true, 'the night goes on to the business after it');
select is(pg_temp.invoices(102) || ' ' || pg_temp.invoices(103) || ' ' || pg_temp.changes(222), '0 2 scheduled',
          'nothing for the business whose change waits, not for the member beside it either');
select is((select count(*)::int from public.billing_refusals r where r.workspace_id = pg_temp.u(102)), 0, 'which is no failure of the business');
select is((select public.workspace_today(r.workspace_id) - r.looked_through from public.billing_runs r where r.workspace_id = pg_temp.u(102)), 40,
          'and its day did not move');
do $$ begin perform pg_temp.broken('57P01', 222); end $$;
select is(pg_temp.run('select public.sweep_billing_invoices()') || ' ' || pg_temp.invoices(102) || ' ' || pg_temp.changes(222), '0 0 scheduled',
          'an error of the server refuses nothing here either, and nothing is invoiced');
do $$ begin perform pg_temp.broken('40P01'); end $$;
select is(pg_temp.run('select public.sweep_billing_invoices()'), '3', 'the next night issues the month for all three members');
select is(pg_temp.changes(222) || ' ' || pg_temp.stands(222), 'applied active 50', 'after it made the change');
select is(pg_temp.total(222) * 2 = pg_temp.total(223) and pg_temp.total(222) > 0, true, 'so half a share is invoiced at half the fee');
select is((select count(*)::int from public.billing_refusals r where r.workspace_id = pg_temp.u(102)), 0, 'and nothing stands in the list of what was not issued');

-- ── a business at rest ──
do $$ begin
  perform pg_temp.share(232, public.workspace_today(pg_temp.u(103)));
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(103), 'moving_away');
end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(232), '0 scheduled', 'a change of a business at rest waits');
do $$ begin delete from public.businesses_at_rest; end $$;
select is(pg_temp.run('select public.apply_due_member_term_changes()') || ' ' || pg_temp.changes(232), '1 applied', 'and is made once the business goes on');

select * from finish();
rollback;
