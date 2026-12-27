-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A record that was joined takes no new row of its own: what would name it is refused, and what is written for a document of
-- before is let through. The list says which is which, and every column it names has the trigger.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001437' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'join-guard@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Guard', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"billingCustomers": true, "invoicing": true, "standaloneInvoicing": true, "sessions": true}');
-- 201 the owner, 301 stays, 302 goes
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.members (id, workspace_id, status) values (pg_temp.u(301), pg_temp.u(101), 'customer'), (pg_temp.u(302), pg_temp.u(101), 'customer');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Sophie', 'Martin', 'FR' from generate_series(301, 302) n;

-- An invoice [p_no] of the record [m]; [p_of] is the one it credits.
create function pg_temp.invoice(m int, p_no text, p_of uuid default null) returns uuid language sql as $$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, credit_of_invoice_id)
  values (pg_temp.u(101), pg_temp.u(m), pg_temp.u(201), p_no, 'Goods', '[]'::jsonb, case when p_of is null then 5000 else -1000 end, 'EUR', 'Sophie',
          'Guard', 'Owner', 'sig', now(), p_of) returning id;
$$;
create function pg_temp.entry(m int, p_kind text, p_category text) returns uuid language sql as $$
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values (pg_temp.u(101), pg_temp.u(m), p_kind, p_category, 1000, 'x', '2026-01', case when p_category = 'payment' then 'explicit' else 'legacy' end) returning id;
$$;
create function pg_temp.draft(m int) returns uuid language sql as $$
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, lines) values (pg_temp.u(101), pg_temp.u(m), '[]'::jsonb) returning id;
$$;
-- One call as the owner.
create function pg_temp.q(p_sql text) returns jsonb language plpgsql as $$
declare v jsonb; v_detail text; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(1)::text, true);
  execute p_sql into v; return v;
exception when others then get stacked diagnostics v_detail = pg_exception_detail;
  return jsonb_build_object('code', sqlstate, 'detail', v_detail, 'said', sqlerrm);
end $$;
-- What [p_sql] is answered: 'written', or the code and its detail.
create function pg_temp.said(p_sql text) returns text language plpgsql as $$
declare v_detail text; begin
  execute p_sql; return 'written';
exception when others then get stacked diagnostics v_detail = pg_exception_detail; return sqlstate || ' ' || v_detail;
end $$;

-- the list and the triggers
create function pg_temp.guards() returns setof text language sql as $$
  select c.relname || '.' || convert_from(substring(t.tgargs from 1 for length(t.tgargs) - 1), 'UTF8')
    from pg_trigger t join pg_class c on c.oid = t.tgrelid
   where t.tgfoid = 'public.member_not_joined()'::regprocedure and t.tgenabled <> 'D' and t.tgtype & 23 = 23;
$$;
create function pg_temp.differs() returns text language sql as $$
  with wanted as (select d.table_name || '.' || d.column_name as c from public.member_column_decisions d where d.new_row_when is not null),
       there as (select g as c from pg_temp.guards() g)
  select string_agg(coalesce(w.c, 'not in the list: ' || t.c), ' ' order by coalesce(w.c, t.c) collate "C") from wanted w full join there t on t.c = w.c where w.c is null or t.c is null;
$$;
select is(pg_temp.differs(), null, 'every column that takes no new row for a joined record has the trigger, before an insert and before it is handed over');
create table public.made_here (id uuid primary key default gen_random_uuid(), member_id uuid references public.members (id));
insert into public.member_column_decisions (table_name, column_name, decision, reason) values ('made_here', 'member_id', 'stays', 'made for this test');
select is(pg_temp.differs(), 'made_here.member_id', 'a new column in the list is guarded unless it says otherwise, and is named while it is not');
select public.member_column_guards_set();
select is(pg_temp.differs(), null, 'one call gives it the trigger');
create function pg_temp.broken() returns text language plpgsql as $$
declare d record; v text; begin
  for d in select * from public.member_column_decisions x where x.new_row_when is not null loop
    begin execute format('select (%s) from public.%I t limit 1', d.new_row_when, d.table_name) into v;
    exception when others then return d.table_name || ': ' || sqlerrm; end;
  end loop; return null;
end $$;
select is(pg_temp.broken(), null, 'every condition can be asked of its table');

