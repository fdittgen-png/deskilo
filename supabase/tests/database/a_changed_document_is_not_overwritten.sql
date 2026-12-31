-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two people who change the same printed document do not overwrite each other: a save names what its page showed of each part; a part
-- that is another one by now is not overwritten, nothing else of that save is written, and the refusal names the part, what it is
-- and, where the save that wrote it is known, by whom and when. Different documents both stand. A design of an old version is the
-- same design. The same request has one effect. The right and the check of the function are asked as before. Rolled back.
begin;
select plan(52);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad((580800000 + n)::text, 12, '0'))::uuid
$f$;
-- runs one statement as an account and answers its value, or the refusal with its detail (its sentence where there is none)
create or replace function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.save(p_user int, p_req int, p_seen text, p_changes text, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_invoice_pdf_template_v2(%L, %L, %L::jsonb, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_seen, p_changes))
$f$;
-- the save of an app of before: the whole value
create or replace function pg_temp.old_save(p_user int, p_designs jsonb, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_invoice_pdf_template(%L, %L::jsonb)::text', pg_temp.u(p_ws), p_designs))
$f$;
-- "saved", or the refusal as it is
create or replace function pg_temp.said(p text) returns text language sql immutable as $f$
  select case when p like '{%' then 'saved' else p end
$f$;
-- the parts that moved, as "part=now by whom"
create or replace function pg_temp.moved(p text) returns text language sql immutable as $f$
  select case when p like 'ERR DK409 {%' then
    (select string_agg((x ->> 'field') || '=' || coalesce(x ->> 'now', 'nothing') || ' by ' || coalesce(x ->> 'changed_by', 'nobody named')
                       || case when x ? 'changed_at' then '' else ' at no time' end, ', ' order by n)
       from jsonb_array_elements(substr(p, 11)::jsonb -> 'fields') with ordinality t(x, n)) else p end
$f$;
create or replace function pg_temp.held(p_ws int default 101) returns jsonb language sql as $f$
  select invoice_pdf_template from public.workspaces where id = pg_temp.u(p_ws)
$f$;
create or replace function pg_temp.store(p_designs jsonb, p_ws int default 101) returns void language sql as $f$
  update public.workspaces set invoice_pdf_template = p_designs where id = pg_temp.u(p_ws)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'same-document-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
update public.profiles set display_name = case id when pg_temp.u(1) then 'Bob' when pg_temp.u(2) then 'Ada' else display_name end
 where id in (pg_temp.u(1), pg_temp.u(2));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Designs', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicePdfTemplate": true}'),
  (pg_temp.u(102), 'Designs off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicePdfTemplate": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');

