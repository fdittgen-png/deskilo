-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_switch(p_workspace_id uuid, p_member uuid, p_employed boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t public.employment_terms;
begin
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'owner required' using errcode = 'DKN01';
  end if;
  if p_employed = public.employment_on(p_member, public.workspace_today(p_workspace_id)) then
    return;
  end if;
  select * into t from public.employment_current(p_member) c order by c.valid_from nulls first limit 1;
  -- on: only where no term is stated; off: only the bare term the switch itself makes
  if (p_employed and t.id is not null)
     or (not p_employed and (t.valid_from is not null or t.valid_until is not null or t.monthly_amount_minor is not null
                             or t.pay_basis <> '' or t.due_day is not null or t.employee_number <> '')) then
    raise exception 'use the employment page' using errcode = 'DKO01', detail = 'employment_page';
  end if;
  t.workspace_id := p_workspace_id;
  t.member_id := p_member;
  t.term_id := coalesce(t.term_id, gen_random_uuid());
  t.state := case when p_employed then 'stated' else 'withdrawn' end;
  t.pay_basis := '';
  t.employee_number := '';
  t.cause := 'switch';
  t.changed_by := (select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid());
  perform public.employment_write(t);
end;
$function$
