-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table; one new column; three columns of client_records may be empty, in the rows an anonymising leaves, and one
--  more word its state may be; two new functions a person calls and four the server keeps to itself; the rules and the
--  erasure of a membership restated, five functions patched. An app of the last release reads and writes the client
--  records as before, but nothing of an archived one, and no new one for somebody who has erased their membership)
--
-- The business disposes of the client records it no longer keeps, after seeing what will go. A person does it; nothing
-- starts by a clock.
--
--   * client_record_disposal_preview_v1: what is due on a day of the business's own clock, today or later: the record, the
--     client, the policy with its version, the action, the day it is due and whether a hold stands against it; and apart,
--     to review, the records no policy disposes of, each with the reason. It shows no purpose and no content, and is
--     therefore no read of a record.
--   * Due is what reached the months of its policy, counted from the record's own date or from the last contact: the
--     latest of the record's creation, its last note and the end of the client's last session kept. While a session of
--     the client is still to come, the last contact has not been.
--   * A record is kept under the policy AND the version it names. Of an earlier version nothing but its number is kept, so
--     a policy that moved on does not dispose of the records of its earlier version: they are to review until someone
--     names a policy for the record again (client_record_update_v1), which takes it over to the version of now. That is the
--     one change an archived record takes, and only from whoever administers the records.
--   * client_record_disposal_run_v1: takes the previewed list and judges every record again, on today: what is held,
--     changed since, not due, to review or gone is left out and named. The others go by the action of their policy, each
--     in a part of its own, so that one that fails leaves nothing half done and stops no other.
--       anonymise  the record is gone as if erased: a free text cannot be made anonymous, so none is kept. In its place
--                  stands a row of its own, with the category, the policy and the day of creation, and nothing that says
--                  which record or client it came from.
--       erase      the record, its notes and its released holds are gone.
--       archive    the record is kept whole; no function changes it any more but in its policy.
--   * client_record_disposals keeps each act without content: the record's id, the client, the action, the policy with its
--     version, who, when and by which request; and, without a record, that a client's membership was erased. The consents and the list of who read stay as they are.
--   * Erasing a membership erases the client's records, whatever their policy says; a held one stays, marked, and is due
--     from the day its hold is released; until then nobody adds to it or changes it, not even its policy. The preview of the erasure says one fixed sentence to everyone.
--   * A note, a hold and a disposal of one record wait for each other, and so do a hold on the whole business and a run,
--     and a record created and the erasure of its client's membership: nobody writes a record of who has erased it.
-- Refusals: DKN01 the page is closed; DKO01 the day (day), the list (records), an archived record (record_archived);
-- DKG07, DKG31 a request id used for something else or by someone else.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. the record after its disposal, and the act that is kept ────────────────────────────────────────────────────────
-- an anonymised record has neither client, purpose nor author, and every other has all three
alter table public.client_records
  alter column member_id drop not null,
  alter column purpose drop not null,
  alter column author_member_id drop not null;
alter table public.client_records drop constraint client_records_state_check;
alter table public.client_records add constraint client_records_state_check check (state in ('active', 'archived', 'anonymised'));
alter table public.client_records add constraint client_records_anonymised
  check (case when state = 'anonymised' then num_nonnulls(member_id, purpose, author_member_id) = 0
              else num_nonnulls(member_id, purpose, author_member_id) = 3 end);
-- The stamp of a row that stands for an anonymised record would name the very moment of the act, and so the act: it is the
-- day of creation instead. The trigger runs after the system columns' own, by its name.
create or replace function public.client_record_anonymised_stamp()
returns trigger language plpgsql set search_path = public as $fn$
begin
  new.created_datetime := new.created_at;
  new.modified_datetime := new.created_at;
  return new;
end;
$fn$;
revoke execute on function public.client_record_anonymised_stamp() from public, anon, authenticated;
create trigger zzz_client_record_anonymised_stamp before insert on public.client_records
  for each row when (new.state = 'anonymised') execute function public.client_record_anonymised_stamp();

-- since when the client's membership is erased while a hold keeps the record: once released it is due, whatever its policy
-- audience: all row readers (no client is granted the table; it reaches nobody but through its functions)
alter table public.client_records add column erase_asked_at timestamptz;

