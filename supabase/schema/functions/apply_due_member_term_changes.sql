-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_due_member_term_changes(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c record;
  -- the members of whom a change met another run
  v_waits uuid[] := '{}';
  v_state text;
  v_reason text;
  v_n integer := 0;
begin
  for v_c in
    select c.id, c.member_id from public.member_term_changes c
     where c.state = 'scheduled' and c.due_on <= public.workspace_today(c.workspace_id)
       and ((p_workspace_id is null and not public.business_at_rest(c.workspace_id)) or c.workspace_id = p_workspace_id)
     order by c.workspace_id, c.due_on, c.released_at, c.seq
  loop
    -- the later changes of a member wait with the earlier one: a resume tried before its pause would be refused for good
    continue when v_c.member_id = any (v_waits);
    begin
      v_state := public.apply_member_term_change(v_c.id);
    exception when others then
      v_reason := left(sqlerrm, 300);
      perform set_config('deskilo.term_change_applying', '', true);
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      if public.billing_run_collided(sqlstate) then
        -- whoever asks for one business goes on to its invoices: they wait too, or they would be made with the terms of before
        if p_workspace_id is not null then raise; end if;
        raise log 'the change of terms % met another run and is left to the next (%)', v_c.id, sqlstate;
        v_waits := v_waits || v_c.member_id;
        continue;
      end if;
      update public.member_term_changes set state = 'refused', reason = v_reason
       where id = v_c.id and state = 'scheduled';
      begin
        perform public.tell_pause_called_off(v_c.id, null);
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        raise log 'the pause % was refused and its entry not written (%)', v_c.id, sqlstate;
      end;
      v_state := 'refused';
    end;
    if v_state in ('applied', 'refused') then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end;
$function$
