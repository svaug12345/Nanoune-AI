# Faux API Claude : répond en SSE avec un bloc thinking + texte.
import sys; print("faux Claude prêt", flush=True)
import json, http.server
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n=int(self.headers.get('content-length',0)); body=json.loads(self.rfile.read(n))
        open('/tmp/derniere_requete.json','w').write(json.dumps(body))
        print('REQUETE CLAUDE reçue :', len(body['messages']), 'message(s)', flush=True)
        self.send_response(200); self.send_header('content-type','text/event-stream'); self.end_headers()
        ev=[('message_start',{'type':'message_start','message':{'model':'claude-opus-5-5','usage':{'input_tokens':10,'output_tokens':1}}}),
            ('content_block_start',{'type':'content_block_start','index':0,'content_block':{'type':'thinking','thinking':'','signature':''}}),
            ('content_block_delta',{'type':'content_block_delta','index':0,'delta':{'type':'thinking_delta','thinking':'hmm'}}),
            ('content_block_delta',{'type':'content_block_delta','index':0,'delta':{'type':'signature_delta','signature':'sig'}}),
            ('content_block_stop',{'type':'content_block_stop','index':0}),
            ('content_block_start',{'type':'content_block_start','index':1,'content_block':{'type':'text','text':''}}),
            ('content_block_delta',{'type':'content_block_delta','index':1,'delta':{'type':'text_delta','text':'Réponse %d'%len(body['messages'])}}),
            ('content_block_stop',{'type':'content_block_stop','index':1}),
            ('message_delta',{'type':'message_delta','delta':{'stop_reason':'end_turn'},'usage':{'output_tokens':5}}),
            ('message_stop',{'type':'message_stop'})]
        for e,d in ev: self.wfile.write(f"event: {e}\ndata: {json.dumps(d)}\n\n".encode()); self.wfile.flush()
http.server.ThreadingHTTPServer(('127.0.0.1',8799),H).serve_forever()
