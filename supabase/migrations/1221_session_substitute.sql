-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one event type and its validation policy row; one session request operation; one command; no row of a person and
--  no session changes; an app of the last release never sends the new operation and reads the new type as unknown)
--
-- #5255 -- a practitioner asks for a substitute, from their own session of the day's roster.
--   * session_substitute_request_v1(workspace, session, request id, note): the caller must be the session's linked
--     practitioner (session_practitioners.member_id, as session_my_day_v1 reads "mine"), the session still scheduled
--     and not yet started, and the sessions feature on. It records one pending `session_substitute` event (asked by
--     the practitioner, about the practitioner) naming the session, its class, its times and the note, through
--     session_request_begin with the operation `substitute`: the same request id answers the first outcome, and
--     never sends twice. One open request per session: asked again with another request id, it is refused (`asked`).
--   * The session is never changed: whoever plans sessions (manageServices, who reads the request) decides it and,
--     accepting, changes the practitioner as today. The request is its own validation domain (a policy row seeded in
--     every business: one validation by an owner or an administrator, never the practitioner who asked); nothing
--     applies on a decision. An unanswered request expires as every pending request does.
-- Refusals: DKO14 unknown (no such session, or not the caller's), not_scheduled, started, asked, note; DKN01 the
-- sessions off; DKO10 a request id reused for another request.

-- ── 1. the event type on the two check constraints ──────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('session_substitute') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'session_substitute'));
    end if;
  end loop;
end
$types$;

-- ── 2. its row: a decision settles it, those who plan sessions read it ──────────────────────────────────────────────
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_substitute', true, '{manageServices}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- ── 3. its rule ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- the domain is never ungoverned: one validation by an owner or an administrator, seeded where a business has no rule
insert into public.validation_policies
  (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential)
select w.id, 'session_substitute', 1, true, false, 'admins', false
  from public.workspaces w
 where not exists (select 1 from public.validation_policies p
                    where p.workspace_id = w.id and p.event_type = 'session_substitute');

-- one open request per session
create unique index if not exists events_session_substitute_pending on public.events ((payload ->> 'session_id'))
  where type = 'session_substitute' and status = 'pending';

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute'));

-- ── 4. asking ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_session_id] a scheduled session not yet started whose practitioner is the caller; [p_note] what the planners
-- should know (at most 2000 characters, may be empty). Answers the pending request.
create or replace function public.session_substitute_request_v1(
  p_workspace_id uuid,
  p_session_id uuid,
  p_request_id uuid,
  p_note text
)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me uuid;
  v_s public.sessions;
  v_note text := btrim(coalesce(p_note, ''));
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  select s.* into v_s from public.sessions s
    join public.session_practitioners p on p.id = s.practitioner_id
   where s.workspace_id = p_workspace_id and s.id = p_session_id and p.member_id = v_me;
  -- anyone else is told there is no such session
  if v_me is null or v_s.id is null or p_request_id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  if char_length(v_note) > 2000 then
    perform public.refuse('DKO14', '{"reason": "note"}'::jsonb, 'the note is longer than 2000 characters');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'substitute',
    md5(concat_ws('|', auth.uid(), p_session_id, v_note)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.id = v_s.id for update;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_scheduled', 'state', v_s.state),
      'this session is no longer planned');
  end if;
  if v_s.starts_at <= now() then
    perform public.refuse('DKO14', '{"reason": "started"}'::jsonb, 'this session has already started');
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'session_substitute', 'submitted', v_me, v_me,
          jsonb_build_object('session_id', v_s.id,
                             'service', coalesce((select v.name from public.services v
                                                   where v.workspace_id = p_workspace_id and v.id = v_s.service_id), ''),
                             'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'note', v_note,
                             'request_id', p_request_id),
          'pending')
  on conflict ((payload ->> 'session_id')) where type = 'session_substitute' and status = 'pending' do nothing
  returning id into v_event;
  if v_event is null then
    perform public.refuse('DKO14', '{"reason": "asked"}'::jsonb, 'a substitute is already asked for this session');
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('session_id', v_s.id,
    'pending', true, 'event_id', v_event, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_substitute_request_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_substitute_request_v1(uuid, uuid, uuid, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1221);
