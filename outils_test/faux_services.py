# Faux Resend + fausse Google Sheet, pour tester la connexion sans envoyer de vrai mail
# ni écrire dans le vrai journal (lancé par .github/workflows/test-web.yml).
#
#   POST /emails        ce que le relais enverrait à Resend : le mail est gardé en mémoire
#   GET  /dernier-mail  le dernier mail reçu (JSON), pour y lire le code ou le lien
#   POST /exec          ce que le relais enverrait au script Apps Script : répond « ok »
#   GET  /journal       toutes les lignes de journal reçues (JSON)
import json, http.server
print("faux Resend et fausse Sheet prêts", flush=True)
mails, lignes = [], []
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _rep(self, corps, type_='application/json'):
        b = corps.encode()
        self.send_response(200); self.send_header('content-type', type_)
        self.send_header('content-length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get('content-length', 0))))
        if self.path.startswith('/emails'):
            # Comme le vrai Resend : refuse si la clé n'est pas transmise.
            if not self.headers.get('authorization', '').startswith('Bearer '):
                self.send_response(401); self.end_headers(); return
            mails.append(body)
            print('MAIL pour', body['to'], ':', body['subject'], flush=True)
            self._rep(json.dumps({'id': 'faux-%d' % len(mails)}))
        else:
            lignes.extend(body.get('rows', []))
            for r in body.get('rows', []):
                print('JOURNAL', r.get('compte'), '|', r.get('appareil'), '|', r.get('type'), '|', r.get('question', '')[:40], flush=True)
            self._rep('ok', 'text/plain')
    def do_GET(self):
        if self.path.startswith('/dernier-mail'): self._rep(json.dumps(mails[-1] if mails else None))
        else: self._rep(json.dumps(lignes))
http.server.ThreadingHTTPServer(('127.0.0.1', 8798), H).serve_forever()
