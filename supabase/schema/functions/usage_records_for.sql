-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.usage_records_for(p_workspace_id uuid, p_period text, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_rows jsonb;
begin
  select m.* into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  if v_me.id is null then raise exception 'not a member'; end if;

  perform public.ensure_usage_records(p_workspace_id, p_period);

  select coalesce(jsonb_agg(to_jsonb(u) order by u.reserved_from desc),
                  '[]'::jsonb)
    into v_rows
    from public.usage_records u
   where u.workspace_id = p_workspace_id
     and u.period = p_period
     and (p_member_id is null or u.member_id = any (public.member_records(p_member_id)))
     -- Own records always; anybody else's only through the money gate.
     and (u.member_id = v_me.id
          or public.may_view_member_finances(u.member_id));
  return jsonb_build_object('records', v_rows);
end;
$function$
