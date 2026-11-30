-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_counts_alert(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t record;
  v_actor uuid;
  v_n integer := 0;
  v_k integer;
begin
  for t in
    select tk.id, tk.workspace_id, tk.due_on, pl.name
      from public.stock_count_tasks tk join public.stock_count_plans pl on pl.id = tk.plan_id
     where tk.state = 'open' and (p_workspace_id is null or tk.workspace_id = p_workspace_id)
       and public.feature_effective(tk.workspace_id, 'stockCycleCounts')
       and tk.due_on + (public.setting_value(tk.workspace_id, 'stock.cycle_count_overdue_days') #>> '{}')::integer
           < public.workspace_today(tk.workspace_id)
  loop
    select m.id into v_actor from public.members m
     where m.workspace_id = t.workspace_id and m.is_owner and m.status = 'active'
     order by m.joined_at, m.id limit 1;
    if v_actor is null then continue; end if;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (t.workspace_id, 'stock_count_overdue', 'created', v_actor, v_actor,
            jsonb_build_object('task', t.id, 'plan', t.name, 'due_on', t.due_on), 'applied')
    on conflict ((payload ->> 'task')) where type = 'stock_count_overdue' and not (payload ? 'ended') do nothing;
    get diagnostics v_k = row_count;
    v_n := v_n + v_k;
  end loop;
  return v_n;
end;
$function$
