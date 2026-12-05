-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; two new functions; the timetable's commands keep their signatures and bodies)
--
-- #3636 (studio S7, PR 2): the planner's change set. A week is planned as a draft and published at once:
--   * session_change_sets: a business's drafts, each an ordered list of changes to the timetable -- an entry made or
--     changed (kind 'entry'), or one date of an entry moved, restaffed, cancelled or given back (kind 'exception'),
--     each with the revision of the entry it was planned on. Read by whoever manages the services; written by the two
--     commands only. A draft never reaches the timetable, the sessions or anyone who books.
--   * session_change_set_save: replaces a draft whole, over the revision read (a new draft when no id is given).
--   * session_change_set_publish: applies the draft's changes in their order through session_entry_save and
--     session_exception_save, in one transaction: all of them or none. A change refused (the entry changed since it
--     was planned, a room or a practitioner taken, a booked session touched) refuses the whole publication; the draft
--     stays as saved and the refusal keeps its own code, its message names the change (hint "item:<n>", from 1, then the refusal's own hint). Two
--     changes to one entry in one draft chain: the second is planned on the revision the first leaves.
--     A publication is kept on the draft with its request id: the same request again answers the same publication
--     (replayed) and changes nothing; a published draft is never published again.
-- Who may: whoever manages the services, with the sessions on (session_timetable_guard, 1074).
-- Refusals: DKO01 no such draft, a draft already published, a change the command cannot read (detail item_malformed,
-- hint item:<n>); DKO05 the draft changed since it was read; DKG11 no request id; the timetable's own refusals
-- (DKO01, DKO02, DKO05, DKO06) for a change, with its position.

create table public.session_change_sets (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  title text not null default '' check (char_length(title) <= 120),
  state text not null default 'draft' check (state in ('draft', 'published')),
  -- [{kind: entry, entry_id?, expected_revision?, entry: {...}} | {kind: exception, entry_id, expected_revision,
  --   recurrence_date, change: {...} | null}], in the order they are applied
  items jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 500),
  revision int not null default 1 check (revision >= 1),
  published_at timestamptz,
  published_request_id uuid,
  publish_outcome jsonb,
  check ((state = 'published') = (published_at is not null)),
  check ((state = 'published') = (published_request_id is not null)),
  check ((state = 'published') = (publish_outcome is not null)),
  unique (workspace_id, id)
);
select public.ensure_system_columns('session_change_sets');
-- read by whoever manages the services; written by the two commands only
select public.ensure_table_guards('public.session_change_sets', array['manageServices'], null);

-- The refusal of a change the publication cannot read: item_malformed, at its position.
create or replace function public.session_change_item_check(p_item jsonb, p_position int)
returns void language plpgsql immutable set search_path = public as $fn$
begin
  if jsonb_typeof(p_item) <> 'object'
     or coalesce(p_item ->> 'kind', '') not in ('entry', 'exception')
     or (p_item ->> 'kind' = 'entry' and (jsonb_typeof(p_item -> 'entry') is distinct from 'object'
         or ((p_item ->> 'entry_id') is not null and (p_item ->> 'expected_revision') is null)))
     or (p_item ->> 'kind' = 'exception' and ((p_item ->> 'entry_id') is null or (p_item ->> 'expected_revision') is null
         or (p_item ->> 'recurrence_date') is null
         or coalesce(jsonb_typeof(p_item -> 'change'), 'null') not in ('object', 'null'))) then
    raise exception 'change % of the draft cannot be read', p_position using errcode = 'DKO01',
          detail = 'item_malformed', hint = 'item:' || p_position;
  end if;
end;
$fn$;
revoke execute on function public.session_change_item_check(jsonb, int) from public, anon, authenticated;

