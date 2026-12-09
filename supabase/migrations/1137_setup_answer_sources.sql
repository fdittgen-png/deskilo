-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on workspaces, four on workspace_setup_journeys, one trigger; the two journey functions restated, a
-- second save, save_setup_journey_v2, added beside the first)
--
-- #3703 (configuration C2, ADR 0054) -- every answer of the setup journey and every level remembers where it came from,
-- and "not sure yet" is kept:
--   * workspace_setup_journeys.answer_sources: question -> owner | kind | inferred | earlier. An answer with no source
--     is `earlier` (stored before sources existed). A record never stands here: the app reads a confirmed record
--     itself, so a file or a save cannot claim one.
--   * level_sources: process -> owner | kind | recommendation | earlier, the same way.
--   * undecided_answers: the questions answered "not sure yet"; their boolean, if any, is not an answer.
--   * catalogue_version: the questions-and-levels catalogue the journey was saved against (null: before 1137).
--   * workspaces.vat_regime_confirmed_at: when the VAT regime was last confirmed on its own editor. A save that sends
--     a new stamp confirms the regime as it then stands (the server writes its own time); a change of the regime by
--     any other write leaves it unconfirmed. A value equal to the default is confirmed like any other.
-- get_setup_journey answers the four new fields. save_setup_journey keeps its five arguments for an app of the last
-- release: it writes the answers and levels as before and keeps the stored sources, except for an answer or a level
-- whose value it changed, whose source is no longer known (it becomes `earlier`), and an undecided question it answered.
-- save_setup_journey_v2 writes the sources too.

