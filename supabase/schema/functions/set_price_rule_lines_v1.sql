-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_price_rule_lines_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_line jsonb;
  v_revision int;
  v_currency text;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  select coalesce(max(l.revision), 0) + 1 into v_revision from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id) = p_id;
  delete from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id) = p_id;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  for v_line in select * from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) loop
    insert into public.price_rule_lines (workspace_id, level_id, office_id, desk_id, seat_id, unit, from_units, to_units,
                                         mode, price_minor, currency, revision)
    values (p_workspace_id, case when p_kind = 'level' then p_id end, case when p_kind = 'office' then p_id end,
            case when p_kind = 'desk' then p_id end, case when p_kind = 'seat' then p_id end, v_line ->> 'unit',
            coalesce((v_line ->> 'from_units')::int, 1), (v_line ->> 'to_units')::int,
            coalesce(v_line ->> 'mode', 'per_unit'), (v_line ->> 'price_minor')::bigint, v_currency, v_revision);
  end loop;
end;
$function$