-- One act of disposal: of which record and client, which action under which policy and version, or because the membership
-- was erased, by whom, when, by which request. No purpose and no content.
create table public.client_record_disposals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  -- null: the membership itself was erased, whatever records there were; kept of every erasure
  record_id uuid,
  member_id uuid not null,
  action text not null check (action in ('anonymise', 'erase', 'archive')),
  cause text not null check (cause in ('policy', 'membership_erasure')),
  retention_policy_id uuid,
  retention_policy_version integer,
  disposed_by_member_id uuid not null,
  disposed_at timestamptz not null default now(),
  -- null: the client erased their membership themselves, which is no request of the business
  request_id uuid,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  constraint client_record_disposals_record check (record_id is not null or cause = 'membership_erasure')
);
select public.ensure_system_columns('client_record_disposals');
create index client_record_disposals_member on public.client_record_disposals (workspace_id, member_id);

-- Nobody reads or writes the acts directly. The read policy names who oversees them, for the policy manifest; the grant is
-- taken back.
select public.ensure_table_guards('public.client_record_disposals', array['auditClientRecords']);
revoke select on public.client_record_disposals from authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('client_record_disposals', 'auditClientRecords');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('client_record_disposals', 'client_record_disposals', 'member_id', 'member');
-- END PERSONAL EXPORT ROWS

-- ── 2. what never changes, but in a disposal ──────────────────────────────────────────────────────────────────────────
-- A revision, a consent, a read, an export and an act are never changed; a record keeps its customer, author, category and
-- creation, an archived one everything but the policy it is kept under, and the row of an anonymised one everything; an
-- assignment is only ended, and a hold only released, once. Nothing is deleted but with its business or its customer's
-- row, and of a record whose client's membership is erased nothing changes any more. The one exception is a disposal: it names the record it is about in the setting deskilo.record_disposal, and only
-- that record, its notes and its holds may be deleted, or the record marked to go.
-- restates 1197
create or replace function public.client_record_rules()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_kept text[] := public.system_column_names();
  v_disposal boolean := tg_table_name in ('client_records', 'client_record_note_revisions', 'client_record_holds')
    and coalesce(current_setting('deskilo.record_disposal', true), '')
        = coalesce(to_jsonb(old) ->> case when tg_table_name = 'client_records' then 'id' else 'record_id' end, 'none');
begin
  if tg_op = 'DELETE' then
    -- only as part of removing the business or the customer's row, or in the disposal of the record, never on its own
    if pg_trigger_depth() > 1 or v_disposal then
      return old;
    end if;
    raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
  end if;
  -- each table's own columns are read only in its own branch: a row of another table has none of them
  if tg_table_name = 'client_records' then
    if (new.workspace_id, new.member_id, new.author_member_id, new.category, new.created_at)
         is not distinct from (old.workspace_id, old.member_id, old.author_member_id, old.category, old.created_at)
       and 'anonymised' not in (old.state, new.state)
       and ((new.erase_asked_at is null and old.erase_asked_at is null) or v_disposal)
       and (old.state = 'active' or v_disposal
            or (to_jsonb(new) - 'retention_policy_id' - 'retention_policy_version' - 'revision' - v_kept)
               is not distinct from (to_jsonb(old) - 'retention_policy_id' - 'retention_policy_version' - 'revision' - v_kept)) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_assignments' then
    if (to_jsonb(old) ->> 'ended_at') is null
       and (to_jsonb(new) - 'ended_at' - 'ended_by_member_id' - v_kept)
           is not distinct from (to_jsonb(old) - 'ended_at' - 'ended_by_member_id' - v_kept) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_holds' then
    if (to_jsonb(old) ->> 'released_at') is null
       and (to_jsonb(new) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept)
           is not distinct from (to_jsonb(old) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept) then
      return new;
    end if;
  end if;
  raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
end;
$fn$;
revoke execute on function public.client_record_rules() from public, anon, authenticated;
create trigger client_record_disposals_rules before update or delete on public.client_record_disposals
  for each row execute function public.client_record_rules();

-- ── 3. what is due ────────────────────────────────────────────────────────────────────────────────────────────────────
-- How every record of the business, or [p_record_id] alone, stands on [p_day]: verdict is due, not_due, or why a person has
-- to look at it (no_policy, policy_retired, policy_not_in_force, policy_changed, no_period). The preview and the run ask
-- this one question. The rows of anonymised records are not answered: they are nobody's.
create or replace function public.client_record_disposal_judge(p_workspace_id uuid, p_day date, p_record_id uuid default null)
returns table (record_id uuid, member_id uuid, category text, state text, created_at timestamptz, revision integer,
               note_revisions integer, policy_id uuid, policy_name text, policy_version integer, policy_version_now integer,
               action text, cause text, due_on date, verdict text, held boolean)
