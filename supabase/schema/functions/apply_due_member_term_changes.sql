-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_due_member_term_changes(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_state text;
  v_reason text;
  v_n integer := 0;
begin
  for v_id in
    select c.id from public.member_term_changes c
     where c.state = 'scheduled' and c.due_on <= public.workspace_today(c.workspace_id)
       and ((p_workspace_id is null and not public.business_at_rest(c.workspace_id)) or c.workspace_id = p_workspace_id)
     order by c.workspace_id, c.due_on, c.released_at, c.seq
  loop
    begin
      v_state := public.apply_member_term_change(v_id);
    exception when others then
      v_reason := left(sqlerrm, 300);
      perform set_config('deskilo.term_change_applying', '', true);
      update public.member_term_changes set state = 'refused', reason = v_reason
       where id = v_id and state = 'scheduled';
      v_state := 'refused';
    end;
    if v_state in ('applied', 'refused') then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end;
$function$
