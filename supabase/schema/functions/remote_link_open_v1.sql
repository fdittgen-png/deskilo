-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_open_v1(p_workspace_id uuid, p_link_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t record;
  v_body text;
begin
  perform public.remote_link_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'managePurchases') then 'buyer' else 'seller' end, false);
  select * into t from public.remote_link_text_read(p_workspace_id, p_link_text);
  v_body := jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.open', 'link_id', t.link_id, 'generation', 1,
    'card', public.remote_link_card(p_workspace_id) - '{name,country,tax_number,trade_business_id}'::text[])::text;
  return jsonb_build_object('server', t.origin,
    -- for a link that is there already: which address it holds until now, when the invitation comes from another
    'renews', (select jsonb_build_object('server', l.peer_origin, 'server_changed', l.peer_origin <> t.origin)
                 from public.remote_business_links l where l.link_id = t.link_id and l.workspace_id = p_workspace_id and l.state <> 'ended'),
    'url', t.origin || '/functions/v1/business-inbox', 'body', v_body, 'headers',
    public.business_message_headers('claim:' || t.link_id, public.remote_link_key(t.ticket, 'deskilo-claim-v1|' || t.link_id), null, gen_random_uuid(), v_body));
end;
$function$
