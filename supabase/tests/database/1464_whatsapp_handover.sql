-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two people go on in WhatsApp from their conversation: who gets the number of the other one, the line that stays in the
-- conversation, and the question for a number. The same for a conversation of a business and one between two people.
begin;
select plan(51);

-- The people: a and b belong to the same business, c is a stranger to both, m is a member without an account.
create function pg_temp.id(p text) returns uuid language sql immutable as $$
 select ('00000000-0000-4000-8000-00000146' || lpad(p, 4, '0'))::uuid; $$;
create function pg_temp.actor(p text) returns void language sql as $$
 select set_config('request.jwt.claims', json_build_object('sub', pg_temp.id(p), 'role', 'authenticated')::text, true)::void; $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.id(s),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@handover.test','',now(),now(),now()
  from unnest(array['a1','b1','c1']) s;
update public.profiles set display_name = 'Person '||right(id::text,2)
 where id in (pg_temp.id('a1'), pg_temp.id('b1'), pg_temp.id('c1'));
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment)
values (pg_temp.id('f1'),'Handover house','FR','EUR','Europe/Paris',pg_temp.id('a1'),'dev');
update public.workspaces set feature_flags = coalesce(feature_flags,'{}'::jsonb) || '{"whatsappIntegration":true}' where id = pg_temp.id('f1');
insert into public.members(id,workspace_id,user_id,managed_name,is_owner,is_admin,status) values
 (pg_temp.id('a2'),pg_temp.id('f1'),pg_temp.id('a1'),'',true,true,'active'),
 (pg_temp.id('b2'),pg_temp.id('f1'),pg_temp.id('b1'),'',false,false,'active'),
 (pg_temp.id('d2'),pg_temp.id('f1'),null,'No account',false,false,'active');
insert into public.conversations(id,workspace_id,kind,title,created_by) values
 (pg_temp.id('e1'),pg_temp.id('f1'),'direct',null,pg_temp.id('a2')),
 (pg_temp.id('e2'),pg_temp.id('f1'),'group','Everybody',pg_temp.id('a2')),
 (pg_temp.id('e3'),pg_temp.id('f1'),'direct',null,pg_temp.id('a2'));
insert into public.conversation_participants(conversation_id,member_id) values
 (pg_temp.id('e1'),pg_temp.id('a2')),(pg_temp.id('e1'),pg_temp.id('b2')),
 (pg_temp.id('e2'),pg_temp.id('a2')),(pg_temp.id('e2'),pg_temp.id('b2')),(pg_temp.id('e2'),pg_temp.id('d2')),
 (pg_temp.id('e3'),pg_temp.id('a2')),(pg_temp.id('e3'),pg_temp.id('d2'));
insert into public.account_conversations(id,user_a,user_b) values
 (pg_temp.id('e4'),least(pg_temp.id('a1'),pg_temp.id('c1')),greatest(pg_temp.id('a1'),pg_temp.id('c1'))),
 (pg_temp.id('e5'),least(pg_temp.id('a1'),pg_temp.id('b1')),greatest(pg_temp.id('a1'),pg_temp.id('b1')));

-- What a caller gets, as text: a difference of one byte is a difference.
create function pg_temp.answer(p_kind text, p_conv text) returns text language sql as $$
 select public.whatsapp_handover_v1(p_kind, pg_temp.id(p_conv))::text; $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

set local role authenticated;
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1')::jsonb->>'state','mine_missing','without an own number the way leads to the own number first');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'state','mine_missing','the same between two people');
reset role;
update public.profiles set whatsapp = '+33611111111' where id = pg_temp.id('a1');

