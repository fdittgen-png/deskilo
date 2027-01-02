-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.moved_values_refuse(p_workspace_id uuid, p_columns text[], p_groups jsonb, p_row jsonb, p_was jsonb, p_will jsonb, p_now jsonb, p_labels jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moved jsonb;
begin
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'field', m.first,
             'label', p_labels -> m.first,
             'changed_at', m.note -> 'at',
             'changed_by', case when 'community' = any (public.member_profile_purposes(p_workspace_id, (m.note ->> 'by')::uuid))
                                then nullif(public.account_display_name((m.note ->> 'by')::uuid), '') end,
             'also', m.also))
             || jsonb_build_object('now', p_row -> m.first) order by m.place)
    into v_moved
    from (select coalesce(p_groups ->> c.name, c.name) as first,
                 min(c.place) as place,
                 jsonb_object_agg(c.name, p_row -> c.name) filter (where p_groups ? c.name) as also,
                 -- of the values that moved, the one changed last
                 (array_agg(p_row -> 'value_changes' -> c.name order by p_row -> 'value_changes' -> c.name ->> 'at' desc nulls last)
                    filter (where p_was -> c.name is distinct from p_now -> c.name))[1] as note
            from unnest(p_columns) with ordinality c(name, place)
           group by 1
          having bool_or(p_was -> c.name is distinct from p_now -> c.name)
             and bool_or(p_will -> c.name is distinct from p_now -> c.name)) m;
  if v_moved is not null then
    raise exception 'the values were changed meanwhile' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'changed_meanwhile', 'fields', v_moved)::text;
  end if;
end;
$function$
