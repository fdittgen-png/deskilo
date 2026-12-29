-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions and a column of the server; the policy of the public cards leaves out a business that moved away; an app of the last release does not ask, and reads the moved business as one at rest)
--
-- What this server says of a business it has let go: its members read where it is now, by their own sign-in, and are told once by push.
-- From the release on strangers see nothing of it any more: neither its public card, nor its free places, nor its dates in the calendar
-- feeds of its members. No row is taken away for that: the reads ask how the business rests, so a hand-back shows everything again.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── 1. where it is now ──────────────────────────────────────────────────────────────────────────────────────────────
-- Whether this server has let the business of the room [p_workspace_id] go.
create function public.business_moved_away(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.businesses_at_rest r where r.workspace_id = p_workspace_id and r.reason = 'moved_away')
$fn$;
revoke execute on function public.business_moved_away(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_away(uuid) is
  'Whether this server has let this business go to another one: then strangers read nothing of it here.';

-- For whoever is a member and has not left, paused or still waiting too. Never the release, nor what a code is compared with. A
-- stranger gets the same refusal for a business that moved, for one that did not and for a number nobody has.
create function public.business_moved_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.business_departures;
begin
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                                        and m.status <> 'exited') then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  if public.business_moved_away(p_workspace_id) then
    select d.* into v from public.business_departures d
     where d.ended_at is null and d.released_at is not null
       and d.business_id in (select w.id from public.workspaces w
                              where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  end if;
  if v.id is null then return '{"moved": false}'; end if;
  return jsonb_build_object('moved', true, 'name', v.to_label, 'address', v.to_address, 'country', v.to_country, 'key', v.to_key,
                            'server', v.to_server, 'moved_at', v.released_at);
end
$fn$;
revoke execute on function public.business_moved_v1(uuid) from public, anon;
grant execute on function public.business_moved_v1(uuid) to authenticated;
comment on function public.business_moved_v1(uuid) is
  'For members: whether this server has let their business go, and on which server it is since when.';

-- ── 2. what strangers no longer read ────────────────────────────────────────────────────────────────────────────────
-- The table of the cards is read directly too, without a sign-in, so its policy asks the card itself: a function open to everybody would
-- be one more door. The mark follows the rest: it goes with the release and comes back when the business is handed back.
alter table public.public_workspace_cards add column shown boolean not null default true;
revoke select (shown) on public.public_workspace_cards from public, anon, authenticated;
comment on column public.public_workspace_cards.shown is 'Whether strangers see the card: not once the business has moved to another server.';
alter policy published_cards on public.public_workspace_cards using (shown);

create function public.business_card_follows_the_move()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_business uuid := case when tg_op = 'DELETE' then old.workspace_id else new.workspace_id end;
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  -- the business rests, and its card is a copy this server keeps for strangers: the guard lets this one change pass
  perform set_config('deskilo.rest_lets', v_business::text, true);
  update public.public_workspace_cards c set shown = not public.business_moved_away(v_business)
   where c.workspace_id = v_business and c.shown = public.business_moved_away(v_business);
  perform set_config('deskilo.rest_lets', v_lets, true);
  return null;
end
$fn$;
revoke execute on function public.business_card_follows_the_move() from public, anon, authenticated;
comment on function public.business_card_follows_the_move() is 'Hides the public card of a business that has moved, and shows it again after a hand-back.';
create trigger business_card_follows_the_move after insert or update of reason or delete on public.businesses_at_rest
  for each row execute function public.business_card_follows_the_move();

-- The same gate for the functions that read a card.
create function public.public_card_shown(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.public_workspace_cards c where c.workspace_id = p_workspace_id)
     and not public.business_moved_away(p_workspace_id)
$fn$;
revoke execute on function public.public_card_shown(uuid) from public, anon, authenticated;
comment on function public.public_card_shown(uuid) is
  'Whether strangers see a public card of this business here: asked by every function that reads a card.';

select pg_temp.patch('public.public_workspace_listing()', array[
  [$a$   where not public.mcp_is_delegated()$a$,
  $a$   where not public.mcp_is_delegated()
     and public.public_card_shown(w.id)$a$]]);
select pg_temp.patch('public.space_host_roster(uuid)', array[
  [$a$     or not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace) then$a$,
  $a$     or not public.public_card_shown(p_workspace) then$a$]]);