language sql stable security definer set search_path = public as $fn$
  select r.id, r.member_id, r.category, r.state, r.created_at, r.revision, n.revisions, p.id, p.name,
         r.retention_policy_version, p.version,
         case when r.erase_asked_at is not null then 'erase' else p.end_action end,
         case when r.erase_asked_at is not null then 'membership_erasure' else 'policy' end,
         d.due_on,
         case when r.erase_asked_at is not null then 'due'
              when p.id is null then 'no_policy'
              when p.retired_at is not null then 'policy_retired'
              when p.effective_from > p_day then 'policy_not_in_force'
              -- the terms of the version the record names are not kept, so those of now are not taken for them
              when p.version <> r.retention_policy_version then 'policy_changed'
              -- archived as its policy ends it: nothing is left to do
              when r.state = 'archived' and p.end_action = 'archive' then 'not_due'
              when p.period_months is null then 'no_period'
              when p.clock_start = 'last_contact' and s.to_come then 'not_due'
              when d.due_on <= p_day then 'due'
              else 'not_due' end,
         public.client_record_held(r.workspace_id, r.id)
    from public.client_records r
    join public.workspaces w on w.id = r.workspace_id
    left join public.retention_policies p on p.id = r.retention_policy_id and p.workspace_id = r.workspace_id
   cross join lateral (select count(*)::integer as revisions, max(x.written_at) as last_at
                         from public.client_record_note_revisions x where x.record_id = r.id) n
    -- the client's sessions kept: booked and not cancelled, in a session that is neither a draft, cancelled nor expired
   cross join lateral (select coalesce(bool_or(x.ends_at > now()), false) as to_come, max(x.ends_at) as last_end
                         from public.session_bookings b
                         join public.sessions x on x.workspace_id = b.workspace_id and x.id = b.session_id
                        where b.workspace_id = r.workspace_id and b.member_id = r.member_id
                          and b.state in ('booked', 'held', 'attended', 'no_show')
                          and x.state not in ('draft', 'cancelled', 'expired')) s
    -- days are counted in the business's own clock
   cross join lateral (select (coalesce(r.erase_asked_at,
                                        case when p.clock_start = 'last_contact' then greatest(r.created_at, n.last_at, s.last_end)
                                             else r.created_at end)
                               at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as start_on) c
   cross join lateral (select case when r.erase_asked_at is not null then c.start_on
                                   else (c.start_on + make_interval(months => p.period_months))::date end as due_on) d
   where r.workspace_id = p_workspace_id and (p_record_id is null or r.id = p_record_id)
     and r.state <> 'anonymised'
$fn$;
revoke execute on function public.client_record_disposal_judge(uuid, date, uuid) from public, anon, authenticated;

-- What is due on [p_day] (today when null, or a later day to look ahead) and, apart, what is to review, for the record
-- administrator: at most two hundred of each, which is what one run takes, and how many there are. What a hold keeps comes
-- last, so that it hides nothing that can go.
create or replace function public.client_record_disposal_preview_v1(p_workspace_id uuid, p_day date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  -- a technical size of one answer, not a choice of the business
  c_most constant integer := 200;
  v_today date;
  v_day date;
  v_answer jsonb;
begin
  perform public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  v_today := public.workspace_today(p_workspace_id);
  v_day := coalesce(p_day, v_today);
  if v_day < v_today then
    raise exception 'a preview is asked for today or a later day' using errcode = 'DKO01', detail = 'day';
  end if;
  with judged as (
    select j.*, j.verdict = 'due' as is_due,
           row_number() over (partition by j.verdict = 'due'
                              order by case when j.verdict = 'due' then j.held end, case when j.verdict = 'due' then j.due_on end,
                                       j.created_at, j.record_id) as place
      from public.client_record_disposal_judge(p_workspace_id, v_day) j where j.verdict <> 'not_due'),
  told as (
    select j.is_due, j.place,
           jsonb_build_object('record_id', j.record_id, 'member_id', j.member_id,
             'member_name', coalesce(nullif(public.account_display_name(m.user_id), ''),
                                     nullif(public.billing_party_display_name(m.id), '')),
             'category', j.category, 'state', j.state, 'created_at', j.created_at, 'revision', j.revision,
             'note_revisions', j.note_revisions, 'policy_id', j.policy_id, 'policy_name', j.policy_name,
             'policy_version', j.policy_version, 'held', j.held)
           || case when j.is_due then jsonb_build_object('action', j.action, 'cause', j.cause, 'due_on', j.due_on)
                   else jsonb_build_object('reason', j.verdict, 'policy_version_now', j.policy_version_now) end as told
      from judged j join public.members m on m.workspace_id = p_workspace_id and m.id = j.member_id
     where j.place <= c_most)
  select jsonb_build_object('today', v_today, 'day', v_day,
           'due', coalesce((select jsonb_agg(t.told order by t.place) from told t where t.is_due), '[]'::jsonb),
           'due_total', (select count(*) from judged j where j.is_due),
           'to_review', coalesce((select jsonb_agg(t.told order by t.place) from told t where not t.is_due), '[]'::jsonb),
           'to_review_total', (select count(*) from judged j where not j.is_due))
    into v_answer;
  return v_answer;
end;
$fn$;
revoke execute on function public.client_record_disposal_preview_v1(uuid, date) from public, anon;
grant execute on function public.client_record_disposal_preview_v1(uuid, date) to authenticated;

-- ── 4. the disposal ───────────────────────────────────────────────────────────────────────────────────────────────────
-- The one place that disposes: [p_action] done to the record [p_record], which the caller has locked and found free of a
-- hold, and the act kept. What the action opens is this record alone, and it is closed again before the act is written.
create or replace function public.client_record_dispose(
  p_record public.client_records, p_action text, p_cause text, p_by_member_id uuid, p_request_id uuid default null)
returns void language plpgsql volatile security definer set search_path = public as $fn$
begin
  perform set_config('deskilo.record_disposal', p_record.id::text, true);
  if p_action in ('erase', 'anonymise') then
    -- the notes and the released holds go with it, by their foreign keys
    delete from public.client_records where id = p_record.id;
    if p_action = 'anonymise' then
      -- a row under an id nobody is told; the creation as its day, for the hour would find it again in what was seen before
      insert into public.client_records (workspace_id, category, retention_policy_id, retention_policy_version, state, created_at)
      select w.id, p_record.category, p_record.retention_policy_id, p_record.retention_policy_version, 'anonymised',
             date_trunc('day', p_record.created_at at time zone z.name) at time zone z.name
        from public.workspaces w cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as name) z
       where w.id = p_record.workspace_id;
    end if;
  elsif p_action = 'archive' then
    update public.client_records set state = 'archived', revision = p_record.revision + 1 where id = p_record.id;
  else
    raise exception 'not an action of a retention policy' using errcode = 'DKX06', detail = 'terms';
  end if;
  perform set_config('deskilo.record_disposal', '', true);
  insert into public.client_record_disposals (workspace_id, record_id, member_id, action, cause, retention_policy_id,
                                              retention_policy_version, disposed_by_member_id, request_id)
  values (p_record.workspace_id, p_record.id, p_record.member_id, p_action, p_cause, p_record.retention_policy_id,
          p_record.retention_policy_version, p_by_member_id, p_request_id);
end;
$fn$;
revoke execute on function public.client_record_dispose(public.client_records, text, text, uuid, uuid) from public, anon, authenticated;

-- The record administrator disposes of the previewed records [p_records]: of each its record_id, revision, note_revisions
-- and policy_version as the preview gave them. The answer names every record once: done with its outcome, left_out with one
-- reason (changed, held, not_due, to_review, gone), or failed. It carries no content, so a repeat answers the first.
create or replace function public.client_record_disposal_run_v1(p_workspace_id uuid, p_request_id uuid, p_records jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  -- asked at every call, before the request is looked up: a right taken away refuses an answered request too
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(coalesce(p_records, 'null'::jsonb)::text);
  v_answer jsonb;
  v_whole boolean;
  v_today date := public.workspace_today(p_workspace_id);
  v_item record;
  v_member uuid;
  v_r public.client_records;
  v_j record;
  v_reason text;
  v_done jsonb := '[]'::jsonb;
  v_left jsonb := '[]'::jsonb;
  v_failed jsonb := '[]'::jsonb;
begin
  v_answer := public.request_begin(p_workspace_id, p_request_id, 'client_record_disposal_run', v_digest);
  if v_answer is not null then
    return v_answer || jsonb_build_object('replayed', true);
  end if;
  begin
    select count(*) between 1 and 200 and count(distinct x.record_id) = count(*)
           and bool_and(x.revision is not null and x.note_revisions is not null)
      into v_whole
      from jsonb_to_recordset(p_records) x(record_id uuid, revision integer, note_revisions integer, policy_version integer);
  exception when data_exception then
    v_whole := false;
  end;
  if v_whole is distinct from true then
    raise exception 'a disposal takes 1 to 200 records of a preview, each once' using errcode = 'DKO01', detail = 'records';
  end if;
  -- a hold on the whole business and a run wait for each other; two runs do not, but at a record
  perform pg_advisory_xact_lock_shared(hashtextextended('client_record_holds:' || p_workspace_id::text, 0));
  -- in one order, so that two runs over the same records never wait for each other crosswise
  for v_item in
    select * from jsonb_to_recordset(p_records) x(record_id uuid, revision integer, note_revisions integer, policy_version integer)
     order by x.record_id
  loop
    begin
      v_reason := null;
      -- the client's row before the record, in the order of the erasure of a membership, so that the two never wait for
      -- each other crosswise (the act that is kept refers to that row)
      select r.member_id into v_member from public.client_records r where r.id = v_item.record_id and r.workspace_id = p_workspace_id;
      perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = v_member for key share;
      select * into v_r from public.client_records r
       where r.id = v_item.record_id and r.workspace_id = p_workspace_id for update;
      if v_r.id is null or v_r.state = 'anonymised' then
        v_reason := 'gone';
      else
        -- asked after the lock, in a statement of its own: it sees what whoever held the record before did to it
        select * into v_j from public.client_record_disposal_judge(p_workspace_id, v_today, v_r.id);
        v_reason := case
          when v_r.revision <> v_item.revision or v_r.retention_policy_version is distinct from v_item.policy_version
               or (select count(*) from public.client_record_note_revisions n where n.record_id = v_r.id) <> v_item.note_revisions
            then 'changed'
          when public.client_record_held(p_workspace_id, v_r.id) then 'held'
          when v_j.verdict = 'due' then null
          when coalesce(v_j.verdict, 'not_due') = 'not_due' then 'not_due'
          else 'to_review' end;
      end if;
      if v_reason is null then
        perform public.client_record_dispose(v_r, v_j.action, v_j.cause, v_me, p_request_id);
        v_done := v_done || jsonb_build_object('record_id', v_r.id, 'outcome',
          case v_j.action when 'erase' then 'erased' when 'archive' then 'archived' else 'anonymised' end);
      else
        v_left := v_left || jsonb_build_object('record_id', v_item.record_id, 'reason', v_reason);
      end if;
    exception when integrity_constraint_violation or data_exception or transaction_rollback or lock_not_available
                or raise_exception or sqlstate 'DKO01' or sqlstate 'DKX06' then
      -- what a record, its rules or a lock can answer: this record's part is undone whole; why is not told, a message of
      -- the machine may carry content. A fault of the server beyond these ends the run, with nothing done
      v_failed := v_failed || jsonb_build_object('record_id', v_item.record_id, 'reason', 'failed');
    end;
  end loop;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_disposal_run', v_digest,
                               jsonb_build_object('day', v_today, 'done', v_done, 'left_out', v_left, 'failed', v_failed));
end;
$fn$;
revoke execute on function public.client_record_disposal_run_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.client_record_disposal_run_v1(uuid, uuid, jsonb) to authenticated;

-- ── 5. the erasure of a membership ────────────────────────────────────────────────────────────────────────────────────
-- The records of the member [p_member], whose membership is erased: each goes with its notes, whatever its policy says and
-- also where the feature is off; a held one stays and is marked, and is due once its hold is released.
create or replace function public.client_records_erase(p_workspace_id uuid, p_member uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.client_records;
begin
  perform pg_advisory_xact_lock_shared(hashtextextended('client_record_holds:' || p_workspace_id::text, 0));
  -- a record being created for this client is written before this, and goes too, or waits and finds that they have left
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  for v_r in select * from public.client_records r
              where r.workspace_id = p_workspace_id and r.member_id = p_member order by r.id for update loop
    if public.client_record_held(p_workspace_id, v_r.id) then
      perform set_config('deskilo.record_disposal', v_r.id::text, true);
      update public.client_records set erase_asked_at = coalesce(erase_asked_at, now()), revision = v_r.revision + 1 where id = v_r.id;
      perform set_config('deskilo.record_disposal', '', true);
    else
      perform public.client_record_dispose(v_r, 'erase', 'membership_erasure', p_member);
    end if;
  end loop;
  -- the erasure itself, by which a new record for this client is refused: their status alone also says that somebody left
  insert into public.client_record_disposals (workspace_id, member_id, action, cause, disposed_by_member_id)
  values (p_workspace_id, p_member, 'erase', 'membership_erasure', p_member);
end;
$fn$;
revoke execute on function public.client_records_erase(uuid, uuid) from public, anon, authenticated;

-- ── 6. the functions that write a record, or erase a membership ───────────────────────────────────────────────────────
-- restates 1107
CREATE OR REPLACE FUNCTION public.erase_my_membership(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- #3278: a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    raise exception 'privacy_self_service_off: file a rights request instead'
      using errcode = 'DKZ01';
  end if;
  if v_me.is_owner then
    raise exception 'an owner must hand the workspace over before leaving' using errcode = 'DKN01';
  end if;
  update public.reservations set status = 'cancelled'
   where member_id = v_me.id and status in ('reserved', 'checked_in');
  delete from public.member_notes where from_member_id = v_me.id;
  perform public.customer_addresses_erase(p_workspace_id, v_me.id);
  perform public.member_absences_erase(p_workspace_id, v_me.id);
  perform public.client_records_erase(p_workspace_id, v_me.id);
  -- #1912 — the answers this member gave to the workspace's own
  -- questions. Every one is personal (`field_answer_is_personal`); only
  -- a documented retention hold keeps one, stamped with its basis and
  -- expiry. The junction first: its rows point at the values about to
  -- go.
  update public.workspace_field_values v
     set held_until = now() + make_interval(days => h.retain_days),
         hold_basis = h.basis
    from public.workspace_field_retention_holds h
   where h.definition_id = v.definition_id
     and h.workspace_id = v.workspace_id
     and v.member_id = v_me.id
     and v.held_until is null;
  delete from public.workspace_field_value_options vo
   using public.workspace_field_values v
   where vo.value_id = v.id and v.member_id = v_me.id
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  delete from public.workspace_field_values v
   where v.member_id = v_me.id
     and public.field_answer_is_personal(v.member_id)
     and v.held_until is null;
  -- #3858: nothing scheduled for an erased membership fires
  update public.member_term_changes
     set state = 'cancelled', reason = 'the membership was erased'
   where member_id = v_me.id and state in ('pending', 'scheduled');
  perform set_config('deskilo.term_change_applying', 'on', true);
  perform set_config('deskilo.member_erasure', 'on', true);
  update public.members set status = 'exited', is_admin = false
   where id = v_me.id;
  perform set_config('deskilo.term_change_applying', '', true);
  if not exists (select 1 from public.members
                  where user_id = v_me.user_id and status = 'active') then
    update public.profiles
       set display_name = '', whatsapp = '', whatsapp_typed = '', status_text = '', address = '',
           vat_id = '', avatar_path = null,
           courtesy = '', first_name = '', last_name = '', company = '',
           street = '', postal_code = '', city = '', country_code = '', subdivision = '',
           phone = '', email = '', legal_id = ''
     where id = v_me.user_id;
    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;
end;
$function$;
revoke execute on function public.erase_my_membership(uuid) from public, anon;

do $patch$
declare
  v text;
begin
  -- a new record: the client's row is locked against the erasure of their membership, and read as the erasure left it
  v := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_create_v1(uuid, uuid, uuid, text, text, uuid)'::regprocedure),
    $a$  if public.client_record_access(p_workspace_id, p_member_id, p_category, null) is null then$a$,
    $b$  perform 1 from public.members c where c.workspace_id = p_workspace_id and c.id = p_member_id for share;
  -- in a statement after the lock, which sees the erasure it waited for; who left without erasing is no such client
  if exists (select 1 from public.members c join public.client_record_disposals d on d.workspace_id = c.workspace_id and d.member_id = c.id
              where c.workspace_id = p_workspace_id and c.id = p_member_id and c.status = 'exited'
                and d.record_id is null and d.cause = 'membership_erasure')
     or public.client_record_access(p_workspace_id, p_member_id, p_category, null) is null then$b$);
  if v is null then raise exception 'client_record_create_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;

  -- a change: of an archived record its policy alone, by whoever administers the records, and no other; naming the policy
  -- takes the record over to its version of now
  v := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_update_v1(uuid, uuid, uuid, integer, jsonb)'::regprocedure),
    $a$  if v_r.revision <> coalesce(p_expected_revision, -1) then$a$,
    $b$  if v_r.state = 'active' and v_r.erase_asked_at is null then
    -- an administrator without the right to write passed the door for an archived record only
    perform public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                 'this page is closed to you', 'this page is closed to you');
  -- a record a hold keeps after its client's membership was erased goes by the erasure and by no policy. The erasure
  -- locks the record for update, so whoever waited for it above reads the mark: the client's row needs no lock here
  elsif v_r.erase_asked_at is not null or not (v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')) then
    raise exception 'an archived record is no longer changed' using errcode = 'DKO01', detail = 'record_archived';
  end if;
  if v_r.revision <> coalesce(p_expected_revision, -1) then$b$);
  v := pg_temp.anchor_replace(v,
    $a$  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',$a$,
    $b$  -- whether a policy is named and nothing else asked: the one change an archived record takes
  v_policy_only boolean := case when jsonb_typeof(p_changes) = 'object'
                                then p_changes - 'retention_policy_id' = '{}'::jsonb
                                     and nullif(p_changes ->> 'retention_policy_id', '') is not null else false end;
  v_me uuid := public.command_actor(p_workspace_id,
                                    case when v_policy_only and public.has_permission(p_workspace_id, 'administerClientRecords')
                                         then 'administerClientRecords' else 'writeClientRecords' end, 'clientRecords',$b$);
  v := pg_temp.anchor_replace(v,
    $a$         retention_policy_version = case when v_policy.id is distinct from v_r.retention_policy_id then v_policy.version$a$,
    $b$         retention_policy_version = case when p_changes ? 'retention_policy_id' then v_policy.version$b$);
  if v is null then raise exception 'client_record_update_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;

  -- a note: the record is locked against a disposal, and read as the disposal left it
  v := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_note_write_v1(uuid, uuid, uuid, uuid, integer, text, text)'::regprocedure),
    $a$  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id;$a$,
    $b$  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id for key share;$b$);
  v := pg_temp.anchor_replace(v, $a$  if v_r.state <> 'active' then$a$,
    $b$  -- nor one that a hold keeps after its client's membership was erased: the lock above waited for the erasure
  if v_r.state <> 'active' or v_r.erase_asked_at is not null then$b$);
  if v is null then raise exception 'client_record_note_write_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;

  -- a hold: it waits for a disposal under way, and keeps nothing that is gone
  v := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_hold_place_v1(uuid, uuid, uuid, text)'::regprocedure),
    $a$  if p_record_id is not null
     and not exists (select 1 from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id) then
    raise exception 'not a client record of the business' using errcode = 'DKX07', detail = 'hold_record';
  end if;$a$,
    $b$  if p_record_id is null then
    perform pg_advisory_xact_lock(hashtextextended('client_record_holds:' || p_workspace_id::text, 0));
  else
    perform 1 from public.client_records r
      where r.id = p_record_id and r.workspace_id = p_workspace_id and r.state <> 'anonymised' for key share;
    if not found then
      raise exception 'not a client record of the business' using errcode = 'DKX07', detail = 'hold_record';
    end if;
  end if;$b$);
  if v is null then raise exception 'client_record_hold_place_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v;

  -- the preview of an erasure: one fixed sentence without a number, the same whether or not there is a record or a hold
  v := pg_temp.anchor_replace(pg_get_functiondef('public.preview_my_erasure(uuid)'::regprocedure),
    $a$      jsonb_build_object('store', 'custom_answers_under_hold', 'count',$a$,
    $b$      jsonb_build_object('store', 'client_records',
        'basis', 'the business keeps what it must keep by its own duty',
        'period', 'until that duty ends'),
      jsonb_build_object('store', 'custom_answers_under_hold', 'count',$b$);
  if v is null then raise exception 'preview_my_erasure is not as expected' using errcode = 'P0001'; end if;
  execute v;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1350);
