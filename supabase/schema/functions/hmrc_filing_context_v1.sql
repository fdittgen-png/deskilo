-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.hmrc_filing_context_v1(p_declaration_id uuid, p_connection_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.vat_declarations;
  c public.accounting_connections;
  v_vrn text;
  v_sum record;
begin
  select * into d from public.vat_declarations where id = p_declaration_id;
  if d.id is null then raise exception 'unknown declaration' using errcode = 'P0002'; end if;
  perform public.hmrc_actor(d.workspace_id);
  perform public.refuse_outside_with_chosen_date(d.workspace_id, 'vat_return');
  if d.status <> 'prepared' then
    raise exception 'prepare the return before filing it (or it is filed already)' using errcode = 'DKA03';
  end if;
  select * into c from public.accounting_connections where id = p_connection_id;
  if c.id is null or c.workspace_id <> d.workspace_id or c.target_id <> 'hmrc_mtd'
     or c.revoked_at is not null or c.status <> 'connected' then
    raise exception 'connect HMRC first' using errcode = 'DKA02';
  end if;
  select public.hmrc_vrn(w.vat_id) into v_vrn from public.workspaces w where w.id = d.workspace_id;
  if v_vrn is null or c.remote_tenant_id is distinct from v_vrn then
    raise exception 'the connection is for another VAT registration' using errcode = 'DKA03';
  end if;
  if public.vat_period_overlaps_filed(d.workspace_id, d.period_start, d.period_end) then
    raise exception 'this period overlaps a filed return: its changes are declared as corrections of the next period' using errcode = 'DKA03';
  end if;
  select * into v_sum from public.vat_return_summary(d.workspace_id, d.period_start, d.period_end);
  if (v_sum.lines, v_sum.total_net_cents, v_sum.total_vat_cents, v_sum.invoice_count)
     is distinct from (d.lines, d.total_net_cents, d.total_vat_cents, d.invoice_count) then
    raise exception 'the period changed since this return was prepared: prepare it again' using errcode = 'DKA03';
  end if;
  return jsonb_build_object('declaration_id', d.id, 'workspace_id', d.workspace_id,
    'period_start', d.period_start, 'period_end', d.period_end,
    'total_vat_cents', d.total_vat_cents, 'lines', d.lines, 'vrn', v_vrn, 'connection_id', c.id);
end;
$function$
