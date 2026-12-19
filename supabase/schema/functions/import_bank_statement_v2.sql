-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_bank_statement_v2(p_workspace_id uuid, p_bank_account_id uuid, p_statement jsonb, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_bank public.bank_accounts;
  v_max int;
  v_n int;
  v_existing uuid;
  v_id uuid;
  v_named text := btrim(coalesce(p_statement ->> 'account', ''));
  v_account text;
  v_currency text := coalesce(p_statement ->> 'currency', '');
  v_sha text := coalesce(p_statement ->> 'source_sha256', '');
  v_line jsonb;
  v_pos int := 0;
  v_booking date;
  v_value date;
  v_amount bigint;
  v_tx text;
  v_hash text;
  v_movement text;
  v_like uuid;
  v_created int := 0;
  v_known int := 0;
  v_review int := 0;
begin
  v_me := public.bank_import_actor(p_workspace_id, 'issueInvoices');
  if p_bank_account_id is null then
    raise exception 'pick the bank account this statement is of' using errcode = 'DKB03', detail = '{"reason": "bank_account"}';
  end if;
  select * into v_bank from public.bank_accounts where id = p_bank_account_id and workspace_id = p_workspace_id;
  if v_bank.id is null or v_bank.archived then
    raise exception 'this is no bank account the business imports into' using errcode = 'DKB03',
      detail = '{"reason": "bank_account"}';
  end if;
  if v_named <> '' and not (public.bank_account_key(v_named) = any (public.bank_account_keys(v_bank))) then
    raise exception 'the file is of the account %, not of %', v_named, v_bank.name using errcode = 'DKB03',
      detail = jsonb_build_object('reason', 'other_account', 'name', v_named)::text;
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' then
    raise exception 'the statement has no movements' using errcode = 'DKB03';
  end if;
  v_n := jsonb_array_length(p_lines);
  v_max := (public.setting_value(p_workspace_id, 'bank.import_max_lines') #>> '{}')::int;
  if pg_column_size(p_lines) > (public.setting_value(p_workspace_id, 'bank.import_max_bytes') #>> '{}')::bigint then
    raise exception 'the statement is larger than this server imports' using errcode = 'DKB03';
  end if;
  if v_n = 0 then raise exception 'the statement has no movements' using errcode = 'DKB03'; end if;
  if v_n > v_max then
    raise exception 'the statement has % movements, more than the % one import takes', v_n, v_max
      using errcode = 'DKB03';
  end if;
  if v_sha !~ '^[0-9a-f]{64}$' then raise exception 'the file digest is not a sha256' using errcode = 'DKB03'; end if;
  if v_currency <> v_bank.currency then
    raise exception 'the statement is in %, the account in %', v_currency, v_bank.currency using errcode = 'DKB03',
      detail = '{"reason": "currency"}';
  end if;
  -- the name the statement is kept under: the file's own, else the account's
  v_account := left(upper(coalesce(nullif(v_named, ''), v_bank.name)), 64);

  -- One import per account at a time: the bank ids and the resemblances are read and written under the same lock.
  perform pg_advisory_xact_lock(hashtext('bank_account:' || p_bank_account_id::text));

  select s.id into v_existing from public.bank_statements s
   where s.workspace_id = p_workspace_id and s.source_sha256 = v_sha;
  if v_existing is not null then
    return jsonb_build_object('statement_id', v_existing, 'repeated', true,
      'created', 0, 'known', v_n, 'review', 0);
  end if;

  insert into public.bank_statements
    (workspace_id, bank_account_id, format, account, currency, statement_ref, source_sha256, file_name,
     period_from, period_to, opening_cents, closing_cents, imported_by_member_id)
  select p_workspace_id, p_bank_account_id, p_statement ->> 'format', v_account, v_currency,
         coalesce(p_statement ->> 'statement_ref', ''), v_sha,
         left(coalesce(p_statement ->> 'file_name', ''), 255),
         min((l ->> 'booking_date')::date), max((l ->> 'booking_date')::date),
         (p_statement ->> 'opening_cents')::bigint, (p_statement ->> 'closing_cents')::bigint, v_me
    from jsonb_array_elements(p_lines) l
  returning id into v_id;

  for v_line in select value from jsonb_array_elements(p_lines) loop
    v_pos := v_pos + 1;
    if coalesce(v_line ->> 'currency', '') <> v_currency then
      raise exception 'movement % is in another currency than its statement', v_pos using errcode = 'DKB03';
    end if;
    v_booking := (v_line ->> 'booking_date')::date;
    v_value := coalesce((v_line ->> 'value_date')::date, v_booking);
    v_amount := (v_line ->> 'amount_cents')::bigint;
    v_tx := btrim(coalesce(v_line ->> 'transaction_id', ''));
    -- the bank's own id names one movement of the account, whatever name its earlier files gave the account
    if v_tx <> '' and exists (
      select 1 from public.bank_statement_lines b
       where b.bank_account_id = p_bank_account_id and b.transaction_id = v_tx) then
      v_known := v_known + 1;
      continue;
    end if;
    v_hash := public.bank_line_hash(v_account, v_booking, v_value, v_amount, v_currency,
      coalesce(v_line ->> 'reference', ''), coalesce(v_line ->> 'end_to_end_id', ''),
      coalesce(v_line ->> 'counterparty_iban', ''), coalesce(v_line ->> 'remittance', ''));
    v_movement := public.bank_movement_hash(v_booking, v_value, v_amount, v_currency,
      coalesce(v_line ->> 'reference', ''), coalesce(v_line ->> 'end_to_end_id', ''),
      coalesce(v_line ->> 'counterparty_iban', ''), coalesce(v_line ->> 'remittance', ''));
    v_like := null;
    if v_tx = '' then
      select b.id into v_like from public.bank_statement_lines b
       where b.bank_account_id = p_bank_account_id and b.movement_hash = v_movement and b.statement_id <> v_id
       order by b.created_datetime limit 1;
    end if;
    insert into public.bank_statement_lines
      (workspace_id, statement_id, bank_account_id, account, position, booking_date, value_date, amount_cents,
       currency, transaction_id, counterparty_name, counterparty_iban, reference,
       end_to_end_id, remittance, line_hash, movement_hash, state, resembles_line_id, kind)
    values
      (p_workspace_id, v_id, p_bank_account_id, v_account, v_pos, v_booking, v_value, v_amount, v_currency, v_tx,
       coalesce(v_line ->> 'counterparty_name', ''), coalesce(v_line ->> 'counterparty_iban', ''),
       coalesce(v_line ->> 'reference', ''), coalesce(v_line ->> 'end_to_end_id', ''),
       coalesce(v_line ->> 'remittance', ''), v_hash, v_movement,
       case when v_like is null then 'open' else 'review' end, v_like,
       -- #5205: the kind the bank's label named, by its name; another shape is stored as none.
       case when v_line ->> 'kind' ~ '^[a-z][A-Za-z]{0,39}$' then v_line ->> 'kind' end);
    if v_like is null then v_created := v_created + 1; else v_review := v_review + 1; end if;
  end loop;

  return jsonb_build_object('statement_id', v_id, 'repeated', false,
    'created', v_created, 'known', v_known, 'review', v_review);
end;
$function$
