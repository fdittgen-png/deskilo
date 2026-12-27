-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a visitor is told of a test business: the published answer says that it is one, and the list of Discover leaves out
-- the test side of a business whose real side is published. Read as anonymous, the way every visitor reads.
begin;
select plan(20);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values('00000000-0000-4000-8000-0000001445a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','owner@discover-1445.test','',now(),now(),now());
-- b1 and b2 are one business and its test side; b3 is a test business alone, first by name; b4 is a real one alone, last by name.
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,pair_id) values
('00000000-0000-4000-8000-0000001445b1','Mill 1445','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000001445a1','prod','00000000-0000-4000-8000-0000001445f1'),
('00000000-0000-4000-8000-0000001445b2','Mill 1445','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000001445a1','dev','00000000-0000-4000-8000-0000001445f1'),
('00000000-0000-4000-8000-0000001445b3','Attic 1445','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000001445a1','dev',null),
('00000000-0000-4000-8000-0000001445b4','Yard 1445','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000001445a1','prod',null);
update public.workspaces set address='1 Weir Street' where id='00000000-0000-4000-8000-0000001445b1';
update public.workspaces set address='2 Rehearsal Lane' where id='00000000-0000-4000-8000-0000001445b2';
do $setup$
begin
 insert into public.members(workspace_id,user_id,is_owner,is_admin,status)
  select w.id,'00000000-0000-4000-8000-0000001445a1',true,true,'active' from public.workspaces w
   where w.id::text like '%1445b_' and not exists (select 1 from public.members m
    where m.workspace_id=w.id and m.user_id='00000000-0000-4000-8000-0000001445a1');
 perform set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000001445a1","role":"authenticated"}',true);
 perform public.save_workspace_public_page(w.id,'{"host_type":"company"}',true) from public.workspaces w where w.id::text like '%1445b_';
 perform set_config('request.jwt.claims','{}',true);
end $setup$;

-- The pair and the test business that stands alone.
set local role anon;
select is((select array_agg(workspace_id::text) from public.public_workspace_listing_v1() where name='Mill 1445'),
 array['00000000-0000-4000-8000-0000001445b1'],'a published pair is one entry, the real side');
select is((select count(*) from public.public_workspace_listing_v1() where name='Attic 1445'),1::bigint,'a test business that stands alone is one entry');
select is((select document->'test' from public.public_workspace_listing_v1() where name='Attic 1445'),'true'::jsonb,'its entry says that it is a test');
select ok((select not document ? 'test' from public.public_workspace_listing_v1() where name='Mill 1445'),'a real business says nothing of a test');
select is((select count(*) from public.public_workspace_listing_v1() where search_text ilike '%Rehearsal Lane%'),0::bigint,
 'a filter that only the test side meets does not bring it back');
select is((select document->'test' from public.public_workspace_cards where workspace_id='00000000-0000-4000-8000-0000001445b2'),'true'::jsonb,
 'the page of the test side, opened by its address, is there and says that it is a test');

-- The order and the pages the app asks for.
select is((select array_agg(name order by document->'test' nulls first,name,workspace_id) from public.public_workspace_listing_v1() where name like '% 1445'),
 array['Mill 1445','Yard 1445','Attic 1445'],'the real businesses come first, the test that stands alone after them');
select is((select count(*) from (select 1 from public.public_workspace_listing_v1() where name like '% 1445'
  order by document->'test' nulls first,name,workspace_id limit 2 offset 0) page),2::bigint,'a hidden entry does not make a page shorter than asked for');

-- Nothing more is said than the one field.
select is((select array(select jsonb_object_keys(to_jsonb(l)) order by 1) from public.public_workspace_listing_v1() l where name='Attic 1445'),
 array['document','name','search_text','updated_at','workspace_id'],'the list answers the columns of a card and no other');
select is((select count(*) from public.public_workspace_cards where (document::text||search_text) ~ '(1445f1|pair_id|environment)' and name like '% 1445'),0::bigint,
 'no card names the pair, the other side or the environment');
select ok(public.public_network_descriptor()->'operations' @> '[{"id":"directory.workspaces.listed"}]','the installation says that it can answer this list');
reset role;

-- An assistant that acts for a person reads no cards, here as on the table.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000001445a1","role":"authenticated","client_id":"delegate"}',true);
set local role authenticated;
select is((select count(*) from public.public_workspace_listing_v1()),0::bigint,'a delegated assistant reads nothing of the list');
reset role;

-- The real side is withdrawn: the test side stands alone from then on, and the draft of the real one stays unread.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000001445a1","role":"authenticated"}',true);
set local role authenticated;
select lives_ok($$select public.save_workspace_public_page('00000000-0000-4000-8000-0000001445b1','{"host_type":"company","description":"DRAFT-1445"}',false)$$,'the owner withdraws the real side');
reset role;
select set_config('request.jwt.claims','{}',true);
set local role anon;
select is((select array_agg(workspace_id::text) from public.public_workspace_listing_v1() where name='Mill 1445'),
 array['00000000-0000-4000-8000-0000001445b2'],'the test side of a business that is not published is listed');
select is((select count(*) from public.public_workspace_listing_v1() where document::text like '%DRAFT-1445%'),0::bigint,'the withdrawn side is not readable through it');
reset role;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000001445a1","role":"authenticated"}',true);
set local role authenticated;
select lives_ok($$select public.save_workspace_public_page('00000000-0000-4000-8000-0000001445b1','{"host_type":"company"}',true)$$,'the owner publishes the real side again');
reset role;
select is((select array_agg(workspace_id::text) from public.public_workspace_listing_v1() where name='Mill 1445'),
 array['00000000-0000-4000-8000-0000001445b1'],'the pair is one entry again');

-- The short card of a business that shows only its name says it too, and a business that becomes real loses the mark at once.
delete from public.workspace_public_pages where workspace_id='00000000-0000-4000-8000-0000001445b3';
update public.workspaces set visibility='private',visibility_set_at=now() where id='00000000-0000-4000-8000-0000001445b3';
select is((select array(select jsonb_object_keys(document) order by 1) from public.public_workspace_cards where workspace_id='00000000-0000-4000-8000-0000001445b3'),
 array['address','host_type','name','test'],'the short card of a test business says that it is one');
update public.workspaces set environment='prod' where id='00000000-0000-4000-8000-0000001445b3';
select ok((select not document ? 'test' from public.public_workspace_cards where workspace_id='00000000-0000-4000-8000-0000001445b3'),'a business that is made real loses the mark');
update public.workspaces set environment='dev' where id='00000000-0000-4000-8000-0000001445b3';
select is((select document->'test' from public.public_workspace_cards where workspace_id='00000000-0000-4000-8000-0000001445b3'),'true'::jsonb,'a business that becomes a test says so at once');
select * from finish();
rollback;
