-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_on_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new jsonb := to_jsonb(new);
  v_ws uuid := (to_jsonb(new) ->> 'workspace_id')::uuid;
begin
  if v_ws is null or not public.feature_effective(v_ws, 'counterIscaFr') then return new; end if;
  case tg_table_name
  when 'counter_receipt_copies' then
    perform public.counter_journal_append(v_ws,
      public.counter_journal_stream((select r.till_session_id from public.counter_receipts r where r.id = new.receipt_id)),
      'duplicata', new.id, jsonb_build_object('receipt_id', new.receipt_id, 'copy_no', new.copy_no,
        'number', (select r.number from public.counter_receipts r where r.id = new.receipt_id), 'at', coalesce(new.happened_at, new.created_datetime)));
  when 'counter_till_sessions' then
    if tg_op = 'INSERT' then
      perform public.counter_journal_append(v_ws, 'till:' || new.till_id::text, 'till_opened', new.id,
        jsonb_build_object('session_id', new.id, 'opened_at', new.opened_at, 'float_minor', new.float_minor));
    elsif old.state is distinct from new.state and new.state = 'closed' then
      perform public.counter_journal_append(v_ws, 'till:' || new.till_id::text, 'till_closed', new.id,
        jsonb_build_object('session_id', new.id, 'closed_at', new.closed_at, 'counted_minor', new.counted_minor,
                           'expected_minor', new.expected_minor, 'difference_minor', new.difference_minor)
                           || case when new.closed_with_unsent then jsonb_strip_nulls(jsonb_build_object('closed_with_unsent', true,
                                'unsent_count', new.unsent_count, 'unsent_minor', new.unsent_minor)) else '{}'::jsonb end);
    end if;
  when 'counter_cash_entries' then
    perform public.counter_journal_append(v_ws, public.counter_journal_stream(new.session_id), 'cash_entry', new.id,
      jsonb_build_object('entry_id', new.id, 'kind', new.kind, 'amount_minor', new.amount_minor, 'reason', new.reason,
                         'at', coalesce(new.happened_at, new.created_datetime)));
  when 'counter_tills' then
    if tg_op = 'INSERT' or (v_new - (public.system_column_names() || 'happened_at'::text)) is distinct from (to_jsonb(old) - (public.system_column_names() || 'happened_at'::text)) then
      perform public.counter_journal_append(v_ws, 'till:' || new.id::text, 'parameter_changed', new.id,
        jsonb_build_object('till', v_new - (public.system_column_names() || 'happened_at'::text)));
    end if;
  when 'setting_values' then
    if v_new ->> 'scope' = 'workspace' and v_new ->> 'key' like 'counter.%' then
      perform public.counter_journal_append(v_ws, 'business', 'parameter_changed', null,
        jsonb_build_object('setting', v_new ->> 'key', 'value', v_new -> 'value'));
    end if;
  when 'counter_day_closes' then
    perform public.counter_journal_append(v_ws, 'business', 'day_close', new.id, jsonb_build_object(
      'day_close_id', new.id, 'number', new.number, 'site_key', new.site_key, 'business_date', new.business_date,
      'report_sha256', encode(extensions.digest(convert_to(new.report::text, 'UTF8'), 'sha256'), 'hex'),
      'grand_totals', public.counter_journal_totals(v_ws), 'heads', public.counter_journal_heads(v_ws)));
  end case;
  return new;
end;
$function$
