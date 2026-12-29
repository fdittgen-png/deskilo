-- What the notes are held by: written into each file of answers, the same text in all of them.
-- Ids that read as numbers, so that a case can name a person or a thing.
create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00005622' || lpad(n::text, 4, '0'))::uuid
$f$;

-- One French business u(101) with p_flags switched on: u(1) owns it (member u(201)), u(2) and u(3) are its members u(202) and
-- u(203), u(4) belongs to no business. Each area adds what its own cases need.
create function pg_temp.a_business(p_flags jsonb) returns void language plpgsql as $f$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'person' || n || '@answers.test',
         '', now(), now(), now() from generate_series(1, 4) n;
  update public.profiles p set email = (select u.email from auth.users u where u.id = p.id), display_name = 'Person', company = 'Company', street = 'Street 1', postal_code = '75001', city = 'Paris',
         country_code = 'FR', legal_id = '12345678900012' where p.id in (select pg_temp.u(n) from generate_series(1, 4) n);
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id,
                                 legal_id, street, city, postal_code, address)
  values (pg_temp.u(101), 'Answers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), p_flags, 'vat_registered', 'FR40303265045',
          '30326504500014', 'Street 2', 'Paris', '75001', 'Street 2, 75001 Paris');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
         (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
         (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
end
$f$;

-- Runs one statement as the person p_user and gives its first value: what a case needs done before it asks.
create function pg_temp.act(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare
  v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

create temp table answers_asked (function text, name text, answer jsonb, refused text) on commit drop;

-- Asks public.<call> as the person p_user, signed in as the app is, and keeps what came under the name of the case.
create function pg_temp.ask(p_name text, p_user uuid, p_call text) returns jsonb language plpgsql as $f$
declare
  v_function text := split_part(p_call, '(', 1);
  v_answer jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  if (select bool_or(p.proretset) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_function) then
    execute 'select coalesce(jsonb_agg(to_jsonb(r)), ''[]'') from public.' || p_call || ' r' into v_answer;
  else
    execute 'select to_jsonb(public.' || p_call || ')' into v_answer;
  end if;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into answers_asked values (v_function, p_name, v_answer, null);
  -- Printed only for the tool that takes the notes; what stands here was made up by the test.
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'ANSWER|%', jsonb_build_object('function', v_function, 'case', p_name, 'answer', v_answer);
  end if;
  return v_answer;
exception when others then
  reset role;
  insert into answers_asked values (v_function, p_name, null, sqlstate || ' ' || sqlerrm);
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'REFUSED|% "%": % %', v_function, p_name, sqlstate, sqlerrm;
  end if;
  return null;
end
$f$;

-- What p_value at p_path does not keep of p_notes in the case p_name, one line each. p_at is the path with the number of
-- each element, so that one element of a list is found on its own. A name that is not noted is passed over.
create function pg_temp.answer_differs(p_notes jsonb, p_name text, p_path text, p_at text, p_value jsonb)
returns setof text language plpgsql as $f$
declare
  v_note jsonb := p_notes -> p_path;
  v_kind text := case jsonb_typeof(v_note) when 'string' then v_note #>> '{}' else v_note ->> 'kind' end;
  v_is text := case coalesce(jsonb_typeof(p_value), 'null') when 'string' then 'text' when 'boolean' then 'flag'
                 when 'array' then 'list' when 'null' then 'empty' else jsonb_typeof(p_value) end;
  v_below text := case p_path when '(answer)' then '' else p_path || '.' end;
  v_at text := case p_at when '(answer)' then '' else p_at || '.' end;
  v_name text;
  v_least int;
begin
  if v_note is null then return; end if;
  if v_is = 'empty' then
    if not coalesce(v_note -> 'empty' ? p_name, false) then
      return next format('%s: noted %s, came empty', p_at, v_kind);
    end if;
    return;
  end if;
  if v_kind not in (v_is, 'not known', 'several kinds') then
    return next format('%s: noted %s, came %s', p_at, v_kind, v_is);
    return;
  end if;
  if v_is = 'list' then
    v_least := coalesce((v_note -> 'least' ->> p_name)::int, 0);
    if jsonb_array_length(p_value) < v_least then
      return next format('%s: noted at least %s elements, came %s', p_at, v_least, jsonb_array_length(p_value));
    end if;
    return query select d from jsonb_array_elements(p_value) with ordinality e(value, n),
      pg_temp.answer_differs(p_notes, p_name, case p_path when '(answer)' then '' else p_path end || '[]',
                             case p_at when '(answer)' then '' else p_at end || '[' || n || ']', e.value) d;
  elsif v_is = 'object' then
    if p_notes ? (v_below || '*') then
      return query select d from jsonb_each(p_value) e,
        pg_temp.answer_differs(p_notes, p_name, v_below || '*', v_at || e.key, e.value) d
        where not p_notes ? (v_below || e.key);
    end if;
    for v_name in
      select substr(k, length(v_below) + 1) from jsonb_object_keys(p_notes) k
       where starts_with(k, v_below) and substr(k, length(v_below) + 1) !~ '[.*]|\[\]' and k <> '(answer)'
    loop
      if p_value ? v_name then
        return query select pg_temp.answer_differs(p_notes, p_name, v_below || v_name, v_at || v_name, p_value -> v_name);
      elsif not coalesce(p_notes -> (v_below || v_name) -> 'missing' ? p_name, false) then
        return next format('%s: noted, came without it', v_at || v_name);
      end if;
    end loop;
  end if;
end
$f$;

-- One test for each case of each noted function.
create function pg_temp.answers_hold() returns setof text language plpgsql as $f$
declare
  v record;
begin
  for v in
    select f.key as function, c.name, a.answer, a.refused, a.function is not null as asked, f.value -> 'paths' as paths
      from answer_notes cross join jsonb_each(notes) f
           cross join jsonb_array_elements_text(f.value -> 'cases') with ordinality c(name, n)
      left join answers_asked a on a.function = f.key and a.name = c.name
     order by f.key collate "C", c.n
  loop
    return next extensions.is(
      case when not v.asked then 'was not asked' when v.refused is not null then 'refused: ' || v.refused
           else (select string_agg(d, '; ') from pg_temp.answer_differs(v.paths, v.name, '(answer)', '(answer)', v.answer) d) end,
      null, format('%s, "%s": every noted name is there, of its kind', v.function, v.name));
  end loop;
end
$f$;