select pg_temp.patch('public.request_public_workspace_profile(uuid)', array[
  [$a$not exists(select 1 from public.public_workspace_cards where workspace_id=p_workspace)$a$, $a$not public.public_card_shown(p_workspace)$a$]]);
select pg_temp.patch('public.start_space_inquiry_v1(uuid, text, uuid)', array[
  [$a$not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace)$a$, $a$not public.public_card_shown(p_workspace)$a$]]);
select pg_temp.patch('public.order_contact_suggestions_v1(uuid, uuid)', array[
  [$a$w.workspace_id = l.target_workspace_id$a$, $a$w.workspace_id = l.target_workspace_id and public.public_card_shown(w.workspace_id)$a$]]);
select pg_temp.patch('public.public_availability_read(uuid, timestamp with time zone, timestamp with time zone, text, integer)', array[
  [$a$public.feature_effective(w.id, 'publicListings');$a$,
  $a$public.feature_effective(w.id, 'publicListings') and not public.business_moved_away(w.id);$a$]]);
select pg_temp.patch('public.me_calendar_feed_read_v1(text)', array[
  [$a$       where case
$a$,
  $a$       where coalesce(x.i ->> 'business_id', '') not in (select r.workspace_id::text from public.businesses_at_rest r where r.reason = 'moved_away')
         and case
$a$]]);

-- ── 3. told once ────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.business_departures add column told_at timestamptz;
revoke select (told_at) on public.business_departures from public, anon, authenticated;
comment on column public.business_departures.told_at is 'When the members were told by push that the business has moved: once, never again.';

-- Hands the message to the push function. Letting go never fails because of it: without push nothing is sent.
create function public.business_moved_push(p_departure uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_cfg public.push_config;
begin
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then return; end if;
  perform net.http_post(url := v_cfg.functions_url || '/send-push', headers := public.push_delivery_headers(v_cfg.anon_key),
                        body := jsonb_build_object('departure_id', p_departure), timeout_milliseconds := 5000);
-- the request could not be queued: pg_net is missing or refuses it
exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value or insufficient_privilege then
  raise warning 'the members could not be told that their business has moved: %', sqlstate;
end
$fn$;
revoke execute on function public.business_moved_push(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_push(uuid) is 'Hands the message that a business has moved to the push function.';

-- Whom the push function tells, given out once. Nobody, when they were told already or the business is back.
create function public.business_moved_recipients_v1(p_departure uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_departures;
begin
  update public.business_departures set told_at = now()
   where id = p_departure and told_at is null and released_at is not null and ended_at is null
  returning * into v;
  if v.id is null then return null; end if;
  return jsonb_build_object('workspace_id', v.business_id, 'members', coalesce(
    (select jsonb_agg(m.id order by m.id) from public.members m
      where m.workspace_id = v.business_id and m.user_id is not null and m.status <> 'exited'), '[]'::jsonb));
end
$fn$;
revoke execute on function public.business_moved_recipients_v1(uuid) from public, anon, authenticated;
grant execute on function public.business_moved_recipients_v1(uuid) to service_role;
comment on function public.business_moved_recipients_v1(uuid) is
  'For the push function alone: the members to tell that their business has moved, given out once.';

select pg_temp.patch('public.business_move_let_go(text, jsonb)', array[
  [$a$  perform public.business_move_note('let_go',$a$,
  $a$  perform public.business_moved_push(v.id);
  perform public.business_move_note('let_go',$a$]]);

select public.set_deskilo_schema_version(1506);