-- A draft, new (p_set_id null) or replaced whole over the revision read.
create or replace function public.session_change_set_save(
  p_workspace_id uuid, p_set_id uuid, p_expected_revision int, p_title text, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  s public.session_change_sets;
  v_item jsonb;
  v_position bigint;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'a draft is a list of changes' using errcode = 'DKO01', detail = 'item_malformed';
  end if;
  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(p_items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
  end loop;
  if p_set_id is null then
    insert into public.session_change_sets (workspace_id, title, items)
    values (p_workspace_id, coalesce(p_title, ''), p_items)
    returning * into s;
  else
    select * into s from public.session_change_sets c
     where c.id = p_set_id and c.workspace_id = p_workspace_id for update;
    if s.id is null then
      raise exception 'no such draft' using errcode = 'DKO01', detail = 'set_unknown';
    end if;
    if s.state = 'published' then
      raise exception 'the draft is published' using errcode = 'DKO01', detail = 'set_published';
    end if;
    if s.revision is distinct from p_expected_revision then
      raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
    end if;
    update public.session_change_sets
       set title = coalesce(p_title, title), items = p_items, revision = revision + 1
     where id = s.id
    returning * into s;
  end if;
  return jsonb_build_object('set_id', s.id, 'revision', s.revision);
end;
$fn$;
revoke execute on function public.session_change_set_save(uuid, uuid, int, text, jsonb) from public, anon;
grant execute on function public.session_change_set_save(uuid, uuid, int, text, jsonb) to authenticated;

-- The draft published: its changes applied in order, all or none, once per request.
create or replace function public.session_change_set_publish(
  p_workspace_id uuid, p_set_id uuid, p_expected_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  s public.session_change_sets;
  v_item jsonb;
  v_position bigint;
  v_entry uuid;
  v_expected int;
  v_revisions jsonb := '{}'::jsonb;
  v_result jsonb;
  v_applied jsonb := '[]'::jsonb;
  v_outcome jsonb;
  v_state text;
  v_message text;
  v_detail text;
  v_hint text;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'a request id is required');
  end if;
  select * into s from public.session_change_sets c
   where c.id = p_set_id and c.workspace_id = p_workspace_id for update;
  if s.id is null then
    raise exception 'no such draft' using errcode = 'DKO01', detail = 'set_unknown';
  end if;
  if s.state = 'published' then
    if s.published_request_id = p_request_id then
      return s.publish_outcome || '{"replayed": true}'::jsonb;
    end if;
    raise exception 'the draft is published' using errcode = 'DKO01', detail = 'set_published';
  end if;
  if s.revision is distinct from p_expected_revision then
    raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
  end if;

  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(s.items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
    v_entry := (v_item ->> 'entry_id')::uuid;
    -- a second change to one entry is planned on the revision the first leaves
    v_expected := coalesce((v_revisions ->> v_entry::text)::int, (v_item ->> 'expected_revision')::int);
    begin
      if v_item ->> 'kind' = 'entry' then
        v_result := public.session_entry_save(p_workspace_id, v_entry, v_expected, v_item -> 'entry');
      else
        v_result := public.session_exception_save(p_workspace_id, v_entry, v_expected,
                                                  (v_item ->> 'recurrence_date')::date, v_item -> 'change');
      end if;
    -- the refusals of the timetable's commands, and a change whose values its table refuses
    exception when sqlstate 'DKO01' or sqlstate 'DKO02' or sqlstate 'DKO05' or sqlstate 'DKO06' or check_violation
                   or not_null_violation or foreign_key_violation or invalid_text_representation
                   or invalid_datetime_format or datetime_field_overflow then
      get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail,
                              v_hint = pg_exception_hint;
      -- the change's own code and detail; its position first in the hint, then the change's own hint (a day taken)
      raise exception 'change %: %', v_position, v_message using errcode = v_state, detail = v_detail,
            hint = 'item:' || v_position || coalesce(' ' || nullif(v_hint, ''), '');
    end;
    v_revisions := v_revisions || jsonb_build_object(v_result ->> 'entry_id', (v_result ->> 'revision')::int);
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'position', v_position, 'entry_id', v_result ->> 'entry_id', 'revision', (v_result ->> 'revision')::int));
  end loop;

  v_outcome := jsonb_build_object('set_id', s.id, 'revision', s.revision + 1, 'applied', v_applied);
  update public.session_change_sets
     set state = 'published', published_at = now(), published_request_id = p_request_id, publish_outcome = v_outcome,
         revision = revision + 1
   where id = s.id;
  return v_outcome;
end;
$fn$;
revoke execute on function public.session_change_set_publish(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.session_change_set_publish(uuid, uuid, int, uuid) to authenticated;

-- ── the export writes the drafts whole, to whoever manages the services ──
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_change_sets', 'manageServices');
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1092);
