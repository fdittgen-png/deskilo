-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_delivery_file_into_inbox_v1(p_delivery_id uuid, p_syntax text, p_parsed jsonb, p_all_the_same boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- as many characters as einvoice_inbox.source_xml takes
  c_longest constant integer := 5000000;
  v_doc public.einvoice_deliveries := public.einvoice_delivery_open_to_file(p_delivery_id);
  v_xml text;
  v_taken record;
begin
  if v_doc.state = 'waiting' or v_doc.state = 'set_aside' and coalesce(p_all_the_same, false) then
    v_xml := public.einvoice_delivery_xml(v_doc);
    if v_xml is null then
      v_doc.state := 'unreadable'; v_doc.reason := 'encoding';
    elsif char_length(v_xml) > c_longest then
      v_doc.state := 'unreadable'; v_doc.reason := 'too_large';
    else
      -- a document nobody has seen set aside is compared, whatever the caller asks for
      select * into v_taken from public.einvoice_inbox_take(v_doc.workspace_id, p_syntax, v_xml, p_parsed, v_doc.state = 'waiting');
      v_doc.inbox_id := v_taken.inbox_id;
      v_doc.state := case when v_taken.inbox_id is not null then 'filed'
                          when v_taken.outcome = 'totals_differ' then 'unreadable' else 'set_aside' end;
      v_doc.reason := case when v_taken.inbox_id is null then v_taken.outcome end;
    end if;
    update public.einvoice_deliveries set state = v_doc.state, reason = v_doc.reason, inbox_id = v_doc.inbox_id where id = v_doc.id;
  end if;
  return jsonb_build_object('state', v_doc.state, 'reason', v_doc.reason, 'inbox_id', v_doc.inbox_id);
end;
$function$
