-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_join_v1(p_workspace uuid, p_stays uuid, p_goes uuid, p_revision text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_stays, p_goes, p_revision));
  v_done jsonb;
  v_plan jsonb;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_id uuid;
  v_moved jsonb := '[]'::jsonb;
  v_new jsonb;
  v_taken jsonb;
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_join', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  -- the smaller id first, whichever stays: two joinings of the same pair wait for each other instead of blocking
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (p_stays, p_goes) order by m.id for update;
  perform public.record_rows_hold(p_stays, p_goes);
  v_plan := public.records_join_plan(p_workspace, p_stays, p_goes);
  if v_plan -> 'refused' <> '[]'::jsonb then
    perform public.refuse('DKU22', jsonb_build_object('reasons', v_plan -> 'refused'), 'these two records cannot be joined');
  end if;
  if v_plan ->> 'revision' is distinct from p_revision then
    perform public.refuse('DKU23', null, 'one of the records changed since it was read');
  end if;
  for v_row in select value from jsonb_array_elements(v_plan -> 'moved') loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    -- the record that stays keeps its own preferred contact, code and address
    execute format('update public.%1$I t set %2$I = $2 %3$s where t.id = $1 returning public.record_join_row(to_jsonb(t))',
                   v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name
                     when 'customer_contacts' then ', preferred = t.preferred and not exists (select 1 from public.customer_contacts o where o.member_id = $2 and o.preferred)'
                     when 'customer_addresses' then ', default_for_delivery = t.default_for_delivery and not exists (select 1 from public.customer_addresses o where o.member_id = $2 and o.default_for_delivery)'
                     when 'customer_item_codes' then ', preferred = t.preferred and not exists (select 1 from public.customer_item_codes o where o.customer_id = $2 and o.item_id = t.item_id and o.variant_id is not distinct from t.variant_id and o.unit is not distinct from t.unit and o.preferred and o.active)'
                     else '' end)
      into v_new using (v_row ->> 'id')::uuid, p_stays;
    v_moved := v_moved || jsonb_build_array(jsonb_build_object('table', v_row -> 'table', 'id', v_row -> 'id',
      'preferred', coalesce(v_row -> 'row' -> 'preferred', v_row -> 'row' -> 'default_for_delivery'), 'after', md5(v_new::text)));
  end loop;
  -- the record that stays keeps its numbers, and takes those it has none of
  v_taken := public.record_numbers_take(p_workspace, p_stays, p_goes, v_plan -> 'takes');
  -- an access somebody was given to the invoices of the record that goes ends with it
  perform public.billing_access_end_all(p_goes, 'the record was joined with another');
  perform set_config('deskilo.records_joining', 'on', true);
  update public.members set joined_into = p_stays where id = p_goes;
  perform set_config('deskilo.records_joining', '', true);
  insert into public.record_joinings (workspace_id, stays_id, goes_id, joined_by, moved, taken)
  values (p_workspace, p_stays, p_goes, public.session_caller_member(p_workspace), v_moved, v_taken) returning id into v_id;
  return public.request_finish(p_workspace, p_request_id, 'records_join', v_digest,
           jsonb_build_object('id', v_id, 'stays', p_stays, 'goes', p_goes, 'moves', v_plan -> 'moves', 'stay', v_plan -> 'stay',
                              'takes', v_plan -> 'takes', 'apart', v_plan -> 'apart'));
end;
$function$
