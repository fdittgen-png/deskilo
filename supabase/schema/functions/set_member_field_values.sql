-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_field_values(p_member_id uuid, p_context text, p_answers jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_is_me boolean;
  v_key text;
  d public.workspace_field_definitions;
  v_answer jsonb;
  v_problem text;
  v_value_id uuid;
begin
  select m.workspace_id, (m.user_id = auth.uid()) into v_ws, v_is_me
    from public.members m where m.id = p_member_id;
  if v_ws is null then raise exception 'unknown member'; end if;
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not public.feature_effective(v_ws, 'customFields') then
    raise exception 'custom fields are off in this workspace';
  end if;
  if not (p_context = any(public.field_contexts())) then
    raise exception 'unknown context %', p_context;
  end if;
  -- Your own answers are yours; somebody else's need the permission that
  -- already governs reading and editing personal data.
  if not coalesce(v_is_me, false)
     and not public.has_permission(v_ws, 'viewPersonalData') then
    raise exception 'only the member, or whoever may see personal data';
  end if;

  for v_key in select jsonb_object_keys(coalesce(p_answers, '{}'::jsonb)) loop
    select * into d from public.workspace_field_definitions
     where workspace_id = v_ws and key = v_key and active
       and p_context = any(contexts);
    if not found then
      raise exception '% is not a question asked here', v_key;
    end if;
    v_answer := p_answers->v_key;
    v_problem := public.field_answer_problem(d.id, v_answer);
    if v_problem is not null then
      raise exception '%: %', v_key, v_problem;
    end if;

    insert into public.workspace_field_values
      (workspace_id, member_id, definition_id)
    values (v_ws, p_member_id, d.id)
    on conflict (member_id, definition_id) do update
      set text_value = null, integer_value = null, decimal_value = null,
          date_value = null, boolean_value = null
    returning id into v_value_id;

    update public.workspace_field_values set
      text_value = case when d.type in ('text', 'long_text', 'single_choice')
                        and jsonb_typeof(v_answer) = 'string'
                        then v_answer #>> '{}' end,
      integer_value = case when d.type = 'integer'
                           and jsonb_typeof(v_answer) = 'number'
                           then (v_answer #>> '{}')::bigint end,
      decimal_value = case when d.type = 'decimal'
                           and jsonb_typeof(v_answer) = 'number'
                           then (v_answer #>> '{}')::numeric end,
      date_value = case when d.type = 'date'
                        and jsonb_typeof(v_answer) = 'string'
                        then (v_answer #>> '{}')::date end,
      boolean_value = case when d.type = 'boolean'
                           and jsonb_typeof(v_answer) = 'boolean'
                           then (v_answer #>> '{}')::boolean end
     where id = v_value_id;

    delete from public.workspace_field_value_options where value_id = v_value_id;
    if d.type = 'multi_choice' and jsonb_typeof(v_answer) = 'array' then
      insert into public.workspace_field_value_options
        (workspace_id, value_id, option_id)
      select v_ws, v_value_id, o.id
        from public.workspace_field_options o
       where o.definition_id = d.id
         and o.key in (select jsonb_array_elements_text(v_answer));
    end if;
  end loop;

  -- Nothing required may be left unanswered once this member has been
  -- through the form: a save that silently skips a required question is
  -- how a form ends up with a rule nobody enforces.
  for d in select * from public.workspace_field_definitions
            where workspace_id = v_ws and active and required
              and p_context = any(contexts) loop
    if not exists (select 1 from public.workspace_field_values v
                    where v.member_id = p_member_id and v.definition_id = d.id
                      and (v.text_value is not null
                           or v.integer_value is not null
                           or v.decimal_value is not null
                           or v.date_value is not null
                           or v.boolean_value is not null
                           or exists (select 1
                                        from public.workspace_field_value_options o
                                       where o.value_id = v.id))) then
      raise exception '%: this question must be answered', d.key;
    end if;
  end loop;
end $function$
