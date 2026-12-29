-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_claim_put(p_workspace_id uuid, p_link_id uuid, p_origin text, p_ticket text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_nonce text := encode(extensions.gen_random_bytes(32), 'hex');
  v_event uuid;
begin
  insert into public.remote_link_handshakes (link_id, workspace_id, inviting, peer_origin, own_nonce, request_id, ticket_secret_id)
  values (p_link_id, p_workspace_id, false, p_origin, v_nonce, p_request_id, public.remote_link_secret_put(p_ticket));
  v_event := public.business_outbox_put(p_link_id, 'link.claim', jsonb_build_object('nonce', v_nonce,
    'side', (select l.side from public.remote_business_links l where l.link_id = p_link_id), 'card', public.remote_link_card(p_workspace_id)));
  update public.remote_link_handshakes set claim_event_id = v_event where link_id = p_link_id;
  return jsonb_build_object('link_id', p_link_id, 'event_id', v_event, 'replayed', false,
                            'state', (select l.state from public.remote_business_links l where l.link_id = p_link_id));
end;
$function$
