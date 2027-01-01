-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_remainder(p_deposit uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_s public.sessions;
  v_svc public.services;
  v_actor public.members;
  v_left bigint;
  v_lang text;
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_problem text;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'paid' or v_d.outcome is not null then
    return v_d.remainder_invoice_id;
  end if;
  select * into v_s from public.sessions s where s.id = v_d.session_id;
  select * into v_svc from public.services s where s.workspace_id = v_s.workspace_id and s.id = v_s.service_id;
  v_left := coalesce(v_s.offered_price_minor, 0) - v_d.amount_minor;
  if v_left > 0 then
    select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = v_d.invoice_id;
    select public.document_language_for(v_s.workspace_id, public.member_record_kept(b.member_id)) into v_lang
      from public.session_bookings b where b.id = v_d.booking_id;
    begin
      insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
      select v_s.workspace_id, public.member_record_kept(b.member_id),
             least((v_s.starts_at at time zone w.timezone)::date, public.workspace_today(v_s.workspace_id)),
             public.workspace_today(v_s.workspace_id),
             jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
               'line_id', md5('session_deposit_remainder:' || v_d.id::text)::uuid,
               -- the country's word for the deposit as it stands when the remainder is issued, as the deposit line
               -- took it when the deposit was issued
               'description', public.remainder_line_label(v_svc.name,
                                (select i.number from public.invoices i where i.id = v_d.invoice_id), v_lang,
                                public.deposit_is_arrhes(v_s.workspace_id)),
               'quantity', '1',
               'unit_price', trim_scale(v_left::numeric / power(10::numeric, public.currency_minor_digits(v_d.currency)))::text,
               'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
               'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
               'service_id', v_svc.id, 'vat_rate_id', v_svc.vat_rate_id)))
        from public.session_bookings b, public.workspaces w
       where b.id = v_d.booking_id and w.id = v_s.workspace_id
      returning * into v_draft;
      perform pg_advisory_xact_lock(hashtext(v_s.workspace_id::text));
      v_invoice := public.standalone_invoice_issue_core(v_s.workspace_id, v_actor, v_draft);
    exception when sqlstate 'DKI01' then
      get stacked diagnostics v_problem = pg_exception_detail;
      update public.session_deposits set outcome_problem = left('remainder: ' || coalesce(v_problem, ''), 300)
       where id = v_d.id;
      return null;
    end;
  end if;
  update public.session_deposits
     set outcome = 'applied', outcome_at = public.business_now(v_d.workspace_id), remainder_invoice_id = v_invoice, outcome_problem = null
   where id = v_d.id;
  return v_invoice;
end;
$function$