-- ── The number goes only to somebody its owner shows it to, and hidden and missing look the same ──
set local role authenticated;
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1')::jsonb,'{"state":"theirs_missing","number":""}'::jsonb,'no number: theirs_missing');
select set_config('t.missing', pg_temp.answer('conversation','e1'), true);
select set_config('t.missing_account', pg_temp.answer('account_conversation','e4'), true);
reset role;
update public.profiles set whatsapp = '+33622222222' where id = pg_temp.id('b1');
update public.profiles set whatsapp = '+33633333333' where id = pg_temp.id('c1');
set local role authenticated;
select pg_temp.actor('b1');
select public.set_visibility('contact_channels','nobody');
select pg_temp.actor('c1');
select public.set_visibility('contact_channels','my_spaces');
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1'),current_setting('t.missing'),'a hidden number answers byte for byte like a missing one');
select is(pg_temp.answer('account_conversation','e4'),current_setting('t.missing_account'),'shown to the own businesses only: a stranger gets the answer of a missing number');
select is(current_setting('t.missing_account'),current_setting('t.missing'),'and both kinds of conversation answer alike');
select pg_temp.actor('b1');
select public.set_visibility('contact_channels','my_spaces');
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1')::jsonb,'{"state":"ready","number":"+33622222222"}'::jsonb,'shown to the own businesses: a colleague gets it');
select is(pg_temp.answer('account_conversation','e5')::jsonb->>'number','+33622222222','the colleague gets it in the conversation of the two as well');
select throws_ok($$select public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e4'))$$,'DKN03','whatsapp unavailable','two who share no business: the choice never shows a number there, so no line either');
select is(pg_temp.answer('conversation','e3')::jsonb->>'state','theirs_missing','a member without an account has no number');
select is(pg_temp.answer('conversation','e2')::jsonb,'{"state":"not_two","number":""}'::jsonb,'a group is not two people');

-- ── Blocked, either way ──
select public.set_visibility('contact_channels','my_spaces');
select pg_temp.actor('b1');
select public.block_account(pg_temp.id('a1'));
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1'),current_setting('t.missing'),'blocked by the other one: the answer of a missing number');
select is(pg_temp.answer('account_conversation','e5'),current_setting('t.missing'),'and between two people');
select throws_ok($$select public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e5'))$$,'DKN03','whatsapp unavailable','no line while blocked');
select pg_temp.actor('b1');
select is(pg_temp.answer('conversation','e1'),current_setting('t.missing'),'who blocked gets the same answer');
select public.unblock_account(pg_temp.id('a1'));

-- ── Outsiders, assistants, unknown conversations ──
select pg_temp.actor('c1');
select throws_ok($$select pg_temp.answer('conversation','e1')$$,'DKN01','conversation unavailable','a stranger gets no answer for a conversation of a business');
select throws_ok($$select pg_temp.answer('account_conversation','e5')$$,'DKN01','conversation unavailable','nor for one between two others');
select throws_ok($$select pg_temp.answer('conversation','ee')$$,'DKN01','conversation unavailable','a conversation that does not exist is refused alike');
select throws_ok($$select pg_temp.answer('inquiry','e1')$$,'DKN02','unknown context','only the two kinds');
select throws_ok($$select public.whatsapp_handover_note_v1('conversation',pg_temp.id('e1'))$$,'DKN01','conversation unavailable','a stranger writes no line');
select throws_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'Your number?',gen_random_uuid())$$,'DKN01','conversation unavailable','a stranger asks nobody');
select set_config('request.jwt.claims',json_build_object('sub',pg_temp.id('a1'),'role','authenticated','client_id','assistant')::text,true);
select throws_ok($$select pg_temp.answer('conversation','e1')$$,'P0001',null,'an assistant is refused as it is for the messages');
select set_config('request.jwt.claims','{}',true);
select throws_ok($$select pg_temp.answer('conversation','e1')$$,'P0001','not authenticated','nobody signed in');
reset role;
select ok(not has_function_privilege('anon','public.whatsapp_handover_v1(text,uuid)','execute')
  and not has_function_privilege('anon','public.whatsapp_handover_note_v1(text,uuid)','execute')
  and not has_function_privilege('anon','public.whatsapp_ask_v1(text,uuid,text,uuid)','execute'),'nobody without a session calls them');
select ok(not has_function_privilege('authenticated','public.whatsapp_handover_pair(text,uuid)','execute'),'the function that names the other one is not for callers');

-- ── The business has switched WhatsApp off ──
update public.workspaces set feature_flags = coalesce(feature_flags,'{}'::jsonb) || '{"whatsappIntegration":false}' where id = pg_temp.id('f1');
set local role authenticated;
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1')::jsonb,'{"state":"off","number":""}'::jsonb,'switched off in the business: off, and no number');
select is(pg_temp.answer('account_conversation','e5')::jsonb->>'state','ready','between the two there is no switch');
select throws_ok($$select public.whatsapp_handover_note_v1('conversation',pg_temp.id('e1'))$$,'DKN03','whatsapp unavailable','no line where it is off');
reset role;
update public.workspaces set feature_flags = feature_flags || '{"whatsappIntegration":true}' where id = pg_temp.id('f1');

