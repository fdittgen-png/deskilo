-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_member_term_change(p_change_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.member_term_changes;
  v_m public.members;
  v_last public.member_term_changes;
  v_today date;
  v_refusal text;
begin
  select * into v_c from public.member_term_changes where id = p_change_id;
  if v_c.id is null then return 'unknown'; end if;
  perform pg_advisory_xact_lock(hashtext(v_c.workspace_id::text));
  select * into v_c from public.member_term_changes where id = p_change_id for update;
  v_today := public.workspace_today(v_c.workspace_id);
  if v_c.state <> 'scheduled' or v_c.due_on > v_today then
    return v_c.state;
  end if;
  select * into v_m from public.members where id = v_c.member_id for update;
  select * into v_last from public.member_term_changes
   where member_id = v_c.member_id and kind = 'status' and state = 'applied'
   order by due_on desc, seq desc limit 1;
  -- the rules of an immediate change hold on the change's day, and a change
  -- applies only to a member in the state it starts from
  v_refusal := case
    when v_m.status in ('exited', 'tombstone') then 'the membership has ended'
    when v_c.kind = 'status' and v_m.is_owner then 'an owner hands the workspace over first'
    when v_c.kind = 'status' and v_c.to_status = 'paused' and v_m.status <> 'active' then 'the member is not active'
    when v_c.kind = 'status' and v_c.to_status = 'active' and v_m.status <> 'paused' then 'the member is not paused'
    when v_c.kind = 'status' and v_c.to_status = 'active'
         and (v_last.group_id is distinct from v_c.group_id or v_last.to_status <> 'paused')
      then 'the member was paused again since'
  end;
  if v_refusal is null then
    -- recorded first: what the member's row triggers (the credit rebalance)
    -- reads the terms with this change in force
    update public.member_term_changes
       set state = 'applied', applied_on = v_today,
           from_pct = case when kind = 'share' then coalesce(v_m.subscription_pct, 100) end,
           from_status = case when kind = 'status' then v_m.status end
     where id = p_change_id;
    begin
      perform set_config('deskilo.term_change_applying', 'on', true);
      if v_c.kind = 'share' then
        update public.members set subscription_pct = v_c.to_pct where id = v_c.member_id;
      else
        update public.members set status = v_c.to_status where id = v_c.member_id;
      end if;
      perform set_config('deskilo.term_change_applying', '', true);
    exception when others then
      perform set_config('deskilo.term_change_applying', '', true);
      -- another run in the way, or a server that ends the run, says nothing about the change: it stays as it was
      if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
      v_refusal := left(sqlerrm, 300);
    end;
  end if;
  if v_refusal is not null then
    update public.member_term_changes
       set state = 'refused', reason = v_refusal, applied_on = null
     where id = p_change_id;
    if v_c.kind = 'status' and v_c.to_status = 'paused' and v_c.group_id is not null then
      update public.member_term_changes
         set state = 'cancelled', reason = 'its pause was refused'
       where group_id = v_c.group_id and id <> p_change_id and state in ('pending', 'scheduled');
    end if;
    perform public.tell_pause_called_off(p_change_id, null);
    return 'refused';
  end if;
  -- an approved change's event already stands
  if v_c.event_id is null then
    perform public.record_applied_event(v_c.workspace_id,
      case when v_c.kind = 'share' then 'subscription_change' else 'member_status_change' end,
      -- whoever scheduled it; the member, when that person is gone
      coalesce(v_c.requested_by, v_c.member_id), v_c.member_id,
      jsonb_build_object('member_id', v_c.member_id, 'change_id', v_c.id,
        'before', case when v_c.kind = 'share' then to_jsonb(coalesce(v_m.subscription_pct, 100))
                       else to_jsonb(v_m.status) end,
        'after', case when v_c.kind = 'share' then to_jsonb(v_c.to_pct) else to_jsonb(v_c.to_status) end,
        'effective_on', v_c.due_on)
        || case when v_c.kind = 'status' and v_c.to_status = 'paused' then jsonb_build_object('until',
             (select e.due_on from public.member_term_changes e
               where e.group_id = v_c.group_id and e.id <> v_c.id and e.to_status = 'active' limit 1))
           else '{}'::jsonb end);
  end if;
  return 'applied';
end;
$function$
