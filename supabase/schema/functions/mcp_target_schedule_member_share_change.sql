-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_schedule_member_share_change(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_name text;
  v_pct int;
  v_on date;
begin
  if coalesce(p_args->>'pct', '') !~ '^\d{1,3}$' or (p_args->>'pct')::int > 100 then
    raise exception using errcode = '22023', message = 'pct';
  end if;
  v_pct := (p_args->>'pct')::int;
  begin
    v_on := (p_args->>'effective_on')::date;
  exception when others then
    raise exception using errcode = '22023', message = 'effective_on';
  end;
  select * into v_member from public.members
   where id = public.mcp_uuid_arg(p_args, 'member_id') and workspace_id = p_workspace_id;
  if v_member.id is null then return null; end if;
  begin
    perform public.schedule_member_share_change(v_member.id, v_pct, v_on, gen_random_uuid());
    raise exception 'probe' using errcode = 'DKP01';
  exception
    when sqlstate 'DKP01' then null;
    when sqlstate 'DKN01' then
      raise exception 'not allowed to change subscriptions' using errcode = '42501';
    -- the command's own refusal (the earliest day allowed, an invoiced period):
    -- said to the assistant with its reason, before anyone is asked
    when sqlstate '22023' or sqlstate '55000' or sqlstate 'P0001' then
      raise exception '%', left(sqlerrm, 200) using errcode = 'DKT01';
  end;
  -- the label the person is shown: read through the one name helper, never
  -- from a profile column here (an authorization function does not read them)
  v_name := coalesce(nullif(v_member.managed_name, ''), public.mcp_person_name(v_member.user_id), '');
  return jsonb_build_object('kind', 'member', 'id', v_member.id, 'name', v_name,
    'status', v_member.status, 'subscription_pct', v_member.subscription_pct,
    'to_pct', v_pct, 'effective_on', v_on,
    'revision', md5(to_jsonb(v_member)::text || (
      select coalesce(string_agg(c.id::text || c.state, ',' order by c.seq), '')
        from public.member_term_changes c
       where c.member_id = v_member.id and c.state in ('pending', 'scheduled'))));
end;
$function$
