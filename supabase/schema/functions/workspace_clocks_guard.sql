-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clocks_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_why text;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      perform public.refuse('DKT02', '{"reason": "mark_stays"}', 'the mark that this business had a chosen date stays');
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    if new.workspace_id <> old.workspace_id then
      perform public.refuse('DKT02', '{"reason": "mark_stays"}', 'the mark that this business had a chosen date stays');
    end if;
    if (new.chosen_at, new.stands_at, new.moved_at, new.arrived, new.runs) is not distinct from (old.chosen_at, old.stands_at, old.moved_at, old.arrived, old.runs) then
      new.revision := old.revision;
      return new;
    end if;
    new.revision := old.revision + 1;
  end if;
  -- The row of the business is held: whoever makes it real at the same time waits, and then finds the mark.
  perform 1 from public.workspaces w where w.id = new.workspace_id for no key update;
  v_why := public.workspace_clock_refusal(new.workspace_id);
  if v_why = 'real' then
    perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'a real business always has real time');
  end if;
  if new.chosen_at is not null and (tg_op = 'INSERT' or (new.chosen_at, new.runs) is distinct from (old.chosen_at, old.runs)) then
    if v_why is not null then
      perform public.refuse('DKT02', jsonb_build_object('reason', v_why), 'this business can have no chosen date: ' || v_why);
    end if;
    if not public.workspace_clock_may(new.workspace_id) then
      perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner choose its date');
    end if;
  end if;
  return new;
end
$function$
