-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two people go on in WhatsApp from their conversation: who gets the number of the other one, the line that stays in the
-- conversation, and the question for a number. The same for a conversation of a business and one between two people.
begin;
select plan(110);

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
select is(pg_temp.answer('conversation','e1')::jsonb,'{"state":"theirs_missing","number":"","mine_shared":false,"mine_open":false,"asked":false}'::jsonb,'no number: theirs_missing');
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
select is(pg_temp.answer('conversation','e1')::jsonb - array['mine_shared','mine_open','asked'],'{"state":"ready","number":"+33622222222"}'::jsonb,'shown to the own businesses: a colleague gets it');
select is(pg_temp.answer('account_conversation','e5')::jsonb->>'number','+33622222222','the colleague gets it in the conversation of the two as well');
select throws_ok($$select public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e4'))$$,'DKN03','whatsapp unavailable','two who share no business: the choice never shows a number there, so no line either');
select is(pg_temp.answer('conversation','e3')::jsonb->>'state','theirs_missing','a member without an account has no number');
select is(pg_temp.answer('conversation','e2')::jsonb,'{"state":"not_two","number":"","mine_shared":false,"mine_open":false,"asked":false}'::jsonb,'a group is not two people');

-- ── Blocked, either way ──
select public.set_visibility('contact_channels','my_spaces');
select is(pg_temp.answer('conversation','e1')::jsonb->>'mine_open','true','who shows the number to the own businesses is told that a colleague sees it');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'mine_open','false','and that a stranger does not');
-- The answer of a missing number, for somebody who shows the own one: the number of b goes away for a moment.
reset role;
update public.profiles set whatsapp = '' where id = pg_temp.id('b1');
set local role authenticated;
select pg_temp.actor('a1');
select set_config('t.missing', pg_temp.answer('conversation','e1'), true);
reset role;
update public.profiles set whatsapp = '+33622222222' where id = pg_temp.id('b1');
set local role authenticated;
select pg_temp.actor('b1');
select public.block_account(pg_temp.id('a1'));
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1'),current_setting('t.missing'),'shut out by the other one: the answer of a missing number');
select is(pg_temp.answer('account_conversation','e5'),current_setting('t.missing'),'and between two people');
select throws_ok($$select public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e5'))$$,'DKN03','whatsapp unavailable','no line while shut out');
select pg_temp.actor('b1');
select is(pg_temp.answer('conversation','e1'),current_setting('t.missing'),'who shut the other one out gets the same answer');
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
select ok(not has_function_privilege('anon','public.whatsapp_handover_v1(text,uuid,uuid[])','execute')
  and not has_function_privilege('anon','public.whatsapp_handover_note_v1(text,uuid)','execute')
  and not has_function_privilege('anon','public.whatsapp_ask_v1(text,uuid,text,uuid)','execute'),'nobody without a session calls them');
select ok(not has_function_privilege('authenticated','public.whatsapp_handover_pair(text,uuid)','execute'),'the function that names the other one is not for callers');

-- ── The business has switched WhatsApp off ──
update public.workspaces set feature_flags = coalesce(feature_flags,'{}'::jsonb) || '{"whatsappIntegration":false}' where id = pg_temp.id('f1');
set local role authenticated;
select pg_temp.actor('a1');
select is(pg_temp.answer('conversation','e1')::jsonb - array['mine_shared','mine_open','asked'],'{"state":"off","number":""}'::jsonb,'switched off in the business: off, and no number');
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
-- The whole numbers, not their first digits: a line holds the time of now(), and 336 can stand in its microseconds.
select is((select count(*)::int from public.member_notes n where n.conversation_id = pg_temp.id('e1') and (n.notice::text || n.body) ~ '33611111111|33622222222')
  + (select count(*)::int from public.account_messages m where m.conversation_id = pg_temp.id('e5') and (m.notice::text || m.body) ~ '33611111111|33622222222'),0,'no number in the line');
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
  and detail::text !~ '33611111111|33622222222' and position(pg_temp.id('b1')::text in detail::text) = 0),1,'the record of it names neither a number nor the other person');
update public.message_events set created_at = now() - interval '8 days' where event = 'whatsapp_asked';
set local role authenticated;
select pg_temp.actor('a1');
select lives_ok($$select public.whatsapp_ask_v1('account_conversation',pg_temp.id('e5'),'After a week',gen_random_uuid())$$,'after a week it may be asked again, between two people too');
select ok(public.export_my_data(pg_temp.id('f1'))::text ~ 'whatsapp_asked','the own export holds the question');

