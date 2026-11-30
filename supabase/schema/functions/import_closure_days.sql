-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_closure_days(p_workspace_id uuid, p_days jsonb, p_apply boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_dates date[]; v_names text[]; v_locked text[];
  v_created int := 0; v_days jsonb;
begin
  -- Exactly the rule `closure_days` writes carry: the owner, or whoever
  -- holds workspaceSettings (#2137).
  if not (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'workspaceSettings')) then
    raise exception 'only an owner may import closure days'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'holidayImport') then
    raise exception 'holiday import is not enabled for this workspace'
      using errcode = '42501';
  end if;
  if jsonb_typeof(p_days) is distinct from 'array'
     or jsonb_array_length(p_days) > 400 then
    raise exception 'p_days must be a list of at most 400 days'
      using errcode = '22023';
  end if;

  -- One row per date (closure_days is unique per workspace and day); a
  -- malformed date is refused by the cast, never guessed.
  select coalesce(array_agg(x.day order by x.day), '{}'),
         coalesce(array_agg(x.name order by x.day), '{}')
    into v_dates, v_names
    from (select distinct on ((e->>'day')::date)
                 (e->>'day')::date as day,
                 left(btrim(coalesce(e->>'name', '')), 200) as name
            from jsonb_array_elements(p_days) e
           order by (e->>'day')::date) x;

  -- Invoiced months are SKIPPED and NAMED, voided invoices included
  -- (#1274): an import never changes a bill already issued.
  select coalesce(array_agg(distinct i.period), '{}')
    into v_locked
    from public.invoices i
   where i.workspace_id = p_workspace_id
     and i.period in (select distinct to_char(d, 'YYYY-MM')
                        from unnest(v_dates) d);

  select coalesce(jsonb_agg(jsonb_build_object(
           'day', h.day, 'key', h.name,
           'locked', to_char(h.day, 'YYYY-MM') = any (v_locked),
           'present', exists (select 1 from public.closure_days c
                               where c.workspace_id = p_workspace_id
                                 and c.day = h.day)
         ) order by h.day), '[]'::jsonb)
    into v_days
    from unnest(v_dates, v_names) as h(day, name);

  if p_apply then
    insert into public.closure_days (workspace_id, day, reason)
    select p_workspace_id, h.day, h.name
      from unnest(v_dates, v_names) as h(day, name)
     where not (to_char(h.day, 'YYYY-MM') = any (v_locked))
    on conflict (workspace_id, day) do nothing;
    get diagnostics v_created = row_count;
  end if;

  return jsonb_build_object('days', v_days,
                            'locked_months', to_jsonb(v_locked),
                            'created', v_created);
end
$function$
