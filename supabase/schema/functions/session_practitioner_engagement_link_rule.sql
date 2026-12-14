-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_engagement_link_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_member boolean := tg_table_name = 'session_practitioner_engagement_members';
  v_party uuid := case when tg_op = 'DELETE' then null
                       when v_member then (to_jsonb(new) ->> 'member_id')::uuid else (to_jsonb(new) ->> 'supplier_id')::uuid end;
  v_kind text;
begin
  if tg_op = 'DELETE' then
    if auth.uid() is not null
       and exists (select 1 from public.session_practitioner_engagements e where e.id = old.engagement_id)
       and (case when v_member
                 then exists (select 1 from public.members m where m.id = (to_jsonb(old) ->> 'member_id')::uuid)
                 else exists (select 1 from public.suppliers s where s.id = (to_jsonb(old) ->> 'supplier_id')::uuid) end) then
      raise exception 'an engagement''s link goes with it' using errcode = 'DKO01', detail = 'engagement_kept';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' then
    raise exception 'an engagement keeps its kind and start: it is ended and another begins'
      using errcode = 'DKO01', detail = 'engagement_fixed';
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e
   where e.id = new.engagement_id and e.workspace_id = new.workspace_id;
  if v_kind is null or (v_member and v_kind <> 'employee') or (not v_member and v_kind not in ('contractor', 'supplied')) then
    raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
      using errcode = 'DKO01', detail = 'engagement_link';
  end if;
  if v_member then
    if not exists (select 1 from public.members m where m.workspace_id = new.workspace_id and m.id = v_party) then
      raise exception 'This person is not an employee of this business' using errcode = 'DKO01', detail = 'member_not_employee';
    end if;
  else
    if auth.uid() is not null and not (public.feature_effective(new.workspace_id, 'purchases')
                                       and public.has_permission(new.workspace_id, 'managePurchases')) then
      raise exception 'only whoever manages the purchases links a supplier' using errcode = 'DKN01', detail = 'supplier_right';
    end if;
    if not exists (select 1 from public.suppliers s where s.workspace_id = new.workspace_id and s.id = v_party) then
      raise exception 'This supplier belongs to another business' using errcode = 'DKO01', detail = 'supplier_elsewhere';
    end if;
  end if;
  return new;
end;
$function$