-- before
create temp table ids as select pg_temp.invoice(302, 'G-1') as inv, pg_temp.draft(302) as draft, null::uuid as joining;
create function pg_temp.joins(p_req int) returns jsonb language sql as $$
  select pg_temp.q(format('select public.records_join_v1(%1$L, %2$L, %3$L, public.records_join_preview_v1(%1$L, %2$L, %3$L) -> ''one_stays'' ->> ''revision'', %4$L)',
                          pg_temp.u(101), pg_temp.u(301), pg_temp.u(302), pg_temp.u(p_req)));
$$;
update ids set joining = (pg_temp.joins(601) ->> 'id')::uuid;
select is((select joined_into from public.members where id = pg_temp.u(302)), pg_temp.u(301), 'the two are joined');

-- what is new
create function pg_temp.no() returns text language sql as $$ select 'DKU22 {"reasons": ["joined"]}' $$;
select is(pg_temp.said($$select pg_temp.invoice(302, 'G-2')$$), pg_temp.no(), 'a new invoice is refused');
select is(pg_temp.said($$select pg_temp.invoice(301, 'G-2')$$), 'written', 'the record that stays gets it');
select is(pg_temp.said('select pg_temp.draft(302)'), pg_temp.no(), 'a new draft is refused');
select is(pg_temp.said($$select pg_temp.entry(302, 'charge', 'service')$$), pg_temp.no(), 'something newly sold is refused in the books');
select is(pg_temp.said(format('insert into public.customer_contacts (workspace_id, member_id, name) values (%L, %L, ''Lea'')', pg_temp.u(101), pg_temp.u(302))), pg_temp.no(), 'a contact is refused');
select is(pg_temp.said(format('insert into public.usage_records (workspace_id, member_id, period, reserved_from, reserved_to, counted_minutes, reserved_minutes) values (%L, %L, ''2026-01'', now(), now(), 1, 1)', pg_temp.u(101), pg_temp.u(302))),
          pg_temp.no(), 'a use that belongs to no booking is refused');
select is(pg_temp.said(format('insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status) values (%L, ''member_status_change'', ''submitted'', %L, %L, ''{}'', ''pending'')',
          pg_temp.u(101), pg_temp.u(201), pg_temp.u(302))), pg_temp.no(), 'a decision about the record itself is not asked any more');
select is(pg_temp.said(format('update public.standalone_invoice_drafts set subject_member_id = %L where id = %L', pg_temp.u(302), (select draft from ids))), pg_temp.no(), 'nothing is handed over to it');
insert into public.made_here (member_id) values (null), (pg_temp.u(301));
select is(pg_temp.said(format('insert into public.made_here (member_id) values (%L)', pg_temp.u(302))), pg_temp.no(), 'a table of a later migration as well');

-- what belongs to a document of before
select is(pg_temp.said(format('select pg_temp.invoice(302, ''G-3'', %L)', (select inv from ids))), 'written', 'a credit note for one of its invoices');
select is(pg_temp.said($$select pg_temp.entry(302, 'credit', 'payment')$$), 'written', 'a payment');
select is(pg_temp.said($$select pg_temp.entry(302, 'charge', 'refund')$$), 'written', 'a refund');
select is(pg_temp.said(format('insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status) values (%L, ''invoice_writeoff'', ''submitted'', %L, %L, jsonb_build_object(''invoice_id'', %L::uuid), ''pending'')',
          pg_temp.u(101), pg_temp.u(201), pg_temp.u(302), (select inv from ids))), 'written', 'a decision about one of its invoices');
select is(pg_temp.said(format('select public.record_applied_event(%L, ''invoice_reminder'', %L, %L, ''{}'')', pg_temp.u(101), pg_temp.u(201), pg_temp.u(302))), 'written', 'its history');
select is((select sum(amount_cents)::bigint from public.customer_statement_items(pg_temp.u(101), pg_temp.u(301), 'infinity')), 8000::bigint,
          'the record that stays shows them: 50 of its own, 50 of before less the 10 credited and the 10 paid; a refund counts with the credit note it pays, and this one names none');

-- separated
select is(pg_temp.q(format('select public.records_separate_v1(%L, %L, %L)', pg_temp.u(101), (select joining from ids), pg_temp.u(602))) ->> 'returned', '1', 'the separating hands the draft back itself');
select is((select subject_member_id from public.standalone_invoice_drafts where id = (select draft from ids)), pg_temp.u(302), 'to the record it came from');
select is(coalesce(current_setting('deskilo.records_joining', true), ''), '', 'and the mark it does this under is gone');
select is(pg_temp.said($$select pg_temp.invoice(302, 'G-4')$$), 'written', 'a separated record is invoiced again');
select is(pg_temp.said('select pg_temp.draft(302)'), 'written', 'and drafted for');

select * from finish();
rollback;
