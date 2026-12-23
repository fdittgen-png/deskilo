-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- An invoice of 100.00 has a credit note of 30.00 and the other 70.00 are written off. The credit note was used up by its
-- invoice: neither of the two is among the customer's open items and nothing is owed on either side. The history names
-- the invoice, the credit note and a write-off of 70.00. What a credit note has beyond its invoice stays a credit, the
-- newest credit note first. The check of the period finds no difference. Rolled back.
begin;
select plan(12);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- Invoice p_n of customer p_member, issued p_ago days ago; a credit note is negative and names what it credits.
create or replace function pg_temp.inv(p_n int, p_member int, p_cents int, p_credits int default null, p_ago int default 10) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, source, service_date, due_on, issued_at, credit_of_invoice_id)
  select pg_temp.u(p_n), w.id, pg_temp.u(p_member), pg_temp.u(201), 'W-' || p_n, 'Course', '[]'::jsonb, p_cents, 'EUR', 'Payer', 'Written off',
         'Owner', 'sig', 'full', 'standalone', public.workspace_today(w.id), public.workspace_today(w.id), now() - make_interval(days => p_ago),
         case when p_credits is not null then pg_temp.u(p_credits) end
    from public.workspaces w where w.id = pg_temp.u(101)
$f$;
-- The rest of invoice p_n is written off now, after p_paid of it was paid.
create or replace function pg_temp.off(p_n int, p_paid int) returns void language plpgsql as $f$
declare v_ledger uuid;
begin
  if p_paid > 0 then
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
    select i.workspace_id, i.member_id, 'credit', 'payment', p_paid, 'Transfer', to_char(now(), 'YYYY-MM'), 'explicit'
      from public.invoices i where i.id = pg_temp.u(p_n) returning id into v_ledger;
  end if;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name, matched_at)
  values (pg_temp.u(101), pg_temp.u(p_n), p_paid, 'under_accepted', 'rest', 'confirmed', v_ledger, 'Owner', now());
  if p_paid > 0 then
    insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name)
    values (pg_temp.u(101), pg_temp.u(p_n), v_ledger, p_paid, 'under_accepted', 'rest', 'Owner');
  end if;
  update public.invoice_matches set writeoff_at = now() where invoice_id = pg_temp.u(p_n);
end
$f$;
-- The open items of customer p_member before p_cutoff, and their sum.
create or replace function pg_temp.open(p_member int, p_cutoff timestamptz default now() + interval '1 hour') returns text language sql as $f$
  select coalesce(string_agg(coalesce(s.line ->> 'number', 'credit') || ' ' || s.amount_cents, ', ' order by s.kind desc, s.sort_key), 'nothing')
         || ' = ' || coalesce(sum(s.amount_cents), 0)
    from public.customer_statement_items(pg_temp.u(101), pg_temp.u(p_member), p_cutoff) s
$f$;
-- The history of customer p_member, and the balance at its end.
create or replace function pg_temp.history(p_member int) returns text language sql as $f$
  select string_agg((m ->> 'label') || ' ' || (m ->> 'what') || ' ' || (m ->> 'amount_cents'), ', ' order by m ->> 'at', m ->> 'label')
         || ' = ' || sum((m ->> 'amount_cents')::bigint)
    from jsonb_path_query(public.customer_statement_period_v1(pg_temp.u(101), pg_temp.u(p_member),
           public.workspace_today(pg_temp.u(101)) - 30, public.workspace_today(pg_temp.u(101))), '$.currencies[*].movements[*]') m
$f$;

do $seed$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'written-off@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (pg_temp.u(101), 'Written off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"moneyTab": true, "invoicing": true}'::jsonb);
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
  insert into public.members (id, workspace_id, managed_name, is_owner, is_admin, status, joined_at)
  select pg_temp.u(n), pg_temp.u(101), 'Payer ' || n, false, false, 'active', '2026-01-01' from generate_series(202, 206) n;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
end
$seed$;

-- ── 100.00, a credit note of 30.00, the other 70.00 written off ──
select pg_temp.inv(301, 202, 10000), pg_temp.inv(302, 202, -3000, 301, 5);
select is(pg_temp.open(202), 'W-301 10000, W-302 -3000 = 7000', 'before: 70.00 are owed');
select pg_temp.off(301, 0);
select is(pg_temp.open(202), 'nothing = 0', 'written off: neither of the two is open');
select is(pg_temp.open(202, now()), 'W-301 10000, W-302 -3000 = 7000', 'the statement of the moment before still has both');
select is(pg_temp.history(202), 'W-301 invoice 10000, W-302 credit_note -3000, W-301 written_off -7000 = 0', 'the history names both, and 70.00 written off');

-- ── with a payment of 20.00: 50.00 are written off ──
select pg_temp.inv(311, 203, 10000), pg_temp.inv(312, 203, -3000, 311, 5), pg_temp.off(311, 2000);
select is(pg_temp.open(203), 'nothing = 0', 'a part paid: nothing is open either');

-- ── credit notes beyond their invoice ──
select pg_temp.inv(321, 204, 10000), pg_temp.off(321, 8000);
select pg_temp.inv(322, 204, -1500, 321, 5), pg_temp.inv(323, 204, -2500, 321, 4);
select is(pg_temp.open(204), 'W-323 -2000 = -2000', '20.00 were written off, 40.00 credited: 20.00 stay a credit, on the newest');

-- ── a cancelled credit note, and one without an invoice ──
select pg_temp.inv(331, 205, 10000), pg_temp.inv(332, 205, -3000, 331, 5), pg_temp.inv(333, 205, -1000, null, 5);
update public.invoices set voided_at = now() where id = pg_temp.u(332);
select pg_temp.off(331, 0);
select is(pg_temp.open(205), 'W-333 -1000 = -1000', 'a credit note of no invoice stays a credit');

-- ── the check of the period agrees ──
select is(public.period_check_receivables(pg_temp.u(101), null, now() - interval '30 days', now() + interval '1 hour') ->> 'state', 'clean',
          'each document opens, moves and closes at the same amount');
select is(public.period_check_receivables(pg_temp.u(101), null, now() - interval '30 days', now()) ->> 'state', 'clean', 'also just before the write-off');
select is(public.period_check_receivables(pg_temp.u(101), null, now(), now() + interval '1 hour') ->> 'state', 'clean', 'and from it on');

-- ── without a write-off nothing changes ──
select pg_temp.inv(341, 206, 10000), pg_temp.inv(342, 206, -3000, 341, 5);
select is(pg_temp.open(206), 'W-341 10000, W-342 -3000 = 7000', 'an open invoice and its credit note are both open');
select is((select count(*)::int from unnest(array['anon', 'authenticated']) r
            where has_function_privilege(r, 'public.credit_note_used_up_cents(uuid, timestamptz)', 'execute')), 0, 'the figure is for the server alone');

select * from finish();
rollback;
