-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_series_save(p_workspace_id uuid, p_service_id uuid, p_series_id uuid, p_course jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.session_course_series;
  v_title text;
  v_occurrences int;
  v_price bigint;
  v_held int;
begin
  if p_series_id is not null then
    -- no key update: a booking under way holds the sessions and still has to point its enrolment at this course
    select * into c from public.session_course_series t
     where t.workspace_id = p_workspace_id and t.id = p_series_id and t.service_id = p_service_id for no key update;
    if c.id is null then
      raise exception 'no such course of this service' using errcode = 'DKO01', detail = 'course_series_unknown';
    end if;
  end if;
  if p_course is null then
    return c.id;
  end if;
  if jsonb_typeof(p_course) <> 'object' then
    raise exception 'the course cannot be read' using errcode = 'DKO01', detail = 'course_malformed';
  end if;
  v_title := btrim(p_course ->> 'title');
  if coalesce(char_length(v_title), 0) not between 1 and 120 then
    raise exception 'a course has a title of at most 120 characters' using errcode = 'DKO01', detail = 'course_title';
  end if;
  -- read as a number only once it looks like one
  v_occurrences := case when p_course ->> 'occurrences' ~ '^[0-9]{1,3}$' then (p_course ->> 'occurrences')::int end;
  if coalesce(v_occurrences, 0) not between 1 and 200 then
    raise exception 'a course has between 1 and 200 sessions' using errcode = 'DKO01', detail = 'course_occurrences';
  end if;
  v_price := case when p_course ->> 'price_minor' ~ '^[0-9]{1,15}$' then (p_course ->> 'price_minor')::bigint end;
  if v_price is null and p_course ->> 'price_minor' is not null then
    raise exception 'the price of a course is an amount, or left out' using errcode = 'DKO01', detail = 'course_price';
  end if;
  if c.id is null then
    insert into public.session_course_series (workspace_id, service_id, title, occurrences, price_minor)
    values (p_workspace_id, p_service_id, v_title, v_occurrences, v_price) returning * into c;
    return c.id;
  end if;
  if v_occurrences < c.occurrences then
    select count(*)::int into v_held from public.sessions s
     where s.workspace_id = p_workspace_id and s.course_series_id = c.id and s.state in ('scheduled', 'completed')
       and (s.starts_at <= public.business_now(p_workspace_id)
            or exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled'));
    if v_occurrences < v_held then
      raise exception 'the course has % sessions already held or booked', v_held using errcode = 'DKO01',
            detail = 'course_occurrences_held', hint = v_held::text;
    end if;
  end if;
  update public.session_course_series
     set title = v_title, occurrences = v_occurrences, price_minor = v_price
   where id = c.id;
  return c.id;
end;
$function$
