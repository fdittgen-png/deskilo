-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_member_term_change(p_change_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.member_term_changes;
  v_n integer;
begin
  select * into v_c from public.member_term_changes where id = p_change_id;
  if v_c.id is null then raise exception 'unknown change' using errcode = '22023'; end if;
  if not public.has_permission(v_c.workspace_id, 'manageMembers') then
    raise exception 'not allowed to change memberships' using errcode = 'DKN01';
  end if;
  perform pg_advisory_xact_lock(hashtext(v_c.workspace_id::text));
  if v_c.state not in ('pending', 'scheduled') then
    raise exception 'only a change not yet applied is cancelled' using errcode = '55000';
  end if;
  if v_c.state = 'scheduled' and v_c.due_on <= public.workspace_today(v_c.workspace_id) then
    raise exception 'this change applies today' using errcode = '55000';
  end if;
  -- an invoice carries a waiting change it was issued after: its period
  -- starts on or after the change's date
  if exists (
    select 1 from public.member_term_changes c
      join public.invoices i on i.member_id = c.member_id
     where c.state = 'scheduled'
       and (c.id = p_change_id or (v_c.group_id is not null and c.group_id = v_c.group_id))
       and i.kind in ('subscription', 'full') and i.voided_at is null
       and i.issued_at >= c.released_at
       and to_date(i.period || '-01', 'YYYY-MM-DD') >= c.due_on
       -- and it is the change that period reads, not one a later change of
       -- the same date superseded
       and c.id = (select x.id from public.member_term_changes x
                    where x.member_id = c.member_id and x.kind = c.kind
                      and x.state in ('applied', 'scheduled')
                      and x.due_on <= to_date(i.period || '-01', 'YYYY-MM-DD')
                    order by x.due_on desc, x.released_at desc, x.seq desc limit 1)) then
    raise exception 'this change is already on an invoice — schedule a new one' using errcode = '55000';
  end if;
  update public.member_term_changes
     set state = 'cancelled', reason = 'cancelled'
   where state in ('pending', 'scheduled')
     and (id = p_change_id or (v_c.group_id is not null and group_id = v_c.group_id));
  get diagnostics v_n = row_count;
  perform public.tell_pause_called_off(p_change_id, (public.my_active_member(v_c.workspace_id)).id);
  return v_n;
end;
$function$
