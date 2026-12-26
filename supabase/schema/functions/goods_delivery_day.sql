-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_day(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_day date)
 RETURNS date
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_since date;
begin
  if p_day is null then
    return v_today;
  end if;
  v_since := public.goods_delivery_since(p_workspace_id, p_source_kind, p_source_id);
  if p_day > v_today or p_day < v_since then
    perform public.refuse('DKJ12', jsonb_build_object('day', p_day, 'reason', case when p_day > v_today then 'future' else 'before' end,
      'since', v_since), 'goods cannot have left on this day');
  end if;
  return p_day;
end
$function$
