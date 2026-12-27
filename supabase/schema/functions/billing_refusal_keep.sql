-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_refusal_keep(p_workspace_id uuid, p_member_id uuid, p_kind text, p_subject_id uuid, p_period text, p_sqlstate text, p_detail text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reason record;
begin
  select * into v_reason from public.billing_refusal_reason(p_sqlstate, p_detail);
  if v_reason.code = 'server_fault' then
    raise warning 'a run could not make % % of % (%)', p_kind, p_period, p_subject_id, p_sqlstate;
  end if;
  insert into public.billing_refusals as r (workspace_id, member_id, kind, subject_id, period, code, detail)
  values (p_workspace_id, p_member_id, p_kind, p_subject_id, p_period, v_reason.code, v_reason.detail)
  on conflict on constraint billing_refusals_once
  do update set code = excluded.code, detail = excluded.detail, member_id = excluded.member_id, last_at = clock_timestamp();
end;
$function$