alter table public.workspaces add column if not exists vat_regime_confirmed_at timestamptz;
-- audience: all row readers (when the business's own VAT regime was confirmed, no more than the regime beside it says)

create or replace function public.workspaces_vat_regime_confirmation()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'INSERT' then
    new.vat_regime_confirmed_at := null;
  elsif new.vat_regime_confirmed_at is distinct from old.vat_regime_confirmed_at
        and new.vat_regime_confirmed_at is not null then
    -- the editor's confirmation: the server's time, never the device's
    new.vat_regime_confirmed_at := now();
  elsif new.vat_regime is distinct from old.vat_regime then
    new.vat_regime_confirmed_at := null;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.workspaces_vat_regime_confirmation() from public, anon, authenticated;
drop trigger if exists workspaces_vat_regime_confirmation on public.workspaces;
create trigger workspaces_vat_regime_confirmation
  before insert or update of vat_regime, vat_regime_confirmed_at on public.workspaces
  for each row execute function public.workspaces_vat_regime_confirmation();

-- audience: all row readers (the journey's table is read only through get_setup_journey, by whoever configures)
alter table public.workspace_setup_journeys
  add column if not exists answer_sources jsonb not null default '{}'::jsonb,
  add column if not exists level_sources jsonb not null default '{}'::jsonb,
  add column if not exists undecided_answers text[] not null default '{}',
  add column if not exists catalogue_version int;
alter table public.workspace_setup_journeys
  drop constraint if exists workspace_setup_journeys_answer_sources_object,
  add constraint workspace_setup_journeys_answer_sources_object check (jsonb_typeof(answer_sources) = 'object'),
  drop constraint if exists workspace_setup_journeys_level_sources_object,
  add constraint workspace_setup_journeys_level_sources_object check (jsonb_typeof(level_sources) = 'object'),
  drop constraint if exists workspace_setup_journeys_catalogue_version_positive,
  add constraint workspace_setup_journeys_catalogue_version_positive check (catalogue_version is null or catalogue_version > 0);

-- Whether [p] is an object of key -> one of [p_allowed]; keys are lower-case words.
create or replace function public.setup_sources_valid(p jsonb, p_allowed text[])
returns boolean language sql immutable set search_path = public as $fn$
  select p is not null and jsonb_typeof(p) = 'object'
     and not exists (select 1 from jsonb_each(p) s
                      where jsonb_typeof(s.value) <> 'string' or s.key !~ '^[a-z][a-z_]*$'
                         or not ((s.value #>> '{}') = any (p_allowed)));
$fn$;
revoke execute on function public.setup_sources_valid(jsonb, text[]) from public, anon, authenticated;

-- restates 0554: 6 of 25 lines change
create or replace function public.get_setup_journey(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.workspace_setup_journeys;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', null, 'only someone who configures this workspace reads its setup answers');
  end if;
  select * into v from public.workspace_setup_journeys where workspace_id = p_workspace_id;
  if not found then
    return null;
  end if;
  return jsonb_build_object(
    'answers', v.answers,
    'levels', v.levels,
    'answer_sources', v.answer_sources,
    'level_sources', v.level_sources,
    'undecided_answers', to_jsonb(v.undecided_answers),
    'catalogue_version', v.catalogue_version,
    'version', v.version,
    'updated_at', v.updated_at,
    'updated_by_name', (select public.profile_full_name(p) from public.profiles p where p.id = v.updated_by));
end;
$fn$;
revoke execute on function public.get_setup_journey(uuid) from public, anon;
grant execute on function public.get_setup_journey(uuid) to authenticated;

-- The one write of a journey: [p_answer_sources], [p_level_sources] and [p_undecided] null keep what is stored, except
-- for what this save changes (an answer or a level of another value loses its source; an answered question is no
-- longer undecided). [p_catalogue_version] null keeps the stored one.
create or replace function public.setup_journey_write(
  p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version int, p_request_id uuid,
  p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[], p_catalogue_version int
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v public.workspace_setup_journeys;
  v_answer_sources jsonb;
  v_level_sources jsonb;
  v_undecided text[];
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', null, 'only someone who configures this workspace saves its setup answers');
  end if;
  if p_answers is null or jsonb_typeof(p_answers) <> 'object'
     or exists (select 1 from jsonb_each(p_answers) a
                 where jsonb_typeof(a.value) <> 'boolean' or a.key !~ '^[a-z][a-z_]*$') then
    perform public.refuse('DKN02', '{"field": "answers"}'::jsonb, 'setup answers are an object of question -> true or false');
  end if;
  if p_levels is null or jsonb_typeof(p_levels) <> 'object'
     or exists (select 1 from jsonb_each(p_levels) l
                 where jsonb_typeof(l.value) <> 'string' or l.key !~ '^[a-z][a-z_]*$'
                    or (l.value #>> '{}') !~ '^[a-z][a-z_]*$') then
    perform public.refuse('DKN02', '{"field": "levels"}'::jsonb, 'setup levels are an object of process -> level');
  end if;
  if p_answer_sources is not null
     and not public.setup_sources_valid(p_answer_sources, array['owner', 'kind', 'inferred', 'earlier']) then
    perform public.refuse('DKN02', '{"field": "answer_sources"}'::jsonb,
                          'an answer comes from the owner, a kind, an assumption or earlier');
  end if;
  if p_level_sources is not null
     and not public.setup_sources_valid(p_level_sources, array['owner', 'kind', 'recommendation', 'earlier']) then
    perform public.refuse('DKN02', '{"field": "level_sources"}'::jsonb,
                          'a level comes from the owner, a kind, a recommendation or earlier');
  end if;
  if p_undecided is not null and exists (select 1 from unnest(p_undecided) q where q is null or q !~ '^[a-z][a-z_]*$') then
    perform public.refuse('DKN02', '{"field": "undecided_answers"}'::jsonb, 'an undecided answer names a question');
  end if;
  if p_catalogue_version is not null and p_catalogue_version < 1 then
    perform public.refuse('DKN02', '{"field": "catalogue_version"}'::jsonb, 'a catalogue version is a positive number');
  end if;
  if p_request_id is null then
    perform public.refuse('DKN02', '{"field": "request_id"}'::jsonb, 'saving setup answers needs a request id');
  end if;

  -- The lock is the atomicity: the comparison and the write happen on the
  -- same row version, and a concurrent writer waits here.
  select * into v from public.workspace_setup_journeys
   where workspace_id = p_workspace_id for update;

  if found and v.last_request_id = p_request_id then
    return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
  end if;
  if (case when found then v.version end) is distinct from p_expected_version then
    raise exception using
      errcode = '40001',
      message = format('setup journey changed: the answers are at version %s, the save expected %s',
                       coalesce(case when found then v.version::text end, 'none'),
                       coalesce(p_expected_version::text, 'none'));
  end if;

  -- what a save that does not name sources keeps: the stored ones, less those of a value it changed
  v_answer_sources := coalesce(p_answer_sources, (
    select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb)
      from jsonb_each(coalesce(v.answer_sources, '{}'::jsonb)) s
     where (v.answers -> s.key) is not distinct from (p_answers -> s.key)));
  v_level_sources := coalesce(p_level_sources, (
    select coalesce(jsonb_object_agg(s.key, s.value), '{}'::jsonb)
      from jsonb_each(coalesce(v.level_sources, '{}'::jsonb)) s
     where (v.levels -> s.key) is not distinct from (p_levels -> s.key)));
  v_undecided := coalesce(p_undecided, (
    select coalesce(array_agg(q order by q), '{}')
      from unnest(coalesce(v.undecided_answers, '{}')) q
     where (v.answers -> q) is not distinct from (p_answers -> q)));

  if v.id is null then
    insert into public.workspace_setup_journeys
      (workspace_id, answers, levels, answer_sources, level_sources, undecided_answers, catalogue_version, version,
       last_request_id, updated_by, updated_at)
    values (p_workspace_id, p_answers, p_levels, v_answer_sources, v_level_sources, v_undecided, p_catalogue_version, 1,
            p_request_id, auth.uid(), now())
    on conflict on constraint workspace_setup_journeys_key do nothing
    returning * into v;
    if v.id is null then
      -- Another configurer saved between the read and the insert.
      raise exception using
        errcode = '40001',
        message = 'setup journey changed: someone else saved the answers first';
    end if;
  else
    update public.workspace_setup_journeys
       set answers = p_answers, levels = p_levels, answer_sources = v_answer_sources, level_sources = v_level_sources,
           undecided_answers = v_undecided, catalogue_version = coalesce(p_catalogue_version, v.catalogue_version),
           version = v.version + 1, last_request_id = p_request_id, updated_by = auth.uid(), updated_at = now()
     where id = v.id
    returning * into v;
  end if;
  return jsonb_build_object('version', v.version, 'updated_at', v.updated_at);
end;
$fn$;
revoke execute on function public.setup_journey_write(uuid, jsonb, jsonb, int, uuid, jsonb, jsonb, text[], int)
  from public, anon, authenticated;

-- restates 0554: the save of an app of the last release, through the one write; it names no source
create or replace function public.save_setup_journey(
  p_workspace_id uuid,
  p_answers jsonb,
  p_levels jsonb,
  p_expected_version int,
  p_request_id uuid
) returns jsonb language sql volatile security definer set search_path = public as $fn$
  select public.setup_journey_write(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    null, null, null, null);
$fn$;
revoke execute on function public.save_setup_journey(uuid, jsonb, jsonb, int, uuid) from public, anon;
grant execute on function public.save_setup_journey(uuid, jsonb, jsonb, int, uuid) to authenticated;

-- #3703: the save that names where each answer and level came from, and what is still undecided
create or replace function public.save_setup_journey_v2(
  p_workspace_id uuid,
  p_answers jsonb,
  p_levels jsonb,
  p_expected_version int,
  p_request_id uuid,
  p_answer_sources jsonb,
  p_level_sources jsonb,
  p_undecided text[],
  p_catalogue_version int
) returns jsonb language sql volatile security definer set search_path = public as $fn$
  select public.setup_journey_write(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    coalesce(p_answer_sources, '{}'::jsonb), coalesce(p_level_sources, '{}'::jsonb),
                                    coalesce(p_undecided, '{}'), p_catalogue_version);
$fn$;
revoke execute on function public.save_setup_journey_v2(uuid, jsonb, jsonb, int, uuid, jsonb, jsonb, text[], int)
  from public, anon;
grant execute on function public.save_setup_journey_v2(uuid, jsonb, jsonb, int, uuid, jsonb, jsonb, text[], int)
  to authenticated;

-- the confirmation stamp is a business's own history, never a template setting
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.vat_regime_confirmed_at', '{"entity":"identity","type":"date","portability":"never","absent":"inherit","reason":"when the owner last confirmed the VAT regime on its editor (#3703): history, never a setting","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1137);
