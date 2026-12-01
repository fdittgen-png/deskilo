-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_verifactu_v1(p_invoice_id uuid, p_kind text DEFAULT 'alta'::text)
 RETURNS verifactu_records
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_tz text;
  v_seller jsonb;
  v_buyer jsonb;
  v_nif text;
  v_buyer_id text;
  v_prev public.verifactu_records;
  v_alta public.verifactu_records;
  v_kept public.verifactu_records;
  v_type text := '';
  v_gross bigint;
  v_tax bigint;
  v_tax_total text := '';
  v_grand_total text := '';
  v_issue_date text;
  v_stamp text;
  v_huella text;
  v_row public.verifactu_records;
begin
  -- A signed-in person in a native session only: a delegated (MCP) session
  -- keeps no fiscal record, whatever right its user holds.
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception using errcode = '42501', message = 'keeping a Verifactu record is not available';
  end if;
  if p_kind not in ('alta', 'anulacion') then
    raise exception 'a Verifactu record is an alta or an anulacion';
  end if;
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice'; end if;
  -- The role matrix decides (#1321): an owner who takes invoicing away from
  -- the admins takes this away too.
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then
    raise exception 'you may not keep this invoice''s records';
  end if;
  v_seller := coalesce(v_inv.parties -> 'seller', '{}'::jsonb);
  v_buyer := coalesce(v_inv.parties -> 'buyer', '{}'::jsonb);
  if upper(coalesce(v_seller ->> 'country', '')) <> 'ES' then
    raise exception 'Verifactu records are kept for a Spanish seller only';
  end if;
  v_nif := upper(replace(coalesce(nullif(v_seller ->> 'vat_id', ''), v_seller ->> 'legal_id', ''), ' ', ''));
  if v_nif like 'ES%' then v_nif := substr(v_nif, 3); end if;
  if v_nif = '' then raise exception 'the seller has no NIF'; end if;

  -- One chain per issuer, extended by one transaction at a time.
  perform pg_advisory_xact_lock(hashtextextended('verifactu:' || v_inv.workspace_id || ':' || v_nif, 0));

  select * into v_kept from public.verifactu_records
   where invoice_id = v_inv.id and kind = p_kind;
  if v_kept.id is not null then return v_kept; end if;
  if p_kind = 'anulacion' then
    select * into v_alta from public.verifactu_records where invoice_id = v_inv.id and kind = 'alta';
    if v_alta.id is null then raise exception 'there is no alta record to cancel'; end if;
  end if;

  select * into v_prev from public.verifactu_records
   where workspace_id = v_inv.workspace_id and issuer_nif = v_nif
   order by chain_position desc limit 1;

  select coalesce(nullif(timezone, ''), 'Europe/Madrid') into v_tz
    from public.workspaces where id = v_inv.workspace_id;
  v_issue_date := to_char(v_inv.issued_at at time zone v_tz, 'DD-MM-YYYY');
  v_stamp := public.verifactu_timestamp(now(), v_tz);

  if p_kind = 'alta' then
    v_buyer_id := coalesce(nullif(v_buyer ->> 'vat_id', ''), v_buyer ->> 'legal_id', '');
    v_type := case
      when v_inv.total_cents < 0 or coalesce(v_inv.replaces_number, '') <> '' then 'R1'
      when v_buyer_id = '' then 'F2'
      else 'F1' end;
    select coalesce(sum((t ->> 'gross_cents')::bigint), v_inv.total_cents),
           coalesce(sum((t ->> 'vat_cents')::bigint), 0)
      into v_gross, v_tax
      from jsonb_array_elements(coalesce(v_inv.vat_totals, '[]'::jsonb)) t;
    if v_inv.total_cents < 0 then
      v_tax := -abs(v_tax);
      if v_gross > 0 then v_gross := -v_gross; end if;
    end if;
    v_tax_total := public.verifactu_amount(v_tax);
    v_grand_total := public.verifactu_amount(v_gross);
    v_huella := public.verifactu_huella_alta(
      v_nif, v_inv.number, v_issue_date, v_type, v_tax_total, v_grand_total,
      coalesce(v_prev.huella, ''), v_stamp);
  else
    v_issue_date := v_alta.issue_date;
    v_huella := public.verifactu_huella_anulacion(
      v_nif, v_inv.number, v_issue_date, coalesce(v_prev.huella, ''), v_stamp);
  end if;

  insert into public.verifactu_records (
    workspace_id, invoice_id, kind, chain_position, issuer_nif, invoice_number,
    issue_date, invoice_type, tax_total, grand_total, previous_huella,
    previous_number, previous_issue_date, generated_at, huella)
  values (
    v_inv.workspace_id, v_inv.id, p_kind, coalesce(v_prev.chain_position, 0) + 1, v_nif, v_inv.number,
    v_issue_date, v_type, v_tax_total, v_grand_total, coalesce(v_prev.huella, ''),
    coalesce(v_prev.invoice_number, ''), coalesce(v_prev.issue_date, ''), v_stamp, v_huella)
  returning * into v_row;
  return v_row;
end;
$function$
