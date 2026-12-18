-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (setup_numbering_plan restated whole from 0582: two more journals and their feature check; nothing else changes)
--
-- #4996 (with #5007) -- the assistant's number-series operation knows the quotation and sales-order series.
--
-- Quotations and sales orders have their own series (journals 'quote' and 'order', 1115 and 1160), listed on the
-- number sequences page while the business makes those documents (customerQuotes, salesOrders). The assistant's
-- set_number_sequence read and changed only the five older series. It now takes the two, under the same rules and
-- the same confirmation in the app, and refuses a series the business does not make (validation_error before anyone
-- is asked), as the page does not show it.
-- restates 0582
create or replace function public.setup_numbering_plan(p_workspace_id uuid, p_args jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_seq public.number_sequences;
  v_now jsonb;
  v_new jsonb;
  v_changes jsonb := '[]'::jsonb;
  k text;
begin
  if not (p_args->>'journal' = any (array['invoice', 'credit_note', 'vat_declaration', 'member', 'payment', 'quote', 'order'])) then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'journal_unknown', 'journal', p_args->>'journal'), 'unknown journal');
  end if;
  -- the series of quotations and of sales orders exist while the business makes those documents, as on the series page
  if (p_args->>'journal' = 'quote' and not public.feature_effective(p_workspace_id, 'customerQuotes'))
     or (p_args->>'journal' = 'order' and not public.feature_effective(p_workspace_id, 'salesOrders')) then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'journal_off', 'journal', p_args->>'journal'),
      'this business makes no such documents');
  end if;
  select * into v_seq from public.number_sequences
   where workspace_id = p_workspace_id and journal = p_args->>'journal';
  if v_seq.journal is null then
    select p_workspace_id, p_args->>'journal', d.prefix, '', d.date_part, 4, d.reset, true, '', 1
      into v_seq.workspace_id, v_seq.journal, v_seq.prefix, v_seq.suffix, v_seq.date_part, v_seq.digits,
           v_seq.reset, v_seq.gapless, v_seq.period_key, v_seq.next_value
      from public.number_sequence_defaults(p_args->>'journal') d;
  end if;
  v_now := jsonb_build_object('prefix', v_seq.prefix, 'suffix', v_seq.suffix, 'date_part', v_seq.date_part,
    'digits', v_seq.digits, 'reset', v_seq.reset, 'next_value', v_seq.next_value);
  v_new := v_now;
  foreach k in array array['prefix', 'suffix', 'date_part', 'digits', 'reset', 'next_value'] loop
    if p_args ? k then v_new := jsonb_set(v_new, array[k], p_args->k); end if;
  end loop;
  if (v_new->>'next_value')::bigint < v_seq.next_value then
    perform public.refuse('DKS02', '{"reason": "next_value_backwards"}'::jsonb, 'a sequence never goes backwards');
  end if;
  if not public.number_sequence_pair_valid(v_new->>'date_part', v_new->>'reset') then
    perform public.refuse('DKS02', '{"reason": "reset_more_often_than_date"}'::jsonb,
      'a number series cannot restart more often than it prints its date');
  end if;
  if public.number_sequence_date_rank(v_new->>'date_part') < public.number_sequence_date_rank(v_seq.date_part)
     and v_seq.next_value > 1 and v_new->>'prefix' = v_seq.prefix and v_new->>'suffix' = v_seq.suffix then
    perform public.refuse('DKS02', '{"reason": "date_removed_needs_new_affix"}'::jsonb,
      'removing the date from a series that issued numbers needs a new prefix or suffix');
  end if;
  foreach k in array array['prefix', 'suffix', 'date_part', 'digits', 'reset', 'next_value'] loop
    if v_new->k <> v_now->k then
      v_changes := v_changes || jsonb_build_object('field', k, 'from', v_now->k, 'to', v_new->k);
    end if;
  end loop;
  return jsonb_build_object('journal', v_seq.journal, 'changes', v_changes, 'values', v_new,
    'revision', md5(coalesce(to_jsonb(v_seq)::text, '')));
end;
$fn$;
revoke execute on function public.setup_numbering_plan(uuid, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1189);
