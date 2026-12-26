-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_group_v1(p_workspace_id uuid, p_request_id uuid, p_group jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_id text;
  v_code text;
  v_name text;
  v_digest text;
  v_done jsonb;
  v_row public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_group is null or jsonb_typeof(p_group) <> 'object' then
    raise exception 'a customer group is an object of named fields' using errcode = 'DKU10', detail = 'group';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_group::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_group_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_id := nullif(p_group ->> 'id', '');
  if v_id is null then
    perform public.require_feature(p_workspace_id, 'billingCustomers');
  end if;
  v_code := btrim(coalesce(p_group ->> 'code', ''));
  v_name := btrim(coalesce(p_group ->> 'name', ''));
  if char_length(v_code) not between 1 and 20 then
    raise exception 'a customer group has a code of 1 to 20 characters' using errcode = 'DKU10', detail = 'code';
  end if;
  if char_length(v_name) not between 1 and 80 then
    raise exception 'a customer group has a name of 1 to 80 characters' using errcode = 'DKU10', detail = 'name';
  end if;
  if v_id is not null then
    -- a text that is no id names no group of the business
    if v_id ~ v_uuid then
      select * into v_row from public.customer_groups g
       where g.id = v_id::uuid and g.workspace_id = p_workspace_id
       for update;
    end if;
    if v_row.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
    if v_row.revision::text is distinct from (p_group ->> 'revision') then
      raise exception 'the customer group changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
    end if;
  end if;
  -- the unique index decides, so two groups made at the same moment cannot both have the code
  begin
    if v_row.id is null then
      insert into public.customer_groups (workspace_id, code, name)
      values (p_workspace_id, v_code, v_name)
      returning * into v_row;
    else
      update public.customer_groups set code = v_code, name = v_name, revision = revision + 1
       where id = v_row.id
      returning * into v_row;
    end if;
  exception when unique_violation then
    raise exception 'another customer group has this code' using errcode = 'DKU11';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_group_save', v_digest,
                               public.customer_group_json(v_row));
end;
$function$