-- ── two documents ───────────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.store('{"footer": "Old", "layouts": {"r1": "<old/>"}, "reminders": [{"body": "Pay"}], "later": {"x": 1}}'); end $$;
select is(pg_temp.said(pg_temp.save(1, 1001, '{"design::invoice": {"footer": "Old"}}', '{"design::invoice": {"footer": "Bob"}}')), 'saved', 'the footer of the invoice is saved');
select is(pg_temp.said(pg_temp.save(2, 1002, '{"design::r1": {"body": "Pay", "layout": "<old/>"}}', '{"design::r1": {"body": "Pay", "layout": "<ada/>"}}')), 'saved', 'the layout of the reminder is saved');
select is(pg_temp.held() ->> 'footer', 'Bob', 'the footer stands');
select is(pg_temp.held() #>> '{layouts,r1}', '<ada/>', 'and so does the layout');
select is(pg_temp.held() #>> '{reminders,0,body}', 'Pay', 'the bands beside the layout are as they were');
select is(pg_temp.held() -> 'later', '{"x": 1}', 'a key this version does not know stays');

-- ── one document ────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.moved(pg_temp.save(2, 1003, '{"design::invoice": {"footer": "Old"}, "design::quote": null}', '{"design::invoice": {"footer": "Ada"}, "design::quote": {"header": "Q"}}')),
  'design::invoice={"footer": "Bob"} by Bob', 'the second one is told what the invoice is now and who saved it');
select is(pg_temp.held() ->> 'footer', 'Bob', 'the first one''s invoice stands');
select is(pg_temp.held() -> 'docs', null, 'nothing else of the refused save was written');
select is(pg_temp.said(pg_temp.save(1, 1004, '{"design::invoice": {"footer": "Bob"}}', '{"design::invoice": {"footer": "Bob again"}}')), 'saved', 'the first one saves again meanwhile');
select is(pg_temp.moved(pg_temp.save(2, 1005, '{"design::invoice": {"footer": "Bob"}}', '{"design::invoice": {"footer": "Ada"}}')),
  'design::invoice={"footer": "Bob again"} by Bob', 'taking mine over the version that was shown is refused when that one moved too');
select is(pg_temp.said(pg_temp.save(2, 1006, '{"design::invoice": {"footer": "Bob again"}, "design::quote": null}', '{"design::invoice": {"footer": "Ada"}, "design::quote": {"header": "Q"}}')), 'saved', 'mine over what is stored now');
select is(pg_temp.held() ->> 'footer', 'Ada', 'mine stands');
select is(pg_temp.held() #>> '{docs,quote,header}', 'Q', 'and what was saved with it');
select is(pg_temp.said(pg_temp.save(1, 1007, '{"design::invoice": {"footer": "Bob"}}', '{"design::invoice": {"footer": "Ada"}}')), 'saved', 'both wrote the same: no conflict');
select is((select count(*)::int from public.purchase_requests where workspace_id = pg_temp.u(101) and result -> 'changed' ? 'design::invoice'), 3,
  'who writes what is stored already has not changed the document');
select is(pg_temp.moved(pg_temp.save(1, 1008, '{"design::invoice": null}', '{"design::invoice": {"footer": "Bob"}}')),
  'design::invoice={"footer": "Ada"} by Ada', 'a refusal names the one whose design it is');

-- ── an app of before ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.old_save(1, pg_temp.held() || '{"footer": "Old app"}'), '', 'an app of before replaces the whole value');
select is(pg_temp.moved(pg_temp.save(2, 1009, '{"design::invoice": {"footer": "Ada"}}', '{"design::invoice": {"footer": "Ada 2"}}')),
  'design::invoice={"footer": "Old app"} by nobody named at no time', 'the new save notices it, and names nobody it does not know');

-- ── a design of an old version ──────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.store('{"intro": "Dear {{member}}", "footer": "Thanks", "body": null, "i18n": {"fr": {"intro": "Bonjour", "new": 1}}}'); end $$;
select is(pg_temp.said(pg_temp.save(1, 1010, '{"design::invoice": {"header": "Dear {{member}}", "body": "", "footer": "Thanks", "continuation": ""}}',
  '{"design::invoice": {"header": "Hello", "body": "", "footer": "Thanks", "continuation": ""}}')), 'saved', 'a design of an old version is the design the page showed');
select is(pg_temp.held() - 'i18n', '{"header": "Hello", "body": "", "footer": "Thanks", "continuation": ""}', 'it is stored the way of today');
select is(pg_temp.said(pg_temp.save(1, 1011, '{"design:fr:invoice": {"header": "Bonjour"}}', '{"design:fr:invoice": {"header": "Salut"}}')), 'saved', 'the same in another language');
select is(pg_temp.held() #> '{i18n,fr}', '{"new": 1, "header": "Salut", "body": "", "footer": "", "continuation": ""}', 'a key beside it stays');
do $$ begin perform pg_temp.store('{"header": "", "proforma": {"header": null, "body": "", "note": "kept"}, "docs": {}}'); end $$;
select is(pg_temp.said(pg_temp.save(1, 1012, '{"design::proforma": null}', '{"design::proforma": {"body": "P"}}')), 'saved', 'null, empty and absent are the same: no design of its own');
select is(pg_temp.held() -> 'proforma', '{"note": "kept", "header": "", "body": "P", "footer": "", "continuation": ""}', 'a key inside a document that this version does not know stays');
select is(pg_temp.said(pg_temp.save(1, 1013, '{"design::vat": {"header": "", "layout": null}}', '{"design::vat": {"header": "V"}}')), 'saved', 'an empty document that was never stored');

-- ── every sort of part ──────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.store('{}'); end $$;
select is(pg_temp.said(pg_temp.save(1, 1014,
  '{"design::r3": null, "design:de:statement": null, "text::note": null, "text:de:a:b": null, "address_window": null}',
  '{"design::r3": {"body": "3"}, "design:de:statement": {"layout": "<s/>"}, "text::note": "", "text:de:a:b": "B", "address_window": "right"}')), 'saved', 'five parts in one save');
select is(jsonb_array_length(pg_temp.held() -> 'reminders'), 3, 'the third reminder is the third');
select is(pg_temp.held() #>> '{reminders,2,body}', '3', 'with its words');
select is(pg_temp.held() #>> '{i18n,de,layouts,statement}', '<s/>', 'a layout in another language');
select is(pg_temp.held() -> 'texts', '{"note": ""}', 'a text that was made and says nothing yet');
select is(pg_temp.held() #>> '{i18n,de,texts,a:b}', 'B', 'a text whose key holds a colon');
select is(pg_temp.held() ->> 'address_window', 'right', 'the place of the address');
select is(pg_temp.said(pg_temp.save(1, 1015, '{"design:de:statement": {"layout": "<s/>"}, "text::note": null, "address_window": "right"}',
  '{"design:de:statement": null, "text::note": null, "address_window": null}')), 'saved', 'and all of it away again');
select is(pg_temp.held() #> '{i18n,de}' ? 'layouts' or pg_temp.held() ? 'texts' or pg_temp.held() ? 'address_window', false, 'nothing of it is left');
select is(pg_temp.said(pg_temp.save(2, 1016, '{"text:de:a:b": "B"}', '{"text:de:a:b": "C"}')), 'saved', 'one text of a language');
select is(pg_temp.moved(pg_temp.save(1, 1017, '{"text:de:a:b": "B"}', '{"text:de:a:b": "D"}')), 'text:de:a:b=C by Ada', 'a text that moved is refused by its name');

-- ── the same request ────────────────────────────────────────────────────────────────────────────────────────
create temp table answers as select pg_temp.save(1, 1018, '{"design::quote": null}', '{"design::quote": {"body": "1"}}') as first;
select is(pg_temp.said(pg_temp.save(2, 1019, '{"design::quote": {"body": "1"}}', '{"design::quote": {"body": "2"}}')), 'saved', 'somebody goes on from there');
select is(pg_temp.save(1, 1018, '{"design::quote": null}', '{"design::quote": {"body": "1"}}'), (select first from answers), 'the same save sent again answers the same');
select is(pg_temp.held() #>> '{docs,quote,body}', '2', 'and does nothing');
select is(left(pg_temp.save(1, 1018, '{"design::quote": null}', '{"design::quote": {"body": "3"}}'), 9), 'ERR DKG07', 'its id does not stand for another save');

-- ── the right, the function, the shape ──────────────────────────────────────────────────────────────────────
select is(pg_temp.save(3, 1020, '{"design::quote": null}', '{"design::quote": {"body": "3"}}'), 'ERR DKN01 not allowed to design the documents', 'a member without the right designs nothing');
select is(pg_temp.save(4, 1021, '{"design::quote": null}', '{"design::quote": {"body": "3"}}'), 'ERR DKN01 not allowed to design the documents', 'nor does somebody from outside');
do $$ begin perform pg_temp.store('{"header": "Old words", "footer": "End"}', 102); end $$;
select is(left(pg_temp.save(1, 1022, '{"design::quote": null}', '{"design::quote": {"body": "New words"}}', 102), 9), 'ERR DKG01', 'with the function off no new words');
select is(pg_temp.said(pg_temp.save(1, 1023, '{"address_window": null}', '{"address_window": "right"}', 102)), 'saved', 'the place of the address belongs to the legal identity');
select is(pg_temp.said(pg_temp.save(1, 1024, '{"design::invoice": {"header": "Old words", "footer": "End"}}', '{"design::invoice": {"header": "Old words"}}', 102)), 'saved', 'words are taken away');
select is(pg_temp.save(1, 1025, '{"design::r12": null}', '{"design::r12": {"body": "x"}}'), 'ERR DKX02 design::r12_unknown', 'a reminder that cannot be');
select is(pg_temp.save(1, 1026, '{"later": null}', '{"later": {"body": "x"}}'), 'ERR DKX02 later_unknown', 'a part nobody knows');
select is(pg_temp.save(1, 1027, '{}', '{"design::quote": {"body": "x"}}'), 'ERR DKX02 design::quote_seen_missing', 'a part without what the page showed');
select is(pg_temp.save(1, 1028, '{"design::quote": null}', '{"design::quote": {"colour": "red"}}'), 'ERR DKX02 value_malformed', 'a design is made of its bands and its layout');
select is(pg_temp.save(1, 1029, '{"text::note": null}', '{"text::note": 5}'), 'ERR DKX02 value_malformed', 'a text is a text');
select is(has_function_privilege('anon', 'public.set_invoice_pdf_template_v2(uuid, uuid, jsonb, jsonb)', 'execute'), false, 'nobody without an account calls it');

select * from finish();
rollback;
