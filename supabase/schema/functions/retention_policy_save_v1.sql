-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_policy_save_v1(p_workspace_id uuid, p_request_id uuid, p_policy jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.retention_policies;
  v_name text;
  v_basis text;
  v_months integer;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  if p_policy is null or jsonb_typeof(p_policy) <> 'object' then
    raise exception 'a retention policy is an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_policy::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_name := btrim(coalesce(p_policy ->> 'name', ''));
  v_basis := btrim(coalesce(p_policy ->> 'basis', ''));
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a policy is named in 1 to 120 characters' using errcode = 'DKX06', detail = 'name';
  end if;
  if jsonb_typeof(p_policy -> 'period_months') not in ('number', 'null') or (p_policy ->> 'period_months') !~ '^[0-9]{1,4}$'
     and p_policy ->> 'period_months' is not null then
    raise exception 'a period is a whole number of months' using errcode = 'DKX06', detail = 'period';
  end if;
  v_months := (p_policy ->> 'period_months')::integer;
  if v_months is not null and v_months not between 1 and 1200 then
    raise exception 'a period is 1 to 1200 months' using errcode = 'DKX06', detail = 'period';
  end if;
  if char_length(v_basis) not between 1 and 500 then
    raise exception 'a policy names its basis in 1 to 500 characters' using errcode = 'DKX06', detail = 'text';
  end if;
  if nullif(p_policy ->> 'id', '') is not null then
    select * into v_row from public.retention_policies
     where id = (p_policy ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
    end if;
  end if;
  if exists (select 1 from public.retention_policies x
              where x.workspace_id = p_workspace_id and x.retired_at is null and x.id is distinct from v_row.id
                and lower(x.name) = lower(v_name)) then
    raise exception 'another active policy has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  if v_row.id is null then
    insert into public.retention_policies (workspace_id, name, period_months, basis)
    values (p_workspace_id, v_name, v_months, v_basis) returning * into v_row;
  else
    update public.retention_policies set name = v_name, period_months = v_months, basis = v_basis
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_save', v_digest,
    jsonb_build_object('id', v_row.id, 'name', v_row.name, 'period_months', v_row.period_months, 'basis', v_row.basis,
                       'retired', v_row.retired_at is not null));
end;
$function$
