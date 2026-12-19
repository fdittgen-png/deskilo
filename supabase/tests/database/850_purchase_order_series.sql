-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5002: a purchase order is numbered by its own series when it is sent; a draft has none; a number never changes;
-- the assistant's numbering plan takes the series while the business makes purchase orders. Rolled back.
begin;
select plan(9);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values ('00000000-0000-4000-8000-0000050020a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated',
        'po-series@deskilo.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags)
values ('00000000-0000-4000-8000-0000050020b1','PO series','FR','EUR','Europe/Paris',
        '00000000-0000-4000-8000-0000050020a1','dev','{"purchases": true, "purchaseOrders": true}'),
       ('00000000-0000-4000-8000-0000050020b2','No PO','FR','EUR','Europe/Paris',
        '00000000-0000-4000-8000-0000050020a1','dev','{"purchases": true, "purchaseOrders": false}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000050020c1','00000000-0000-4000-8000-0000050020b1','00000000-0000-4000-8000-0000050020a1',true,true,'active');
insert into public.suppliers(id,workspace_id,supplier_number,name)
values ('00000000-0000-4000-8000-0000050020d1','00000000-0000-4000-8000-0000050020b1','S-1','Papeterie du Port');
insert into public.purchase_orders(id,workspace_id,year,number,supplier_id,currency,created_by_member_id) values
 ('00000000-0000-4000-8000-0000050020e1','00000000-0000-4000-8000-0000050020b1',2026,1,'00000000-0000-4000-8000-0000050020d1','EUR','00000000-0000-4000-8000-0000050020c1'),
 ('00000000-0000-4000-8000-0000050020e2','00000000-0000-4000-8000-0000050020b1',2026,2,'00000000-0000-4000-8000-0000050020d1','EUR','00000000-0000-4000-8000-0000050020c1'),
 ('00000000-0000-4000-8000-0000050020e3','00000000-0000-4000-8000-0000050020b1',2026,3,'00000000-0000-4000-8000-0000050020d1','EUR','00000000-0000-4000-8000-0000050020c1');

create function pg_temp.number(p uuid) returns text language sql as $$
  select document_number from public.purchase_orders where id = p
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;

select is(pg_temp.number('00000000-0000-4000-8000-0000050020e1'), null, 'a draft has no number');
select is((select prefix from public.number_sequence_defaults('purchase_order')), 'PO-', 'the series starts as PO-');

update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print'
 where id = '00000000-0000-4000-8000-0000050020e1';
select matches(pg_temp.number('00000000-0000-4000-8000-0000050020e1'), '^PO-\d{4}-0001$',
               'sent, it takes the first number of its series');
update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'email'
 where id = '00000000-0000-4000-8000-0000050020e2';
select matches(pg_temp.number('00000000-0000-4000-8000-0000050020e2'), '^PO-\d{4}-0002$',
               'mailed, the next one: whichever way it is sent');
update public.purchase_orders set state = 'cancelled', cancelled_at = now(), cancel_reason = 'not needed'
 where id = '00000000-0000-4000-8000-0000050020e3';
select is(pg_temp.number('00000000-0000-4000-8000-0000050020e3'), null, 'a draft cancelled takes no number');

update public.purchase_orders set state = 'partly_received' where id = '00000000-0000-4000-8000-0000050020e1';
select matches(pg_temp.number('00000000-0000-4000-8000-0000050020e1'), '^PO-\d{4}-0001$',
               'received in part, it keeps its number');
select is(pg_temp.err($$update public.purchase_orders set document_number = 'X-1'
                        where id = '00000000-0000-4000-8000-0000050020e2'$$), 'DKX11',
          'a number once drawn is never changed');

select is(public.setup_numbering_plan('00000000-0000-4000-8000-0000050020b1', '{"journal": "purchase_order", "prefix": "BC-"}')
            -> 'changes', '[{"field": "prefix", "from": "PO-", "to": "BC-"}]'::jsonb,
          'the assistant''s plan takes the series');
select is(pg_temp.err($$select public.setup_numbering_plan('00000000-0000-4000-8000-0000050020b2',
                          '{"journal": "purchase_order", "prefix": "BC-"}')$$), 'DKS02',
          'a business that makes no purchase orders is refused the series');

select * from finish();
rollback;
