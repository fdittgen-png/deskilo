-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5153: a workspace conversation message is written once. The same request id
-- sent twice is one message and the same answer; two ids with the same words
-- are two messages; another sender's id is their own; an id used in another
-- conversation is refused; the released function still sends.
begin;
select plan(9);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000005153'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@message-once.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment)
values('00000000-0000-4000-8000-0000005153b1','Message once','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005153a1','dev');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005153c1','00000000-0000-4000-8000-0000005153b1','00000000-0000-4000-8000-0000005153a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000005153c2','00000000-0000-4000-8000-0000005153b1','00000000-0000-4000-8000-0000005153a2',false,false,'active');
insert into public.conversations(id,workspace_id,kind,title,created_by) values
 ('00000000-0000-4000-8000-0000005153d1','00000000-0000-4000-8000-0000005153b1','direct',null,'00000000-0000-4000-8000-0000005153c1'),
 ('00000000-0000-4000-8000-0000005153d2','00000000-0000-4000-8000-0000005153b1','group','Team','00000000-0000-4000-8000-0000005153c1');
insert into public.conversation_participants(conversation_id,member_id,is_admin,joined_at,left_at) values
 ('00000000-0000-4000-8000-0000005153d1','00000000-0000-4000-8000-0000005153c1',false,now()-interval '1 hour',null),
 ('00000000-0000-4000-8000-0000005153d1','00000000-0000-4000-8000-0000005153c2',false,now()-interval '1 hour',null),
 ('00000000-0000-4000-8000-0000005153d2','00000000-0000-4000-8000-0000005153c1',true,now()-interval '1 hour',null),
 ('00000000-0000-4000-8000-0000005153d2','00000000-0000-4000-8000-0000005153c2',false,now()-interval '1 hour',null);

create temporary table answers(label text primary key, id uuid) on commit drop;
grant all on answers to authenticated;

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000005153a1","role":"authenticated"}',true);
set local role authenticated;
do $$
begin
  insert into answers values
    ('first', public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d1','See you at nine','00000000-0000-4000-8000-0000005153e1')),
    ('again', public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d1','See you at nine','00000000-0000-4000-8000-0000005153e1')),
    ('other id', public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d1','See you at nine','00000000-0000-4000-8000-0000005153e2'));
end $$;
select is((select id from answers where label='again'),(select id from answers where label='first'),'the same request id twice answers the same message');
select is((select count(*) from public.member_notes where conversation_id='00000000-0000-4000-8000-0000005153d1' and body='See you at nine'),2::bigint,'the same request is one message, another id with the same words is another');
select is((select to_member_id from public.member_notes where id=(select id from answers where label='first')),'00000000-0000-4000-8000-0000005153c2'::uuid,'a direct message keeps its recipient');
select throws_ok($$select public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d2','Hello team','00000000-0000-4000-8000-0000005153e1')$$,
  'DKG07','request id already used for another conversation','an id already used in another conversation is refused');
select throws_ok($$select public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d2','Hello team',null)$$,
  'DKN02','request id required','a send without its request id is refused');

-- The other member, with the same request id: their own message.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000005153a2","role":"authenticated"}',true);
do $$
begin
  insert into answers values
    ('reply', public.send_conversation_message_v2('00000000-0000-4000-8000-0000005153d1','Nine works','00000000-0000-4000-8000-0000005153e1'));
end $$;
select isnt((select id from answers where label='reply'),(select id from answers where label='first'),'another sender''s request id is their own');
select is((select count(*) from public.member_notes where conversation_id='00000000-0000-4000-8000-0000005153d1'),3::bigint,'three messages in the conversation');

-- The released function still sends, without an id.
select isnt(public.send_conversation_message('00000000-0000-4000-8000-0000005153d2','From an older app'),null::uuid,'the released function still sends');
reset role;
select ok(not has_function_privilege('anon','public.send_conversation_message_v2(uuid,text,uuid)','execute'),'anonymous callers cannot send');

select * from finish();
rollback;
