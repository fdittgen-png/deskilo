-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_employment_status(p_member uuid, p_employed boolean DEFAULT NULL::boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  t public.employment_terms;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members where id = p_member;
  if v_member.id is null or not (coalesce(v_member.user_id = auth.uid(), false) or public.is_owner_of(v_member.workspace_id)) then
    raise exception 'employment unavailable' using errcode = 'DKN01';
  end if;
  if p_employed is not null then
    perform 1 from public.members m where m.id = p_member for update;
    if not public.is_owner_of(v_member.workspace_id) then raise exception 'owner required' using errcode = 'DKN01'; end if;
    if p_employed <> public.employment_on(p_member, public.workspace_today(v_member.workspace_id)) then
      select * into t from public.employment_current(p_member) c order by c.valid_from nulls first limit 1;
      -- on: only where no term is stated; off: only the bare term the switch itself makes
      if (p_employed and t.id is not null)
         or (not p_employed and (t.valid_from is not null or t.valid_until is not null or t.monthly_amount_minor is not null
                                 or t.pay_basis <> '' or t.due_day is not null or t.employee_number <> '')) then
        raise exception 'use the employment page' using errcode = 'DKO01', detail = 'employment_page';
      end if;
      t.workspace_id := v_member.workspace_id;
      t.member_id := p_member;
      t.term_id := coalesce(t.term_id, gen_random_uuid());
      t.state := case when p_employed then 'stated' else 'withdrawn' end;
      t.pay_basis := '';
      t.employee_number := '';
      t.cause := 'switch';
      t.changed_by := (select m.id from public.members m where m.workspace_id = v_member.workspace_id and m.user_id = auth.uid());
      perform public.employment_write(t);
    end if;
    insert into public.member_employment (member_id, employed) values (p_member, p_employed)
    on conflict (member_id) do update set employed = excluded.employed;
  end if;
  return public.employment_on(p_member, public.workspace_today(v_member.workspace_id));
end;
$function$
