# SPDX-License-Identifier: AGPL-3.0-or-later
#
# What scripts/payment_sandbox_check.sh meets on this machine instead of a
# hosted backend and a provider, both on 127.0.0.1:
#   * the backend's one address: the two payment functions under
#     /functions/v1/, everything else handed to the local stack;
#   * a stand-in for Stripe that keeps its sessions, answers a repeated
#     Idempotency-Key with the same session, and has a buyer: a short while
#     after a session is opened it is paid and the webhook is notified. An
#     event can be listed and sent again, as Stripe does.
# No key is real and no request leaves the machine.
#
#   sandbox_gateway.py <backend port> <stripe port> <stack url> <order url> <webhook url> <webhook secret> <id prefix>
import hashlib
import hmac
import http.server
import json
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

BACKEND_PORT, STRIPE_PORT = int(sys.argv[1]), int(sys.argv[2])
STACK, ORDER, WEBHOOK, SECRET, PREFIX = sys.argv[3:8]
WEBHOOK_ADDRESS = f'http://127.0.0.1:{BACKEND_PORT}/functions/v1/stripe-webhook'
BUYER_SECONDS = 3
sessions, by_key, events = {}, {}, {}


def notify(event):
    """Posts the event to the webhook handler, signed as Stripe signs it."""
    raw = json.dumps(event).encode()
    stamp = str(int(time.time()))
    signature = hmac.new(SECRET.encode(), stamp.encode() + b'.' + raw, hashlib.sha256).hexdigest()
    request = urllib.request.Request(WEBHOOK, data=raw, headers={
        'Content-Type': 'application/json', 'Stripe-Signature': f't={stamp},v1={signature}'})
    with urllib.request.urlopen(request, timeout=30) as answer:
        print(f'notified {event["id"]}: {answer.status}', flush=True)


def buy(sid):
    """The buyer pays the session, and the provider says so."""
    sessions[sid].update(payment_status='paid', status='complete')
    event = {'id': f'evt_{sid}', 'object': 'event', 'type': 'checkout.session.completed',
             'api_version': '2025-08-27.basil', 'data': {'object': dict(sessions[sid])}}
    events[event['id']] = event
    notify(event)


class Answering(http.server.BaseHTTPRequestHandler):
    def body(self):
        return self.rfile.read(int(self.headers.get('Content-Length') or 0))

    def answer(self, status, raw, kind='application/json', extra=()):
        self.send_response(status)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(raw)))
        for name, value in extra:
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(raw)

    def log_message(self, *a):
        pass


class Stripe(Answering):
    def say(self, status, value):
        self.answer(status, json.dumps(value).encode(), extra=[('Stripe-Version', '2025-08-27.basil')])

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == '/v1/events':
            return self.say(200, {'data': list(reversed(list(events.values())))})
        if path == '/v1/webhook_endpoints':
            return self.say(200, {'data': [{'id': 'we_local', 'url': WEBHOOK_ADDRESS}]})
        sid = path.rsplit('/', 1)[-1]
        if path.startswith('/v1/checkout/sessions/') and sid in sessions:
            return self.say(200, sessions[sid])
        self.say(404, {'error': {'message': 'not found'}})

    def do_POST(self):
        form = dict(urllib.parse.parse_qsl(self.body().decode()))
        parts = self.path.strip('/').split('/')
        if parts[:2] == ['v1', 'events'] and parts[-1] == 'retry' and parts[2] in events:
            notify(events[parts[2]])
            return self.say(200, events[parts[2]])
        if self.path != '/v1/checkout/sessions':
            return self.say(404, {'error': {'message': 'unknown endpoint'}})
        key = self.headers.get('Idempotency-Key')
        if key in by_key:
            return self.say(200, sessions[by_key[key]])
        sid = f'{PREFIX}_{len(sessions) + 1}'
        by_key[key] = sid
        sessions[sid] = {
            'id': sid, 'object': 'checkout.session', 'payment_intent': f'pi_{sid}',
            'client_reference_id': form.get('client_reference_id'),
            'amount_total': int(form.get('line_items[0][price_data][unit_amount]', '0')),
            'currency': form.get('line_items[0][price_data][currency]'),
            'payment_status': 'unpaid', 'status': 'open', 'url': f'https://checkout.example.test/{sid}'}
        threading.Timer(BUYER_SECONDS, buy, [sid]).start()
        self.say(200, sessions[sid])


class Backend(Answering):
    def forward(self):
        target = {'/functions/v1/create-payment-order': ORDER,
                  '/functions/v1/stripe-webhook': WEBHOOK}.get(self.path, STACK + self.path)
        body = self.body()
        headers = {k: v for k, v in self.headers.items() if k.lower() not in ('host', 'content-length', 'connection')}
        request = urllib.request.Request(target, data=body or None, headers=headers, method=self.command)
        try:
            with urllib.request.urlopen(request, timeout=60) as reply:
                self.answer(reply.status, reply.read(), reply.headers.get('Content-Type', 'application/json'))
        except urllib.error.HTTPError as refused:
            self.answer(refused.code, refused.read(), refused.headers.get('Content-Type', 'application/json'))

    do_GET = do_POST = do_DELETE = do_PUT = do_PATCH = forward


threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1', STRIPE_PORT), Stripe).serve_forever, daemon=True).start()
http.server.ThreadingHTTPServer(('127.0.0.1', BACKEND_PORT), Backend).serve_forever()