-- ── The line counts in no unread number, also beside a message that does ──
reset role;
insert into public.member_notes(id,workspace_id,from_member_id,to_member_id,body,conversation_id)
values (pg_temp.id('91'),pg_temp.id('f1'),pg_temp.id('a2'),pg_temp.id('b2'),'One to read',pg_temp.id('e1'));
update public.conversation_participants set last_read_at = clock_timestamp() - interval '1 day' where conversation_id = pg_temp.id('e1');
update public.member_notes set created_at = now() - interval '2 days' where conversation_id = pg_temp.id('e1') and id <> pg_temp.id('91');
update public.member_notes set notice = null where conversation_id = pg_temp.id('e1') and notice is not null;
insert into public.member_notes(workspace_id,from_member_id,to_member_id,body,conversation_id,notice)
values (pg_temp.id('f1'),pg_temp.id('a2'),pg_temp.id('b2'),'Went on in WhatsApp',pg_temp.id('e1'),'{"kind":"whatsapp"}');
update public.installation_identity set roles = array['personal_home','workspace_host'];
create function pg_temp.unread(p_answer jsonb, p_conv text) returns int language sql as $$
 select (r ->> 'unread')::int from jsonb_array_elements(p_answer) r where r ->> 'context_id' = pg_temp.id(p_conv)::text; $$;
grant execute on all functions in schema pg_temp to authenticated;
set local role authenticated;
select pg_temp.actor('b1');
select public.set_visibility('contact_channels','my_spaces');
select is((select unread from public.my_conversations(pg_temp.id('f1'),true) where id = pg_temp.id('e1')),1,'the message counts and the line does not, in the list of a business');
select is(pg_temp.unread(public.my_workspace_inbox_v1() -> 'items','e1'),1,'nor in the inbox of the businesses');
select is(pg_temp.unread(public.my_inbox(),'e1'),1,'nor in the inbox of one server');
select is((select x from (select pg_temp.unread(public.my_account_inbox_v1() -> 'items','e5')) q(x)),1,'nor in the inbox of the account, where only the question after a week counts');
select public.mark_conversation_read(pg_temp.id('e1'));
select public.mark_conversation_unread(pg_temp.id('e1'));
select is((select unread from public.my_conversations(pg_temp.id('f1'),true) where id = pg_temp.id('e1')),1,'marked as unread it shows the last message again, with the line after it');
select pg_temp.actor('a1');
select is((select unread from public.my_conversations(pg_temp.id('f1'),true) where id = pg_temp.id('e1')),0,'and the own line is nothing unread for oneself');

-- ── A number shared with one person ──
-- a and c know each other only from Me: whatever they choose, neither can see the number of the other one.
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'state','theirs_missing','two who share no business see no number');
select pg_temp.actor('c1');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'c shares the number with a');
select is(pg_temp.answer('account_conversation','e4')::jsonb - 'number','{"state":"theirs_missing","mine_shared":true,"mine_open":true,"asked":false}'::jsonb,'c is told that it is shared, and that nothing is to be seen of a');
select is(public.my_whatsapp_shares_v1() -> 0 ->> 'name','Person a1','c finds a in the list');
select is(jsonb_array_length(public.export_my_personal_data_v1() -> 'account_whatsapp_shares'),1,'and in the own export');
select pg_temp.actor('a1');
select is(pg_temp.answer('account_conversation','e4')::jsonb - array['mine_shared','mine_open','asked'],'{"state":"ready","number":"+33633333333"}'::jsonb,'now a has the number of c');
select is(public.visible_account(pg_temp.id('c1'))::text ~ '336333','f','and nowhere else: the profile of c goes on without it');
select is(public.my_whatsapp_shares_v1(),'[]'::jsonb,'a shares nothing by that, and is not told in the list');
select is(public.whatsapp_handover_note_v1('account_conversation',pg_temp.id('e4')),true,'and the line can be written there');
select pg_temp.actor('c1');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),false),false,'c takes it back');
select pg_temp.actor('a1');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'state','theirs_missing','at once it is gone for a');
select pg_temp.actor('c1');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'shared once more');
select public.whatsapp_share_end_v1(pg_temp.id('a1'));
select is(public.my_whatsapp_shares_v1(),'[]'::jsonb,'and taken back from the list');
-- A question for the number shows with the one who is asked, until the number is shared.
select pg_temp.actor('a1');
select lives_ok($$select public.whatsapp_ask_v1('account_conversation',pg_temp.id('e4'),'Your number?',gen_random_uuid())$$,'a asks c');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'asked','false','who asked is not asked');
reset role;
select is((select count(*)::int from pg_locks where locktype = 'advisory' and granted
  and ((classid::bigint << 32) | objid::bigint) = hashtextextended('whatsapp_ask:'||least(pg_temp.id('a1'),pg_temp.id('c1'))::text||greatest(pg_temp.id('a1'),pg_temp.id('c1'))::text,0)),1,'a second tap from another device waits for the first: one lock for the two');
