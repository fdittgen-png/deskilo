-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_vat_declaration(p_workspace_id uuid, p_period_start date, p_period_end date, p_lines jsonb DEFAULT NULL::jsonb, p_total_net_cents integer DEFAULT NULL::integer, p_total_vat_cents integer DEFAULT NULL::integer, p_currency text DEFAULT NULL::text, p_invoice_count integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_existing public.vat_declarations;
  v_sum record;
  v_currency text;
  v_id uuid;
  v_filer jsonb;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id
      and user_id = auth.uid() and status = 'active';
  if v_actor.id is null or not (v_actor.is_owner or coalesce(v_actor.co_owner, 'none') = 'active') then
    perform public.refuse('DKN01', '{"reason": "owner_only"}'::jsonb, 'only the owner files VAT declarations');
  end if;
  perform public.require_feature(p_workspace_id, 'vatDeclarations');
  if not public.workspace_charges_vat(p_workspace_id) then
    perform public.refuse('DKV04', '{"reason": "not_vat_registered"}'::jsonb, 'the workspace is not VAT registered');
  end if;
  if p_period_start is null or p_period_end is null
     or p_period_end < p_period_start then
    perform public.refuse('DKV04', '{"reason": "period_invalid"}'::jsonb, 'invalid period');
  end if;

  select * into v_existing from public.vat_declarations
    where workspace_id = p_workspace_id
      and period_start = p_period_start and period_end = p_period_end
    for update;
  if v_existing.status = 'filed' then
    perform public.refuse('DKV04', '{"reason": "already_filed"}'::jsonb, 'declaration already filed for this period');
  end if;
  if public.vat_period_overlaps_filed(p_workspace_id, p_period_start, p_period_end) then
    perform public.refuse('DKV04', '{"reason": "overlaps_filed"}'::jsonb, 'this period overlaps a filed return: its changes are declared as corrections of the next period');
  end if;

  select * into v_sum
    from public.vat_return_summary(p_workspace_id, p_period_start, p_period_end);
  select coalesce(w.currency_code, '') into v_currency
    from public.workspaces w where w.id = p_workspace_id;
  v_filer := public.vat_return_filer(p_workspace_id, p_period_end);

  if v_existing.id is not null then
    perform set_config('deskilo.vat_return_writer', 'compute:' || v_existing.id, true);
    update public.vat_declarations
       set status = 'prepared',
           lines = v_sum.lines,
           total_net_cents = v_sum.total_net_cents,
           total_vat_cents = v_sum.total_vat_cents,
           currency = v_currency,
           invoice_count = v_sum.invoice_count,
           filer = v_filer,
           created_at = public.business_now(p_workspace_id)
     where id = v_existing.id;
    perform set_config('deskilo.vat_return_writer', '', true);
    return v_existing.id;
  end if;

  v_id := gen_random_uuid();
  perform set_config('deskilo.vat_return_writer', 'compute:' || v_id, true);
  insert into public.vat_declarations
      (id, workspace_id, period_start, period_end, status, lines,
       total_net_cents, total_vat_cents, currency, invoice_count,
       created_by_name, filer)
    values
      (v_id, p_workspace_id, p_period_start, p_period_end, 'prepared',
       v_sum.lines, v_sum.total_net_cents, v_sum.total_vat_cents,
       v_currency, v_sum.invoice_count,
       coalesce((select display_name from public.profiles
                  where id = auth.uid()), ''), v_filer);
  perform set_config('deskilo.vat_return_writer', '', true);
  return v_id;
end;
$function$
