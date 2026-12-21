-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one document word; remainder_line_label takes a fourth argument, defaulting to today's wording; its one caller
--  session_deposit_remainder restated; no table, no right, no row changes)
--
-- The remainder of an appointment names its deposit as the deposit line did.
--   * Where the business's country says an appointment's deposit is arrhes (deposit_is_arrhes, 1238: France), the
--     deposit line reads "Arrhes : <service>"; the remainder invoiced after the appointment now names the same sum the
--     same way: "Solde : <service> (arrhes facturées n° <number>)", and each language's arrhes word.
--   * Elsewhere the remainder keeps today's wording ("Solde : <service> (acompte facturé n° <number>)").
-- Refusals: none (a document word only).

-- The remainder line "<balance>: <service> (<deposit> invoice no. <number>)" in the language [p_lang] names (fr, de,
-- es, it; English otherwise): [p_arrhes] names the deposit by the arrhes word, as deposit_document_label does, else by
-- each language's ordinary word. The argument defaults to the ordinary word so that a three-argument call reads as
-- before.
drop function if exists public.remainder_line_label(text, text, text);
create function public.remainder_line_label(p_service text, p_number text, p_lang text, p_arrhes boolean default false)
returns text language sql immutable set search_path = '' as $fn$
  select format(coalesce(
           case when p_arrhes
                then '{"fr": "Solde : %s (arrhes facturées n° %s)", "de": "Restbetrag: %s (Arrhes-Rechnung Nr. %s)",
                       "es": "Saldo: %s (factura de arras n.º %s)", "it": "Saldo: %s (fattura di caparra n. %s)"}'::jsonb
                else '{"fr": "Solde : %s (acompte facturé n° %s)", "de": "Restbetrag: %s (Anzahlungsrechnung Nr. %s)",
                       "es": "Saldo: %s (factura de anticipo n.º %s)", "it": "Saldo: %s (fattura di acconto n. %s)"}'::jsonb
           end ->> lower(left(coalesce(btrim(p_lang), 'en'), 2)),
           case when p_arrhes then 'Balance: %s (arrhes invoice no. %s)' else 'Balance: %s (deposit invoice no. %s)' end),
         btrim(coalesce(p_service, '')), btrim(coalesce(p_number, '')))
$fn$;
revoke execute on function public.remainder_line_label(text, text, text, boolean) from public, anon, authenticated;

-- The remainder of the paid deposit [p_deposit]'s appointment, which took place: the frozen price less the deposit,
-- one standalone line of the service naming the deposit invoice by the country's word for the deposit. Said once;
-- where the invoice cannot be issued the deposit says why and nothing else is held up.
-- restates 1196
create or replace function public.session_deposit_remainder(p_deposit uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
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
    select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = v_s.workspace_id;
    begin
      insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
      select v_s.workspace_id, b.member_id,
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
     set outcome = 'applied', outcome_at = now(), remainder_invoice_id = v_invoice, outcome_problem = null
   where id = v_d.id;
  return v_invoice;
end;
$fn$;
revoke execute on function public.session_deposit_remainder(uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1245);