set local role authenticated;
select pg_temp.actor('c1');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'asked','true','c is asked');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'c shares');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'asked','false','and the question is answered');
-- A block ends the share, and who is shut out learns nothing of it: the three answers stay as they are, byte for byte.
create function pg_temp.told(p_conv text) returns text language sql as $$
 select pg_temp.answer('account_conversation', p_conv) || public.my_whatsapp_shares_v1()::text
   || (public.export_my_personal_data_v1() -> 'account_whatsapp_shares')::text || (public.export_my_personal_data_v1() -> 'account_blocks')::text; $$;
grant execute on function pg_temp.told(text) to authenticated;
select set_config('t.told', pg_temp.told('e4'), true);
select pg_temp.actor('a1');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'a shares with c as well');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),false),false,'and takes it back, so that c sees no number of a');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'and shares again');
select public.block_account(pg_temp.id('c1'));
select is(public.my_whatsapp_shares_v1(),'[]'::jsonb,'the own share of the one who shuts the other out is gone');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'number','','no number between two of whom one shut the other out');
select throws_ok($$select public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true)$$,'DKN03','whatsapp unavailable','and a shares nothing with somebody they shut out');
select pg_temp.actor('c1');
select is(pg_temp.told('e4'),current_setting('t.told'),'c reads the same in the conversation, in the list and in the export as before');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),false),false,'c takes it back as always');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'and shares as always');
select is(pg_temp.told('e4'),current_setting('t.told'),'and still reads the same');
reset role;
update public.message_events set created_at = now() - interval '8 days' where event = 'whatsapp_asked';
set local role authenticated;
do $$ begin perform public.send_account_message_v2(pg_temp.id('a1'),'An ordinary message',pg_temp.id('c1'),gen_random_uuid());
exception when others then perform set_config('t.message', sqlstate || sqlerrm, true); end $$;
do $$ begin perform public.whatsapp_ask_v1('account_conversation',pg_temp.id('e4'),'Your number?',gen_random_uuid());
exception when others then perform set_config('t.question', sqlstate || sqlerrm, true); end $$;
select is(current_setting('t.question'),current_setting('t.message'),'a question to somebody who shut the caller out is answered like an ordinary message');
select is(current_setting('t.message'),'DKN03recipient unavailable','which is what a message says there today');
select pg_temp.actor('a1');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'number','','nothing is given out by that');
select public.unblock_account(pg_temp.id('c1'));
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'state','theirs_missing','letting the other one in again does not bring the share back');
select pg_temp.actor('c1');
select is(pg_temp.told('e4'),current_setting('t.told'),'which c does not read either');
select is(public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true),true,'c shares anew');
select pg_temp.actor('a1');
select is(pg_temp.answer('account_conversation','e4')::jsonb->>'number','+33633333333','and now a has the number again');
select pg_temp.actor('c1');
-- Who may not share.
select throws_ok($$select public.whatsapp_share_v1('conversation',pg_temp.id('e1'),true)$$,'DKN01','conversation unavailable','a stranger shares nothing in a conversation of others');
select pg_temp.actor('a1');
select throws_ok($$select public.whatsapp_share_v1('conversation',pg_temp.id('e3'),true)$$,'DKN03','whatsapp unavailable','nor anybody with a member without an account');
select throws_ok($$select public.whatsapp_share_v1('conversation',pg_temp.id('e2'),true)$$,'DKN03','whatsapp unavailable','nor with a group');
reset role;
update public.account_conversations set request_state = 'pending', requested_by = pg_temp.id('a1') where id = pg_temp.id('e4');
update public.conversation_participants set left_at = now() where conversation_id = pg_temp.id('e2') and member_id = pg_temp.id('d2');
set local role authenticated;
select throws_ok($$select public.whatsapp_share_v1('account_conversation',pg_temp.id('e4'),true)$$,'DKN03','whatsapp unavailable','nor before the conversation is accepted');
select is(pg_temp.answer('conversation','e2')::jsonb->>'state','not_two','a group that has shrunk to two stays a group');
reset role;
select ok(not has_table_privilege('authenticated','public.account_whatsapp_shares','select,insert,update,delete')
  and not has_table_privilege('anon','public.account_whatsapp_shares','select'),'nobody reads the shares directly');

