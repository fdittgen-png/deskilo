-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_paper_in_country()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_papers jsonb;
begin
  if new.paper is null then
    return new;
  end if;
  v_papers := public.country_papers(new.country_code,
    (public.business_now(new.id) at time zone coalesce(nullif(new.timezone, ''), 'UTC'))::date) -> 'papers';
  if not v_papers ? new.paper then
    raise exception 'documents of this country are not printed on %', new.paper
      using errcode = '22023',
            detail = (select string_agg(p, ', ') from jsonb_array_elements_text(v_papers) p);
  end if;
  return new;
end;
$function$
