-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_separate_v1(p_workspace uuid, p_joining uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_joining));
  v_done jsonb;
  j public.record_joinings;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_now text;
  v_used text[] := '{}';
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_separate', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  select * into j from public.record_joinings where id = p_joining and workspace_id = p_workspace;
  if j.id is null then raise exception 'unknown joining' using errcode = 'DKQ06', detail = 'joining_id'; end if;
  -- the records before the joining, in the order the joining takes them
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (j.stays_id, j.goes_id) order by m.id for update;
  select * into j from public.record_joinings where id = p_joining for update;
  -- somebody else decides about a person's own records, as with the joining
  if exists (select 1 from public.members m
              where m.id in (j.stays_id, j.goes_id, public.member_record_kept(j.stays_id)) and m.user_id = auth.uid()) then
    perform public.refuse('DKU22', '{"reasons": ["own_record"]}'::jsonb, 'somebody else has to separate your own records');
  end if;
  if j.separated_at is not null then
    perform public.refuse('DKU24', '{"used": ["separated"]}'::jsonb, 'these records are separated already');
  end if;
  for v_row in select value from jsonb_array_elements(j.moved) loop
    -- as with the joining: whoever holds the row may be waiting for the record
    begin
      execute format('select md5(public.record_join_row(to_jsonb(t))::text) from public.%I t where t.id = $1 for update nowait', v_row ->> 'table')
        into v_now using (v_row ->> 'id')::uuid;
    exception when lock_not_available then
      perform public.refuse('DKU23', null, 'one of the records is being changed by somebody else');
    end;
    -- a pass without a number of sessions does not change when it is used
    if v_now is distinct from v_row ->> 'after'
       or (v_row ->> 'table' = 'session_entitlements'
           and exists (select 1 from public.session_entitlement_uses u
                        where u.entitlement_id = (v_row ->> 'id')::uuid and u.created_datetime >= j.joined_at))
       -- a booking does not change when something is agreed on it
       or (v_row ->> 'table' = 'reservations'
           and public.reservation_agreed((v_row ->> 'id')::uuid)) then
      v_used := v_used || (v_row ->> 'table');
    end if;
  end loop;
  if v_used <> '{}' then
    perform public.refuse('DKU24', jsonb_build_object('used', (select jsonb_agg(distinct x) from unnest(v_used) x)),
                          'something that moved was used since');
  end if;
  perform set_config('deskilo.records_joining', 'on', true);
  for v_row in select value from jsonb_array_elements(j.moved) loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    execute format('update public.%I t set %I = $2 %s where t.id = $1', v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name when 'customer_addresses' then ', default_for_delivery = $3'
                     when 'customer_contacts' then ', preferred = $3' when 'customer_item_codes' then ', preferred = $3'
                     else ', id = case when $3 is null then t.id else t.id end' end)
      using (v_row ->> 'id')::uuid, j.goes_id, coalesce((v_row ->> 'preferred')::boolean, false);
  end loop;
  perform public.record_numbers_return(j.stays_id, j.goes_id, j.taken);
  update public.members set joined_into = null where id = j.goes_id;
  perform set_config('deskilo.records_joining', '', true);
  update public.record_joinings set separated_at = now(), separated_by = public.session_caller_member(p_workspace) where id = j.id;
  return public.request_finish(p_workspace, p_request_id, 'records_separate', v_digest,
           jsonb_build_object('id', j.id, 'stays', j.stays_id, 'goes', j.goes_id, 'returned', jsonb_array_length(j.moved)));
end;
$function$
