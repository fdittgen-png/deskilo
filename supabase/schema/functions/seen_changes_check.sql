-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.seen_changes_check(p_seen jsonb, p_changes jsonb, p_columns text[], p_groups jsonb, p_new boolean)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_problem text;
begin
  if coalesce(jsonb_typeof(p_changes), '') <> 'object' or p_changes = '{}'::jsonb then
    v_problem := 'changes_malformed';
  elsif coalesce(jsonb_typeof(p_seen), '') <> 'object' then
    v_problem := 'seen_malformed';
  else
    select k || '_unknown' into v_problem from jsonb_object_keys(p_changes) k where not (k = any (p_columns)) order by k limit 1;
    if v_problem is null then
      select k || '_not_changed' into v_problem from jsonb_object_keys(p_seen) k where p_new or not p_changes ? k order by k limit 1;
    end if;
    if v_problem is null and not p_new then
      select k || '_seen_missing' into v_problem from jsonb_object_keys(p_changes) k where not p_seen ? k order by k limit 1;
    end if;
    if v_problem is null and not p_new then
      select case when p_changes ? g.key then g.value else g.key end || '_missing' into v_problem
        from jsonb_each_text(p_groups) g where (p_changes ? g.key) <> (p_changes ? g.value) order by g.key limit 1;
    end if;
  end if;
  if v_problem is not null then
    raise exception 'the changed values are not valid: %', v_problem using errcode = 'DKX02', detail = v_problem;
  end if;
end;
$function$
