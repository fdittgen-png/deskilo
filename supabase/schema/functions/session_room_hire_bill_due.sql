-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_bill_due(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_each boolean;
  v_month date;
  v_group record;
  v_invoice uuid;
  v_detail text;
  v_state text;
  v_reason record;
  v_count int := 0;
begin
  if public.mcp_is_delegated() or (auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'the hire of rooms is invoiced by whoever issues invoices');
  end if;
  if not public.session_room_hire_on(p_workspace_id) then
    return 0;
  end if;
  -- the lock every invoice of the business takes, first: a second run waits here and then finds the charges invoiced
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform public.session_room_hire_charge_due(p_workspace_id);
  perform public.session_room_hire_charges_ready(p_workspace_id);
  v_each := public.setting_value(p_workspace_id, 'sessions.room_hire_invoicing') #>> '{}' = 'reservation';
  v_month := date_trunc('month', public.workspace_today(p_workspace_id))::date;
  for v_group in
    select o.customer_member_id as customer, array_agg(o.id) as charges, to_char(min(o.service_date), 'YYYY-MM') as period
      from (select c.id, c.customer_member_id, c.service_date, case when v_each then c.id::text else to_char(c.service_date, 'YYYY-MM') end as key,
                   (row_number() over (partition by c.customer_member_id, date_trunc('month', c.service_date)
                                       order by c.service_date, c.description, c.id) - 1) / 100 as part
              from public.session_room_hire_charges c join public.workspaces w on w.id = c.workspace_id
             where c.workspace_id = p_workspace_id and c.invoice_id is null and (v_each or c.service_date < v_month)
               and c.customer_member_id is not null and c.currency = w.currency_code
               and coalesce(c.service_id, public.session_room_hire_service(c.workspace_id)) is not null) o
     group by o.customer_member_id, o.key, o.part
     order by o.key, o.customer_member_id, o.part
  loop
    begin
      v_invoice := public.standalone_invoice_issue_core(p_workspace_id,
        public.session_room_hire_issuer(p_workspace_id, v_group.customer),
        public.session_room_hire_draft(p_workspace_id, v_group.customer, v_group.charges));
      update public.session_room_hire_charges c set invoice_id = v_invoice, held_reason = null where c.id = any (v_group.charges);
      v_count := v_count + 1;
    -- one customer whose invoice lacks something holds up nobody else; the reason is kept and the next run tries again
    exception when others then
      if public.billing_run_collided(sqlstate) then raise; end if;
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
      select * into v_reason from public.billing_refusal_reason(v_state, v_detail);
      update public.session_room_hire_charges c
         set held_reason = left(case when v_state = 'DKI01' then coalesce(nullif(v_detail, ''), 'DKI01') else v_reason.code end, 500)
       where c.id = any (v_group.charges);
      perform public.billing_refusal_keep(p_workspace_id, v_group.customer, 'room_hire', v_group.customer, v_group.period,
                                          v_state, v_detail);
    end;
  end loop;
  perform public.billing_refusals_clear(p_workspace_id, 'room_hire');
  return v_count;
end;
$function$
