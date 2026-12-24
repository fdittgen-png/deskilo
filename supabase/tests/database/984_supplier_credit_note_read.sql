-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A bill and its credit notes lead to each other in what a person reads, and the bill says who may apply a note:
-- A the note names its bill; B the bill lists its notes with their lines; C the rule for one's own note, alone, below
-- the limit, above it and in another currency; D who does not read every purchase learns nothing of the other document.
begin;
select plan(20);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000005445'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@noteread.test','',now(),now(),now()
  from unnest(array['a1','a2','a3']) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal,vat_regime) values
 ('00000000-0000-4000-8000-0000005445b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005445a1','prod',
  '{"moneyTab":true,"purchases":true,"supplyExpenses":true,"foreignCurrencyPurchases":true,"configurableSettings":true}','{}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005445c1','00000000-0000-4000-8000-0000005445b1','00000000-0000-4000-8000-0000005445a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000005445c2','00000000-0000-4000-8000-0000005445b1','00000000-0000-4000-8000-0000005445a2',false,false,'active');
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000005445f1','00000000-0000-4000-8000-0000005445b1','1','Atelier Plume','active','FR');

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000005445b1'::uuid $$;
create function pg_temp.me(n int) returns void language sql as $$
  select set_config('request.jwt.claims', format('{"sub":"00000000-0000-4000-8000-0000005445a%s","role":"authenticated","aal":"aal2"}', n), true);
$$;
create temp table kept (k text primary key, v uuid);
create function pg_temp.k(p text) returns uuid language sql as $$ select v from kept where k = p $$;
-- a document with one line of [qty] bags; [by] is the member who recorded it
create function pg_temp.doc(ref text, kind text, day date, qty numeric, gross int, tax int, original text default null,
                            state text default 'approved', cur text default 'EUR', by_member text default 'c1') returns void language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
  values (pg_temp.w(), kind, cur, '00000000-0000-4000-8000-0000005445f1', ref, day,
          ('00000000-0000-4000-8000-0000005445' || by_member)::uuid, 'unpaid', pg_temp.k(original)) returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, jsonb_build_array(jsonb_build_object('description', 'Coffee beans', 'quantity', qty,
    'unit', 'bag', 'gross_cents', gross, 'net_cents', gross - tax, 'tax_cents', tax, 'tax_rate_percent', 5.5, 'recoverable_tax_cents', tax,
    'recognition_kind', 'operating')));
  if cur <> 'EUR' then
    insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source)
    values (pg_temp.w(), 'purchase', v, cur, 'EUR', 1.05, day, 'manual');
  end if;
  if state <> 'draft' then
    update public.purchase_documents set state = 'pending' where id = v;
    update public.purchase_documents d set state = doc.state, decided_at = now(), decided_by_member_id = '00000000-0000-4000-8000-0000005445c1' where d.id = v;
  end if;
  insert into kept values (ref, v);
end $$;
create function pg_temp.reads(ref text) returns jsonb language sql as $$ select public.purchase_detail_v1(pg_temp.w(), pg_temp.k(ref)) $$;
select pg_temp.me(1);
do $s$ begin
  perform pg_temp.doc('F-1', 'bill', '2026-06-01', 40, 78072, 4070), pg_temp.doc('F-2', 'bill', '2026-06-02', 1, 1000, 52),
    pg_temp.doc('F-CHF', 'bill', '2026-06-03', 1, 1000, 52, null, 'approved', 'CHF');
  perform pg_temp.doc('N-2', 'credit_note', '2026-06-09', 5, 9759, 509, 'F-1', 'draft', 'EUR', 'c2');
  perform pg_temp.doc('N-1', 'credit_note', '2026-06-08', 2, 3904, 204, 'F-1');
end $s$;

-- ── A · the note names its bill ──
select is(pg_temp.reads('N-1') -> 'original_document', jsonb_build_object('id', pg_temp.k('F-1'), 'reference', 'F-1', 'date', '2026-06-01'),
          'an approved note names the number and the date of its bill');
