-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; one guard; one read; one command; no row changes; an app of the last release never calls the two
--  functions and reads the roster as before)
--
-- #5253 -- a short logistical note per session, written and read from the roster ("room changed", "bring mats").
--   * session_notes: at most one note per session, at most 500 characters. Who wrote it last and when are the row's
--     own system columns (modified_by_user, modified_datetime). It is a logistical note only: a client's health or case
--     belongs to the client records (#4182), which keep their own rule.
--   * Who reads and writes it: the roster's own rights. A holder of viewRoster whose linked practitioner gives the
--     session (session_practitioners.member_id, as session_my_day_v1 reads "mine"), or whoever books for any
--     practitioner (session_books_for_anyone: manageReservations or manageServices). The sessions feature on; an
--     assistant acting for a person is refused, as by every roster function. One guard, session_note_session, answers
--     for both functions. Directly, only whoever books for any practitioner reads the table; nobody writes it but the
--     command.
--   * session_note_v1: the note of a session of the roster (scheduled or completed), or none.
--   * session_note_write_v1: the note written again whole; an empty one removes it. Sent twice, the same note.
-- Refusals: DKN01 the sessions off, or neither viewRoster nor the booking rights; DKO14 unknown (no such session),
-- not_assigned (another practitioner's session, without the booking rights), note (longer than 500 characters).

-- ── 1. the note ─────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_notes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  body text not null,
  constraint session_notes_body_length check (char_length(body) between 1 and 500),
  unique (workspace_id, session_id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_notes');
select public.ensure_table_guards('public.session_notes', array['manageReservations', 'manageServices'], null);

-- the export writes the notes whole, to whoever manages the services, as the session's other rows
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_notes', 'manageServices');
-- END EXPORT TABLE ROWS

-- ── 2. who may: the roster's rights on this session ─────────────────────────────────────────────────────────────────
-- The session [p_session_id] of the roster when the caller may read and write its note; refused otherwise.
create or replace function public.session_note_session(p_workspace_id uuid, p_session_id uuid)
returns public.sessions language plpgsql stable security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_any boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
  select s.* into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or v_s.state not in ('scheduled', 'completed') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  if not v_any and not exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.id = v_s.practitioner_id
                                  and p.member_id = public.session_caller_member(p_workspace_id)) then
    perform public.refuse('DKO14', '{"reason": "not_assigned"}'::jsonb, 'this session is another practitioner''s');
  end if;
  return v_s;
end;
$fn$;
revoke execute on function public.session_note_session(uuid, uuid) from public, anon, authenticated;

-- The note of a session as the app reads it: its text, who wrote it last and when; nulls when there is none.
create or replace function public.session_note_answer(p_workspace_id uuid, p_session_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('session_id', p_session_id, 'note', n.body,
           'written_by', case when n.id is not null then public.account_display_name(n.modified_by_user) end,
           'written_at', n.modified_datetime)
    from (select 1) one
    left join public.session_notes n on n.workspace_id = p_workspace_id and n.session_id = p_session_id
$fn$;
revoke execute on function public.session_note_answer(uuid, uuid) from public, anon, authenticated;

-- ── 3. reading ──────────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_note_v1(p_workspace_id uuid, p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  v_s := public.session_note_session(p_workspace_id, p_session_id);
  return public.session_note_answer(p_workspace_id, v_s.id);
end;
$fn$;
revoke execute on function public.session_note_v1(uuid, uuid) from public, anon;
grant execute on function public.session_note_v1(uuid, uuid) to authenticated;

-- ── 4. writing ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_note] the whole note (trimmed); empty removes it. Answers the note as session_note_v1 does.
create or replace function public.session_note_write_v1(p_workspace_id uuid, p_session_id uuid, p_note text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_note text := btrim(coalesce(p_note, ''));
begin
  v_s := public.session_note_session(p_workspace_id, p_session_id);
  if char_length(v_note) > 500 then
    perform public.refuse('DKO14', '{"reason": "note"}'::jsonb, 'the note is longer than 500 characters');
  end if;
  if v_note = '' then
    delete from public.session_notes n where n.workspace_id = p_workspace_id and n.session_id = v_s.id;
  else
    insert into public.session_notes (workspace_id, session_id, body) values (p_workspace_id, v_s.id, v_note)
    on conflict (workspace_id, session_id) do update set body = excluded.body;
  end if;
  return public.session_note_answer(p_workspace_id, v_s.id);
end;
$fn$;
revoke execute on function public.session_note_write_v1(uuid, uuid, text) from public, anon;
grant execute on function public.session_note_write_v1(uuid, uuid, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1230);
