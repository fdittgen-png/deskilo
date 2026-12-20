-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_closure_days_v2(p_workspace_id uuid, p_days jsonb, p_source jsonb, p_apply boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_source text;
  v_year int;
  v_region text;
  v_coverage text;
  v_dates date[]; v_names text[]; v_keep boolean[]; v_locked text[];
  v_created int := 0; v_updated int := 0;
  v_days jsonb; v_removed jsonb; v_duplicates jsonb;
  v_last timestamptz;
begin
  -- Exactly the rule `closure_days` writes carry: the owner, or whoever
  -- holds workspaceSettings (#2137).
  if not (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'workspaceSettings')) then
    perform public.refuse('DKN01', null, 'only an owner may import closure days');
  end if;
  if not public.feature_effective(p_workspace_id, 'holidayImport') then
    perform public.refuse('DKG01', '{"feature": "holidayImport"}'::jsonb,
                          'holiday import is not enabled for this workspace');
  end if;
  if jsonb_typeof(p_days) is distinct from 'array'
     or jsonb_array_length(p_days) > 400 then
    perform public.refuse('DKG11', '{"field": "p_days", "reason": "list"}'::jsonb,
                          'p_days must be a list of at most 400 days');
  end if;

  -- The scope: which source, which year, which region.
  v_source := nullif(btrim(coalesce(p_source ->> 'source', '')), '');
  v_region := nullif(btrim(coalesce(p_source ->> 'region', '')), '');
  v_coverage := nullif(btrim(coalesce(p_source ->> 'coverage', '')), '');
  if jsonb_typeof(p_source) is distinct from 'object'
     or v_source is null or length(v_source) > 80
     or coalesce(length(v_region), 0) > 20
     or coalesce(length(v_coverage), 0) > 40
     or (case when jsonb_typeof(p_source -> 'year') = 'number'
              then (p_source ->> 'year')::numeric not between 1900 and 2200
              else true end) then
    perform public.refuse('DKG11', '{"field": "p_source", "reason": "scope"}'::jsonb,
                          'p_source must name its source, year and region');
  end if;
  v_year := (p_source ->> 'year')::int;
  if exists (select 1 from jsonb_array_elements(p_days) e
              where extract(year from (e ->> 'day')::date) <> v_year) then
    perform public.refuse('DKG11', jsonb_build_object('field', 'p_days', 'reason', 'year', 'year', v_year),
                          'every day must lie in the source year');
  end if;

  -- One row per date, the first one sent; a malformed date is refused by
  -- the cast, never guessed. `keep` is the owner's tick (default kept).
  select coalesce(array_agg(x.day order by x.day), '{}'),
         coalesce(array_agg(x.name order by x.day), '{}'),
         coalesce(array_agg(x.keep order by x.day), '{}')
    into v_dates, v_names, v_keep
    from (select distinct on ((e ->> 'day')::date)
                 (e ->> 'day')::date as day,
                 left(btrim(coalesce(e ->> 'name', '')), 200) as name,
                 coalesce((e ->> 'keep')::boolean, true) as keep
            from jsonb_array_elements(p_days) with ordinality as t(e, o)
           order by (e ->> 'day')::date, o) x;

  -- The later entries on a date already sent: named, never written.
  select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'key', d.name)
                            order by d.day, d.o), '[]'::jsonb)
    into v_duplicates
    from (select (e ->> 'day')::date as day,
                 left(btrim(coalesce(e ->> 'name', '')), 200) as name, o,
                 row_number() over (partition by (e ->> 'day')::date
                                    order by o) as rn
            from jsonb_array_elements(p_days) with ordinality as t(e, o)) d
   where d.rn > 1;

  -- Invoiced months are SKIPPED and NAMED, voided invoices included
  -- (#1274): an import never changes a bill already issued.
  select coalesce(array_agg(distinct i.period), '{}')
    into v_locked
    from public.invoices i
   where i.workspace_id = p_workspace_id
     and i.period in (select distinct to_char(d, 'YYYY-MM')
                        from unnest(v_dates) d);

  -- The last time this scope was confirmed, before this call.
  select max(c.refreshed_at) into v_last
    from public.closure_days c
   where c.workspace_id = p_workspace_id
     and c.source = v_source and c.source_year = v_year
     and c.source_region is not distinct from v_region;

  select coalesce(jsonb_agg(jsonb_build_object(
           'day', h.day, 'key', h.name,
           'locked', to_char(h.day, 'YYYY-MM') = any (v_locked),
           'present', c.id is not null,
           'origin', case
              when c.id is null then 'new'
              when c.source is null then 'local'
              when c.source = v_source and c.source_year = v_year
                   and c.source_region is not distinct from v_region
                then case when c.reason = h.name then 'same' else 'changed' end
              else 'other' end,
           'previous', c.reason
         ) order by h.day), '[]'::jsonb)
    into v_days
    from unnest(v_dates, v_names) as h(day, name)
    left join public.closure_days c
      on c.workspace_id = p_workspace_id and c.day = h.day;

  -- The days of this scope the source no longer lists: named, kept.
  select coalesce(jsonb_agg(jsonb_build_object('day', c.day, 'key', c.reason)
                            order by c.day), '[]'::jsonb)
    into v_removed
    from public.closure_days c
   where c.workspace_id = p_workspace_id
     and c.source = v_source and c.source_year = v_year
     and c.source_region is not distinct from v_region
     and not (c.day = any (v_dates));

  if p_apply then
    insert into public.closure_days (workspace_id, day, reason, source,
                                     source_year, source_region,
                                     source_coverage, refreshed_at)
    select p_workspace_id, h.day, h.name, v_source, v_year, v_region,
           v_coverage, now()
      from unnest(v_dates, v_names, v_keep) as h(day, name, keep)
     where h.keep
       and not (to_char(h.day, 'YYYY-MM') = any (v_locked))
    on conflict (workspace_id, day) do nothing;
    get diagnostics v_created = row_count;

    -- A renamed day the owner kept takes the source's name.
    update public.closure_days c
       set reason = h.name, source_coverage = v_coverage, refreshed_at = now()
      from unnest(v_dates, v_names, v_keep) as h(day, name, keep)
     where c.workspace_id = p_workspace_id and c.day = h.day
       and c.source = v_source and c.source_year = v_year
       and c.source_region is not distinct from v_region
       and c.reason is distinct from h.name
       and h.keep
       and not (to_char(h.day, 'YYYY-MM') = any (v_locked));
    get diagnostics v_updated = row_count;

    -- Every other day of the scope the source still lists is confirmed.
    update public.closure_days c
       set source_coverage = v_coverage, refreshed_at = now()
      from unnest(v_dates, v_names) as h(day, name)
     where c.workspace_id = p_workspace_id and c.day = h.day
       and c.source = v_source and c.source_year = v_year
       and c.source_region is not distinct from v_region
       and c.reason = h.name
       and c.refreshed_at is distinct from now();
  end if;

  return jsonb_build_object('days', v_days,
                            'locked_months', to_jsonb(v_locked),
                            'created', v_created,
                            'updated', v_updated,
                            'removed', v_removed,
                            'duplicates', v_duplicates,
                            'last_refreshed_at', v_last);
end;
$function$
