-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_credit_invoice(p_invoice_id uuid, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_day date DEFAULT NULL::date, p_way text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_note text := btrim(coalesce(p_note, ''));
  v_has_policy boolean;
  v_first boolean;
  v_event_id uuid;
  v_payout_id uuid;
  v_refund_id uuid;
  v_due bigint;
  v_amount int;
  v_at timestamptz;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.issuing_member(v_invoice.workspace_id);
  -- The credited invoice is locked with its credit note, by id: a payment of it, or the payout of another of its credit
  -- notes, is counted before or after this one, never beside it.
  perform 1 from public.invoices i
   where i.id in (p_invoice_id, v_invoice.credit_of_invoice_id) order by i.id for update;
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_invoice.total_cents >= 0 then
    raise exception 'not a credit note' using errcode = 'DKB02';
  end if;
  if p_way is not null and p_way not in ('cash', 'transfer', 'card', 'other', 'credit') then
    raise exception 'unknown way of paying back' using errcode = 'DKB02', detail = 'refund_way';
  end if;
  if p_amount_cents <= 0 then
    raise exception 'the amount to pay back is more than zero' using errcode = 'DKB02', detail = 'refund_amount';
  end if;
  v_first := not exists (select 1 from public.invoice_matches where invoice_id = p_invoice_id);
  if exists (select 1 from public.invoice_matches
              where invoice_id = p_invoice_id and (status <> 'confirmed' or resolution <> 'refunded'))
     or exists (select 1 from public.credit_note_refunds where invoice_id = p_invoice_id and status = 'pending') then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  v_due := public.credit_note_refund_due_cents(p_invoice_id);
  if v_due <= 0 and not v_first then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  if v_due <= 0 then
    raise exception 'nothing is to be paid back on this credit note' using errcode = 'DKI11';
  end if;
  if p_amount_cents > v_due then
    raise exception 'more is to be paid back than is still due on this credit note' using errcode = 'DK409';
  end if;
  v_amount := coalesce(p_amount_cents, v_due);
  v_at := coalesce((p_day + time '12:00') at time zone (
    select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = v_invoice.workspace_id), now());
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;

  -- money out; a part kept as credit gets its ledger credit once it stands
  if p_way is distinct from 'credit' then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents,
       description, period)
    values
      (v_invoice.workspace_id, v_invoice.member_id, 'charge',
       'refund', v_amount,
       'Refund ' || v_invoice.number
         || case when v_note = '' then '' else ' — ' || v_note end,
       to_char(coalesce(p_day, now()), 'YYYY-MM'))
    returning id into v_payout_id;
  end if;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and vp.event_type = 'invoice_payment');

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_invoice.workspace_id, 'invoice_payment', 'submitted',
     v_actor.id, v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'due_cents', v_invoice.total_cents,
       'paid_cents', v_amount,
       'amount_cents', v_amount,
       'resolution', 'refunded',
       'note', v_note) || jsonb_strip_nulls(jsonb_build_object('day', p_day, 'way', p_way)),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else now() end)
  returning id into v_event_id;

  insert into public.credit_note_refunds
    (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, note, status, event_id, ledger_id, by_name)
  values
    (v_invoice.workspace_id, p_invoice_id, v_invoice.member_id, v_amount, v_at, p_way, v_note, 'pending', v_event_id,
     v_payout_id, coalesce(v_actor_name, ''))
  returning id into v_refund_id;
  if not v_has_policy then
    perform public.credit_note_refund_apply(v_refund_id);
  elsif v_first and p_way is distinct from 'credit' then
    -- the first payout waits as a match; a further part, or one kept as credit, waits as its row alone
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status,
       event_id, credit_ledger_id, by_name)
    values
      (v_invoice.workspace_id, p_invoice_id, v_amount, 'refunded',
       v_note, 'pending', v_event_id, v_payout_id, v_actor_name);
  end if;
end;
$function$