-- ── The words as they are now ──
insert into public.member_notes(id,workspace_id,from_member_id,to_member_id,body,conversation_id,no_forward) values
 (pg_temp.id('92'),pg_temp.id('f1'),pg_temp.id('b2'),pg_temp.id('a2'),'Free words',pg_temp.id('e1'),false),
 (pg_temp.id('93'),pg_temp.id('f1'),pg_temp.id('b2'),pg_temp.id('a2'),'Locked words',pg_temp.id('e1'),true),
 (pg_temp.id('94'),pg_temp.id('f1'),pg_temp.id('b2'),pg_temp.id('a2'),'Words from elsewhere',pg_temp.id('e2'),false);
set local role authenticated;
select pg_temp.actor('a1');
select is(public.whatsapp_handover_v1('conversation',pg_temp.id('e1'),array[pg_temp.id('92'),pg_temp.id('93'),pg_temp.id('94'),pg_temp.id('99')]) -> 'messages',
  jsonb_build_object(pg_temp.id('92'),'Free words'),'only what may go along comes back: nothing kept back, deleted or of another conversation');
reset role;
-- Between two people: words of their own, words brought from a conversation of the business, and those brought on once more.
insert into public.account_messages(id,conversation_id,author_id,body,forwarded_from) values
 (pg_temp.id('95'),pg_temp.id('e5'),pg_temp.id('b1'),'Own words',null),
 (pg_temp.id('96'),pg_temp.id('e5'),pg_temp.id('b1'),'Free words',jsonb_build_object('kind','member_note','message_id',pg_temp.id('92'))),
 (pg_temp.id('97'),pg_temp.id('e5'),pg_temp.id('a1'),'Free words',jsonb_build_object('kind','account_message','message_id',pg_temp.id('96')));
insert into public.account_messages(id,conversation_id,author_id,body)
select pg_temp.id('8'||n),pg_temp.id('e5'),pg_temp.id('b1'),'More words '||n from generate_series(1,6) n;
create function pg_temp.along(p_kind text, p_conv text, p_ids text[]) returns text language sql as $$
 select coalesce(string_agg(right(k,2),' ' order by k),'') from jsonb_object_keys(public.whatsapp_handover_v1(p_kind,pg_temp.id(p_conv),
   (select array_agg(pg_temp.id(i)) from unnest(p_ids) i)) -> 'messages') k; $$;
grant execute on all functions in schema pg_temp to authenticated;
set local role authenticated;
select is(pg_temp.along('account_conversation','e5',array['95','96','97']),'95 96 97','the business lets messages be passed on: all go along');
select is(pg_temp.along('account_conversation','e5',array['81','82','83','84','85','86']),'81 82 83 84 85 86','the last messages and the one the subject comes from are answered together');
reset role;
update public.workspaces set feature_flags = feature_flags || '{"messageForwarding":false}' where id = pg_temp.id('f1');
set local role authenticated;
select is(pg_temp.along('conversation','e1',array['92']),'','a business that passes nothing on keeps its own conversation back');
select is(pg_temp.along('account_conversation','e5',array['95','96','97']),'95','and what was brought from there between two people, also over a second step');
select throws_ok($$select public.whatsapp_may_go_along('{}'::jsonb)$$,'42501',null,'no caller asks about a single message');
reset role;
update public.workspaces set feature_flags = feature_flags || '{"messageForwarding":true}' where id = pg_temp.id('f1');

-- ── Erasing an account ──
set local role authenticated;
select pg_temp.actor('b1');
do $$ begin perform public.whatsapp_share_v1('conversation',pg_temp.id('e1'),true); end $$;
select is(jsonb_array_length(public.my_whatsapp_shares_v1()),1,'b shares with a');
reset role;
insert into public.account_whatsapp_shares(owner_id,shared_with) values (pg_temp.id('c1'),pg_temp.id('b1')),(pg_temp.id('b1'),pg_temp.id('c1'));
delete from auth.users where id = pg_temp.id('c1');
select is((select string_agg(right(owner_id::text,2)||'>'||right(shared_with::text,2),' ') from public.account_whatsapp_shares),'b1>a1','with an account every share goes, those of the person and those with the person');
select is((select count(*)::int from public.message_events where event = 'whatsapp_asked' and actor_user_id = pg_temp.id('c1')),0,'and no record of a question names the person');

select * from finish();
rollback;