select is(pg_temp.reads('N-2') #>> '{original_document,reference}', 'F-1', 'so does a draft');
select is(pg_temp.reads('F-1') -> 'original_document', 'null'::jsonb, 'a bill corrects no other');

-- ── B · the bill lists its notes ──
select is((select string_agg(concat_ws(' ', n ->> 'reference', n ->> 'date', n ->> 'state', n ->> 'gross_cents'), ', ' order by o)
             from jsonb_array_elements(pg_temp.reads('F-1') -> 'credit_notes') with ordinality x(n, o)),
          'N-1 2026-06-08 approved 3904, N-2 2026-06-09 draft 9759', 'the bill lists its notes by their date');
select is(pg_temp.reads('F-1') #>> '{credit_notes,0,id}', pg_temp.k('N-1')::text, 'each leads to its own page');
select is(pg_temp.reads('F-1') #> '{credit_notes,1,lines,0}' ->> 'description', 'Coffee beans', 'a note says what it takes off');
select is((pg_temp.reads('F-1') #>> '{credit_notes,1,lines,0,quantity}')::numeric, 5::numeric, 'and how much of it');
select is(pg_temp.reads('F-2') -> 'credit_notes', '[]'::jsonb, 'a bill without a note lists none');
select is(pg_temp.reads('N-1') -> 'credit_notes', '[]'::jsonb, 'neither does a note');

-- ── C · who may apply a note one records oneself ──
select is(pg_temp.reads('F-1') #>> '{credit_note_rule,any_amount}', 'true', 'the only one who decides applies any amount');
select is(pg_temp.reads('N-1') -> 'credit_note_rule', 'null'::jsonb, 'a note has no such rule');
do $s$ begin update public.workspaces set role_permissions = '{"member": ["approveExpenses", "managePurchases"]}' where id = pg_temp.w(); end $s$;
select is((pg_temp.reads('F-1') -> 'credit_note_rule') - 'who' - 'more', '{"decides": true, "any_amount": false, "below_cents": 0}'::jsonb,
          'with a second person and no limit, not one''s own');
select is(jsonb_array_length(pg_temp.reads('F-1') #> '{credit_note_rule,who}'), 1, 'it names who can');
do $s$ begin
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.w(), 'purchase.single_approval_below_units', '100');
end $s$;
select is(pg_temp.reads('F-1') #>> '{credit_note_rule,below_cents}', '10000', 'below the limit of the business one applies one''s own');
-- at 1.05: 95.23 CHF are 99.9915 EUR, rounded 99.99 and below; 95.24 CHF are 100.002 EUR, rounded 100.00 and not below
select is(pg_temp.reads('F-CHF') #>> '{credit_note_rule,below_cents}', '9524', 'in another currency the limit counts at the rate of the bill');
do $s$ begin
  update public.workspaces set role_permissions = '{"member": ["managePurchases"]}' where id = pg_temp.w();
  perform pg_temp.me(2);
end $s$;
select is(pg_temp.reads('F-1') #>> '{credit_note_rule,decides}', 'false', 'who may not decide purchases saves the draft only');

-- ── D · who does not read every purchase ──
do $s$ begin update public.workspaces set role_permissions = '{"member": ["viewFinances"]}' where id = pg_temp.w(); end $s$;
select is(pg_temp.reads('F-1') -> 'credit_note_rule', 'null'::jsonb, 'who may not record a note reads no rule');
select is(jsonb_array_length(pg_temp.reads('F-1') -> 'credit_notes'), 2, 'but reads the notes with the finances');
do $s$ begin update public.workspaces set role_permissions = '{"member": []}' where id = pg_temp.w(); end $s$;
select is(pg_temp.reads('N-2') -> 'original_document', 'null'::jsonb, 'who recorded a note and lost the right learns nothing of the bill');
select throws_ok($$select pg_temp.reads('F-1')$$, 'DKG11', null, 'and does not open the bill');
select * from finish();
rollback;
