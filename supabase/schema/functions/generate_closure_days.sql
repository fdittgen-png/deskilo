-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.generate_closure_days(p_workspace_id uuid, p_country text, p_year integer, p_apply boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_locked text[]; v_created int := 0; v_days jsonb;
begin
  -- #2137 -- the Availability screen's permission, as closure_days asks.
  if not (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'workspaceSettings')) then
    raise exception 'only an owner may generate closure days'
      using errcode = '42501';
  end if;

  if p_apply then
    perform public.require_feature(p_workspace_id, 'publicHolidays');
  end if;
  select coalesce(array_agg(distinct i.period), '{}')
    into v_locked
    from public.invoices i
   where i.workspace_id = p_workspace_id
     and i.period in (select distinct to_char(h.day, 'YYYY-MM')
                        from public.public_holidays(p_country, p_year) h);

  select coalesce(jsonb_agg(jsonb_build_object(
           'day', h.day, 'key', h.key,
           'locked', to_char(h.day, 'YYYY-MM') = any (v_locked),
           'present', exists (select 1 from public.closure_days c
                               where c.workspace_id = p_workspace_id
                                 and c.day = h.day)
         ) order by h.day), '[]'::jsonb)
    into v_days
    from public.public_holidays(p_country, p_year) h;

  if p_apply then
    insert into public.closure_days (workspace_id, day, reason)
    select p_workspace_id, h.day, h.key
      from public.public_holidays(p_country, p_year) h
     where not (to_char(h.day, 'YYYY-MM') = any (v_locked))
       and not exists (select 1 from public.closure_days c
                        where c.workspace_id = p_workspace_id
                          and c.day = h.day);
    get diagnostics v_created = row_count;
  end if;

  return jsonb_build_object('days', v_days,
                            'locked_months', to_jsonb(v_locked),
                            'created', v_created);
end
$function$