-- ── The line that stays ──
set local role authenticated;
select pg_temp.actor('b1');
select public.mark_conversation_read(pg_temp.id('e1'));
select pg_temp.actor('a1');
select is(public.whatsapp_handover_note_v1('conversation',pg_temp.id('e1')),true,'the line is written in a conversation of a business');
select is(public.whatsapp_handover_note_v1('conversation',pg_temp.id('e1')),false,'not a second time within ten minutes');
select is(public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e5')),true,'and between two people');
select is(public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e5')),false,'also there only once');
reset role;
select is((select count(*)::int from public.member_notes where conversation_id = pg_temp.id('e1')),1,'one line in the business');
select is((select n.notice->>'kind' || ' ' || (n.notice->>'actor_name') from public.member_notes n where n.conversation_id = pg_temp.id('e1')),'whatsapp Person a1','it says who, as a line of the app');
select is((select m.notice->>'kind' from public.account_messages m where m.conversation_id = pg_temp.id('e5')),'whatsapp','the same between two people');
select is((select count(*)::int from public.member_notes n where n.conversation_id = pg_temp.id('e1') and (n.notice::text || n.body) ~ '336')
  + (select count(*)::int from public.account_messages m where m.conversation_id = pg_temp.id('e5') and (m.notice::text || m.body) ~ '336'),0,'no number in the line');
set local role authenticated;
select pg_temp.actor('b1');
select is((select unread from public.my_conversations(pg_temp.id('f1'),true) where id = pg_temp.id('e1')),0,'the line is nothing unread for the other one');
select is((public.my_account_conversations()->0->>'unread')::int,0,'nor between two people');
select is(public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e5')),true,'the other one going on as well has a line of their own');
reset role;
select ok((select pg_get_triggerdef(g.oid) ~ 'whatsapp' from pg_trigger g where g.tgname = 'member_notes_push'),'the push of a message leaves the line out');
-- An hour later the line may stand again. The table keeps its dates by itself, so the old line is moved back here.
update public.member_notes set created_at = created_at - interval '1 hour' where conversation_id = pg_temp.id('e1');
set local role authenticated;
select pg_temp.actor('a1');
select is(public.whatsapp_handover_note_v1('conversation',pg_temp.id('e1')),true,'later it is written again');

-- ── Asking for a number ──
select throws_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'Your number?',gen_random_uuid())$$,'DKN03','whatsapp question not needed','nobody is asked for a number that is shown');
select pg_temp.actor('b1');
select public.set_visibility('contact_channels','nobody');
select pg_temp.actor('a1');
select throws_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'  ',pg_temp.id('77'))$$,'DKN02','empty message','a question has words');
select lives_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'Your number?',pg_temp.id('77'))$$,'the other one is asked');
select lives_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'Your number?',pg_temp.id('77'))$$,'the same request again is answered, not refused');
select throws_ok($$select public.whatsapp_ask_v1('conversation',pg_temp.id('e1'),'Again?',gen_random_uuid())$$,'DKN03','whatsapp already asked','once a week');
select throws_ok($$select public.whatsapp_ask_v1('account_conversation',pg_temp.id('e5'),'Again?',gen_random_uuid())$$,'DKN03','whatsapp already asked','and the pair counts, not the conversation');
reset role;
select is((select count(*)::int from public.member_notes where conversation_id = pg_temp.id('e1') and body = 'Your number?' and notice is null),1,'one ordinary message stands there');
select is((select count(*)::int from public.message_events where event = 'whatsapp_asked' and actor_user_id = pg_temp.id('a1')
  and detail::text !~ '336' and position(pg_temp.id('b1')::text in detail::text) = 0),1,'the record of it names neither a number nor the other person');
update public.message_events set created_at = now() - interval '8 days' where event = 'whatsapp_asked';
set local role authenticated;
select pg_temp.actor('a1');
select lives_ok($$select public.whatsapp_ask_v1('account_conversation',pg_temp.id('e5'),'After a week',gen_random_uuid())$$,'after a week it may be asked again, between two people too');
select ok(public.export_my_data(pg_temp.id('f1'))::text ~ 'whatsapp_asked','the own export holds the question');

select * from finish();
rollback;
