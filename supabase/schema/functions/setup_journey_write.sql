-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_journey_write(p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid, p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[], p_catalogue_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
