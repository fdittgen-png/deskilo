-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.archive_customer_group_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_archived boolean, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  v_digest := md5(concat_ws('|', p_workspace_id, coalesce(p_id::text, ''), coalesce(p_archived, true),
                            coalesce(p_expected_revision::text, '')));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_group_archive', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.customer_groups g
   where g.id = p_id and g.workspace_id = p_workspace_id
   for update;
  if v_row.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
  if v_row.revision is distinct from p_expected_revision then
    raise exception 'the customer group changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
  end if;
  update public.customer_groups
     set archived_at = case when coalesce(p_archived, true) then coalesce(archived_at, now()) end,
         revision = revision + 1
   where id = v_row.id
  returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_group_archive', v_digest,
                               public.customer_group_json(v_row));
end;
$function$
