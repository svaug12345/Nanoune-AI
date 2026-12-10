# Test du relais (worker/) : comptes, connexion, mot de passe oublié, journal, plafond,
# et (1.11.0) famille : rôles parent / enfant, foyers, invitations, vue parent, contextes.
# Rien de réel n'est appelé : faux Claude (faux_claude.py), faux Resend et fausse Sheet
# (faux_services.py), relais lancé en local sur une copie (preparer_worker.sh).
#
#   python3 outils_test/test_comptes.py [durée du lien en secondes, la même que preparer_worker.sh]
import json, re, sys, time, urllib.request, urllib.parse, urllib.error

RELAIS = 'http://127.0.0.1:8787'
FAUX = 'http://127.0.0.1:8798'
DUREE_LIEN = int(sys.argv[1]) if len(sys.argv) > 1 else 6
NANON = 'nanon.test@example.com'
MDP = 'tortue-verte-42'       # mots de passe de test, sans valeur
MDP2 = 'girafe-bleue-77'
ok_total = 0

def appel(methode, chemin, corps=None, entetes=None, base=RELAIS, formulaire=None):
    """Renvoie (statut, réponse) ; la réponse est décodée si c'est du JSON."""
    data, h = None, dict(entetes or {})
    if corps is not None:
        data = json.dumps(corps).encode(); h['content-type'] = 'application/json'
    if formulaire is not None:
        data = urllib.parse.urlencode(formulaire).encode(); h['content-type'] = 'application/x-www-form-urlencoded'
    req = urllib.request.Request(base + chemin, data=data, headers=h, method=methode)
    try:
        r = urllib.request.urlopen(req, timeout=30); statut, texte = r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        statut, texte = e.code, e.read().decode()
    try: return statut, json.loads(texte)
    except ValueError: return statut, texte

def verifie(nom, condition, detail=''):
    global ok_total
    print(('✅ ' if condition else '❌ ') + nom + ('' if condition else f'   → {detail}'), flush=True)
    if not condition: sys.exit(1)
    ok_total += 1

def session(jeton): return {'authorization': 'Bearer ' + jeton}

def mail_suivant(avant):
    """Attend qu'un nouveau mail arrive au faux Resend et le renvoie."""
    for _ in range(40):
        _, m = appel('GET', '/dernier-mail', base=FAUX)
        if m and m != avant: return m
        time.sleep(0.25)
    return None

def dernier_mail(): return appel('GET', '/dernier-mail', base=FAUX)[1]

# ---------- L'ancien code d'accès marche toujours ----------
s, r = appel('GET', '/config', entetes={'x-code': 'test'})
verifie("ancien code d'accès : toujours accepté", s == 200 and r['profil'] == 'nanon' and r['compte'] == '', r)
s, r = appel('GET', '/config', entetes={'x-code': 'faux'})
verifie("mauvais code d'accès : refusé", s == 401, r)

# ---------- Création de compte ----------
s, r = appel('POST', '/compte/creer', {'email': 'intrus@example.com', 'motDePasse': MDP})
verifie('adresse non autorisée : création refusée (403)', s == 403 and 'autorisée' in r['erreur'], r)
verifie('adresse non autorisée : aucun mail envoyé', dernier_mail() is None)
s, r = appel('POST', '/compte/creer', {'email': NANON, 'motDePasse': 'court'})
verifie('mot de passe trop court : refusé', s == 400, r)
# L'adresse est tapée avec des majuscules et un espace : elle doit être reconnue quand même.
s, r = appel('POST', '/compte/creer', {'email': ' Nanon.TEST@Example.com', 'motDePasse': MDP})
verifie('création : demande acceptée, le code ne revient pas dans la réponse', s == 200 and r == {'ok': True}, r)
m = dernier_mail()
verifie('création : mail envoyé à la bonne adresse par le bon expéditeur',
        m and m['to'] == [NANON] and m['from'] == 'Nanoune AI <noreply@baiji.fr>', m)
code = re.search(r'\b(\d{6})\b', m['text']).group(1)
s, r = appel('POST', '/compte/connexion', {'email': NANON, 'motDePasse': MDP})
verifie('compte pas encore confirmé : connexion impossible', s == 401, r)
mauvais = '000000' if code != '000000' else '111111'
s, r = appel('POST', '/compte/confirmer', {'email': NANON, 'code': mauvais})
verifie('mauvais code de confirmation : refusé', s == 401, r)
s, r = appel('POST', '/compte/confirmer', {'email': NANON, 'code': code})
verifie('bon code : compte créé et session ouverte', s == 200 and len(r['jeton']) >= 40 and r['email'] == NANON, r)
jeton = r['jeton']
verifie('la session expire dans 30 jours', 29 * 86400 < r['expire'] - time.time() < 31 * 86400, r)
s, r = appel('POST', '/compte/confirmer', {'email': NANON, 'code': code})
verifie('le code ne sert qu\'une fois', s == 410, r)
s, r = appel('POST', '/compte/creer', {'email': NANON, 'motDePasse': MDP})
verifie('deuxième création pour la même adresse : refusée (409)', s == 409, r)

# ---------- Session ----------
s, r = appel('GET', '/config', entetes=session(jeton))
verifie('session : donne accès au coffre de Nanon, rattaché à son adresse',
        s == 200 and r['profil'] == 'nanon' and r['compte'] == NANON and r['prenom'] == 'Nanon', r)
s, r = appel('GET', '/config', entetes=session('jeton-invente'))
verifie('jeton inventé : refusé, l\'appli est prévenue', s == 401 and r.get('session') is True, r)

# ---------- Connexion ----------
s, r = appel('POST', '/compte/connexion', {'email': NANON, 'motDePasse': 'pas-le-bon-mot'})
verifie('mauvais mot de passe : refusé', s == 401 and r['erreur'] == 'Adresse mail ou mot de passe incorrect.', r)
s, r2 = appel('POST', '/compte/connexion', {'email': 'papa@example.com', 'motDePasse': MDP})
verifie('adresse sans compte : même message (on ne révèle rien)', s == 401 and r2['erreur'] == r['erreur'], r2)
s, r = appel('POST', '/compte/connexion', {'email': 'NANON.test@example.com', 'motDePasse': MDP})
verifie('bon mot de passe : connexion (2e appareil)', s == 200 and r['jeton'] != jeton, r)
jeton_web = r['jeton']

# ---------- Claude, plafond et journal par compte ----------
demande = {'model': 'claude-opus-5-5', 'max_tokens': 10, 'stream': True, 'messages': [{'role': 'user', 'content': 'Bonjour'}]}
s, r = appel('POST', '/claude', demande, session(jeton))
verifie('Claude répond à travers le relais avec la session', s == 200 and 'ponse 1' in r, r)
time.sleep(1)  # la dépense est comptée juste après la fin de la réponse
s, r = appel('GET', '/config', entetes=session(jeton_web))
depense = r['depenseJour']
verifie('la dépense du jour est comptée sur le compte (vue depuis l\'autre appareil)', depense > 0, r)
s, r = appel('POST', '/claude', demande, {'x-code': 'faux'})
verifie('Claude sans session ni code : refusé', s == 401, r)

ligne = {'date': '2026-12-09T10:00:00', 'prenom': 'Nanon', 'type': 'écrit', 'conversation': 'Test', 'question': 'depuis le téléphone',
         'appareil': 'android', 'compte': 'tricheur@example.com'}
s, r = appel('POST', '/log', {'rows': [ligne]}, session(jeton))
verifie('journal : ligne acceptée', s == 200 and r['ok'] is True, r)
s, r = appel('POST', '/log', {'rows': [dict(ligne, question='depuis le web', appareil='web')]}, session(jeton_web))
_, journal = appel('GET', '/journal', base=FAUX)
verifie('journal : les lignes du téléphone et du web portent l\'adresse du compte (écrite par le serveur)',
        [l['compte'] for l in journal] == [NANON, NANON] and [l['appareil'] for l in journal] == ['android', 'web'], journal)
s, r = appel('POST', '/log', {'rows': [dict(ligne, question='avec le code')]}, {'x-code': 'test'})
_, journal = appel('GET', '/journal', base=FAUX)
verifie('journal : avec l\'ancien code, la ligne dit « nanon (code d\'accès) »', journal[-1]['compte'] == "nanon (code d'accès)", journal[-1])

# ---------- Un deuxième compte a son propre coffre et son propre plafond ----------
avant = dernier_mail()
s, r = appel('POST', '/compte/creer', {'email': 'papa@example.com', 'motDePasse': MDP2})
code = re.search(r'\b(\d{6})\b', mail_suivant(avant)['text']).group(1)
s, r = appel('POST', '/compte/confirmer', {'email': 'papa@example.com', 'code': code})
jeton_papa = r['jeton']
s, r = appel('GET', '/config', entetes=session(jeton_papa))
verifie('deuxième compte : autre coffre, dépense à zéro (plafond par compte)',
        r['profil'] == 'seb' and r['compte'] == 'papa@example.com' and r['depenseJour'] == 0, r)
s, r = appel('POST', '/log', {'rows': [dict(ligne, question='papa')]}, session(jeton_papa))
_, journal = appel('GET', '/journal', base=FAUX)
verifie('journal : la ligne de papa porte l\'adresse de papa', journal[-1]['compte'] == 'papa@example.com', journal[-1])
s, r = appel('PUT', '/data/conversations/c1', {'titre': 'secret de Nanon'}, session(jeton))
s, r = appel('GET', '/changes?depuis=0', entetes=session(jeton_papa))
verifie('les conversations de Nanon ne sont pas visibles depuis le compte de papa', r['docs'] == [], r)
s, r = appel('GET', '/changes?depuis=0', entetes={'x-code': 'test'})
verifie('compte et ancien code de Nanon ouvrent le même coffre (rien n\'est perdu)', len(r['docs']) == 1, r)

# =====================================================================
# 1.11.0 — Famille : rôles, foyers, invitations, vue parent, contextes
# =====================================================================
def enfant(adresse): return {'x-enfant': adresse}

s, r = appel('GET', '/config', entetes=session(jeton_papa))
verifie('papa (secret ADMINISTRATEUR) est parent, administrateur, et voit Nanon parmi ses enfants',
        r['role'] == 'parent' and r['admin'] is True and NANON in [e['email'] for e in r['enfants']], r)
s, r = appel('GET', '/config', entetes=session(jeton))
verifie('Nanon est une enfant : pas administratrice, pas de liste d\'enfants',
        r['role'] == 'enfant' and r['admin'] is False and r['enfants'] == [], r)
s, r = appel('GET', '/famille', entetes=session(jeton))
verifie('écran Famille : refusé à un enfant (403)', s == 403, r)
s, r = appel('POST', '/famille/membre', {'email': 'pirate@example.com', 'role': 'parent', 'foyer': 'f1'}, session(jeton))
verifie('inviter quelqu\'un : refusé à un enfant (403)', s == 403, r)
s, r = appel('GET', '/famille', entetes=session(jeton_papa))
membres = r['foyers'][0]['membres']
fiche_nanon = [m for m in membres if m['email'] == NANON][0]
verifie('écran Famille (papa) : les personnes déjà autorisées sont reprises, avec la dépense du jour',
        s == 200 and len(r['foyers']) == 1 and len(membres) == 3 and fiche_nanon['depenseJour'] > 0 and fiche_nanon['compteCree'] is True, r)
verifie('écran Famille : ni coffre ni contexte dans la réponse', 'coffre' not in fiche_nanon and 'ctx_parent' not in fiche_nanon, fiche_nanon)

# Papa invite un autre foyer : une cousine (parent) et son fils (enfant, en 5e).
avant = dernier_mail()
s, r = appel('POST', '/famille/membre', {'email': 'Cousine@Example.com', 'role': 'parent', 'prenom': 'Zoé',
                                         'nouveauFoyer': 'Les cousins', 'plafond': 0.5}, session(jeton_papa))
m = mail_suivant(avant)
verifie('invitation d\'un parent dans un nouveau foyer : mail d\'invitation envoyé',
        s == 200 and r['nouveau'] and r['mailEnvoye'] and m['to'] == ['cousine@example.com'] and 'invité' in m['subject'], (r, m))
s, r = appel('GET', '/famille', entetes=session(jeton_papa))
foyer_cousins = [f for f in r['foyers'] if f['nom'] == 'Les cousins'][0]['id']
s, r = appel('POST', '/famille/membre', {'email': 'petit@example.com', 'role': 'enfant', 'prenom': 'Tom',
                                         'foyer': foyer_cousins, 'classe': '5e'}, session(jeton_papa))
verifie('invitation d\'un enfant dans ce foyer', s == 200 and r['nouveau'], r)

def creer_compte(adresse, mdp):
    avant = dernier_mail()
    appel('POST', '/compte/creer', {'email': adresse, 'motDePasse': mdp})
    code = re.search(r'\b(\d{6})\b', mail_suivant(avant)['text']).group(1)
    return appel('POST', '/compte/confirmer', {'email': adresse, 'code': code})[1]['jeton']

jeton_cousine = creer_compte('cousine@example.com', MDP)
jeton_tom = creer_compte('petit@example.com', MDP2)
s, r = appel('GET', '/config', entetes=session(jeton_cousine))
verifie('la cousine : parent, pas administratrice, son seul enfant est Tom, plafond réglé à 0,50 $',
        r['role'] == 'parent' and r['admin'] is False and [e['email'] for e in r['enfants']] == ['petit@example.com']
        and r['plafond'] == 0.5 and r['prenom'] == 'Zoé', r)
s, r = appel('GET', '/famille', entetes=session(jeton_cousine))
verifie('écran Famille : refusé à un parent qui n\'est pas l\'administrateur', s == 403, r)

# Tom utilise l'appli : une conversation, et ce qu'il dit de lui-même.
appel('PUT', '/data/conversations/t1', {'titre': 'devoir de Tom'}, session(jeton_tom))
s, r = appel('PUT', '/contexte', {'texte': 'J\'adore le foot'}, session(jeton_tom))
verifie('l\'enfant enregistre son propre contexte', s == 200, r)

# La vue parent : lecture seule, et seulement sur ses propres enfants.
tete = {**session(jeton_cousine), **enfant('petit@example.com')}
s, r = appel('GET', '/changes?depuis=0', entetes=tete)
verifie('le parent lit les conversations de son enfant', s == 200 and [d['id'] for d in r['docs']] == ['t1'], r)
refus = [appel('PUT', '/data/conversations/t1', {'titre': 'modifié'}, tete)[0],
         appel('DELETE', '/data/conversations/t1', entetes=tete)[0],
         appel('PUT', '/data/conversations/t2', {'titre': 'ajout'}, tete)[0],
         appel('POST', '/claude', demande, tete)[0],
         appel('POST', '/log', {'rows': [ligne]}, tete)[0]]
verifie('vue parent : écrire, supprimer, appeler Claude, écrire au journal → tout est refusé (403)', refus == [403] * 5, refus)
s, r = appel('GET', '/changes?depuis=0', entetes=session(jeton_tom))
verifie('…et la conversation de Tom est intacte', [(d['id'], d['doc']['titre']) for d in r['docs']] == [('t1', 'devoir de Tom')], r)
s, r = appel('GET', '/changes?depuis=0', entetes={**session(jeton_cousine), **enfant(NANON)})
verifie('un parent ne peut pas regarder l\'enfant d\'un autre foyer (403)', s == 403, r)
s, r = appel('GET', '/changes?depuis=0', entetes={**session(jeton), **enfant('petit@example.com')})
verifie('un enfant ne peut regarder personne (403)', s == 403, r)
s, r = appel('GET', '/changes?depuis=0', entetes={**session(jeton_tom), **enfant('cousine@example.com')})
verifie('un enfant ne peut pas regarder son parent (403)', s == 403, r)
s, r = appel('GET', '/changes?depuis=0', entetes={**session(jeton_papa), **enfant('cousine@example.com')})
verifie('même l\'administrateur ne lit pas l\'espace d\'un autre parent (403)', s == 403, r)

# Les contextes.
s, r = appel('GET', '/contexte', entetes=tete)
verifie('le parent lit le contexte écrit par son enfant', s == 200 and r['enfant'] == "J'adore le foot" and r['parent'] == '', r)
s, r = appel('PUT', '/contexte', {'texte': 'Tom est dyslexique : MOT-SECRET-PARENT', 'classe': '4e'}, tete)
verifie('le parent écrit son contexte et change la classe', s == 200, r)
s, r = appel('GET', '/contexte', entetes=session(jeton_tom))
verifie('l\'enfant ne reçoit jamais le contexte du parent', 'parent' not in r and 'MOT-SECRET' not in json.dumps(r) and r['enfant'] == "J'adore le foot", r)
s, r = appel('GET', '/config', entetes=session(jeton_tom))
verifie('…ni dans sa configuration ; sa classe est bien passée en 4e', 'MOT-SECRET' not in json.dumps(r) and r['classe'] == '4e', r)
s, r = appel('GET', '/contexte', entetes={**session(jeton), **enfant('petit@example.com')})
verifie('un autre enfant ne peut pas lire ces contextes (403)', s == 403, r)
s, r = appel('PUT', '/contexte', {'texte': 'x'}, {**session(jeton_papa), **enfant('petit@example.com')})
verifie('un parent d\'un autre foyer ne peut pas écrire de contexte (403)', s == 403, r)
s, r = appel('POST', '/claude', dict(demande, system=[{'type': 'text', 'text': 'Consignes de base'}]), session(jeton_tom))
recu = json.load(open('/tmp/derniere_requete.json'))
consignes = ' '.join(b['text'] for b in recu['system'])
verifie('quand Tom écrit au prof, le serveur ajoute sa classe et les deux contextes aux consignes',
        s == 200 and 'Consignes de base' in consignes and 'MOT-SECRET-PARENT' in consignes and 'foot' in consignes and '4e' in consignes, consignes)
verifie('…et la réponse renvoyée à Tom ne contient pas le contexte du parent', 'MOT-SECRET' not in r, r[:200])
s, r = appel('POST', '/claude', dict(demande, system='Consignes de base'), session(jeton_cousine))
recu = json.load(open('/tmp/derniere_requete.json'))
verifie('quand la cousine écrit pour elle-même, le contexte de son fils n\'est pas ajouté', 'MOT-SECRET' not in json.dumps(recu), recu.get('system'))

# Plafond réglé par l'administrateur.
time.sleep(1)
s, r = appel('POST', '/famille/membre', {'email': 'petit@example.com', 'role': 'enfant', 'prenom': 'Tom', 'foyer': foyer_cousins,
                                         'classe': '4e', 'plafond': 0.000001}, session(jeton_papa))
s, r = appel('POST', '/claude', demande, session(jeton_tom))
verifie('plafond baissé par l\'administrateur : Tom est bloqué pour la journée (429)', s == 429 and 'Limite du jour' in r['erreur'], r)
s, r = appel('POST', '/claude', demande, session(jeton_cousine))
verifie('…mais pas sa mère (le plafond est par compte)', s == 200, r if isinstance(r, dict) else '')

# Retirer quelqu'un.
s, r = appel('DELETE', '/famille/membre?email=papa@example.com', entetes=session(jeton_papa))
verifie('le compte administrateur ne peut pas être retiré', s == 400, r)
s, r = appel('DELETE', '/famille/membre?email=petit@example.com', entetes=session(jeton_papa))
s2, r2 = appel('GET', '/config', entetes=session(jeton_tom))
s3, r3 = appel('POST', '/compte/connexion', {'email': 'petit@example.com', 'motDePasse': MDP2})
verifie('personne retirée : session fermée tout de suite, reconnexion impossible', (s, s2, s3) == (200, 401, 401), (r, r2, r3))
s, r = appel('GET', '/config', entetes=session(jeton_cousine))
verifie('…et elle disparaît de la liste des enfants de sa mère', r['enfants'] == [], r)

# ---------- Une adresse autorisée sans coffre précisé reçoit un coffre neuf ----------
avant = dernier_mail()
appel('POST', '/compte/creer', {'email': 'mamie@example.com', 'motDePasse': MDP})
code = re.search(r'\b(\d{6})\b', mail_suivant(avant)['text']).group(1)
s, r = appel('POST', '/compte/confirmer', {'email': 'mamie@example.com', 'code': code})
s, r = appel('GET', '/config', entetes=session(r['jeton']))
verifie('adresse sans coffre précisé : coffre neuf à son nom, prénom tiré de l\'adresse',
        r['profil'] == 'm-mamie-example-com' and r['prenom'] == 'Mamie' and r['depenseJour'] == 0, r)

# ---------- Mot de passe oublié ----------
avant = dernier_mail()
s, r = appel('POST', '/compte/oubli', {'email': 'intrus@example.com'})
s2, r2 = appel('POST', '/compte/oubli', {'email': 'papy@example.com'})
time.sleep(1.5)
verifie('oubli pour une adresse inconnue : même réponse que pour un vrai compte, aucun mail',
        (s, r) == (200, {'ok': True}) and (s2, r2) == (200, {'ok': True}) and dernier_mail() == avant, (r, r2))
s, r = appel('POST', '/compte/oubli', {'email': NANON})
m = mail_suivant(avant)
verifie('oubli : mail envoyé avec un lien', s == 200 and m and m['to'] == [NANON] and '/compte/reinitialiser?jeton=' in m['text'], m)
lien = re.search(r'(/compte/reinitialiser\?jeton=[\w-]+)', m['text']).group(1)
jeton_lien = lien.split('jeton=')[1]
s, r = appel('GET', lien)
verifie('le lien ouvre la page « Nouveau mot de passe »', s == 200 and 'Nouveau mot de passe' in r and 'name="motDePasse"' in r, r[:200])
s, r = appel('GET', lien)
verifie('ouvrir la page deux fois ne consomme pas le lien', s == 200)
s, r = appel('POST', '/compte/reinitialiser', formulaire={'jeton': jeton_lien, 'motDePasse': MDP2, 'confirmation': 'autre-chose'})
verifie('deux mots de passe différents : refusé, le lien reste valable', s == 400 and 'identiques' in r, r[:200])
s, r = appel('POST', '/compte/reinitialiser', formulaire={'jeton': jeton_lien, 'motDePasse': MDP2, 'confirmation': MDP2})
verifie('nouveau mot de passe enregistré', s == 200 and 'est changé' in r, r[:300])
s, r = appel('GET', lien)
verifie('le lien ne marche qu\'une fois (page « Lien expiré »)', s == 410 and 'a expiré ou a déjà servi' in r, r[:200])
s, r = appel('POST', '/compte/reinitialiser', formulaire={'jeton': jeton_lien, 'motDePasse': MDP, 'confirmation': MDP})
verifie('rejouer le formulaire avec le même lien : refusé', s == 410)
s, r = appel('GET', '/config', entetes=session(jeton))
verifie('après le changement, les anciennes sessions sont fermées', s == 401, r)
s, r = appel('POST', '/compte/connexion', {'email': NANON, 'motDePasse': MDP})
verifie('l\'ancien mot de passe ne marche plus', s == 401, r)
s, r = appel('POST', '/compte/connexion', {'email': NANON, 'motDePasse': MDP2})
verifie('le nouveau mot de passe marche', s == 200, r)
jeton = r['jeton']

# ---------- Lien expiré ----------
avant = dernier_mail()
appel('POST', '/compte/oubli', {'email': NANON})
m = mail_suivant(avant)
lien = re.search(r'(/compte/reinitialiser\?jeton=[\w-]+)', m['text']).group(1)
print(f'   (attente de {DUREE_LIEN + 2} s : le lien de test expire au bout de {DUREE_LIEN} s)', flush=True)
time.sleep(DUREE_LIEN + 2)
s, r = appel('GET', lien)
verifie('lien expiré : la page le dit', s == 410 and 'a expiré ou a déjà servi' in r, r[:200])
s, r = appel('POST', '/compte/reinitialiser', formulaire={'jeton': lien.split('jeton=')[1], 'motDePasse': MDP, 'confirmation': MDP})
verifie('lien expiré : impossible de changer le mot de passe', s == 410)
s, r = appel('POST', '/compte/connexion', {'email': NANON, 'motDePasse': MDP2})
verifie('après un lien expiré, le mot de passe n\'a pas changé', s == 200, r)

# ---------- Déconnexion ----------
s, r = appel('POST', '/compte/deconnexion', entetes=session(jeton))
s, r = appel('GET', '/config', entetes=session(jeton))
verifie('déconnexion : le jeton ne vaut plus rien', s == 401, r)

# ---------- Freins anti-abus ----------
statuts = [appel('POST', '/compte/connexion', {'email': 'papa@example.com', 'motDePasse': f'essai-numero-{i}'})[0] for i in range(9)]
# (papa a déjà raté un essai plus haut : il lui en reste 7 sur les 8 permis par quart d'heure)
verifie('8 mauvais mots de passe en un quart d\'heure : les essais suivants sont bloqués (429)', statuts == [401] * 7 + [429] * 2, statuts)
s, r = appel('POST', '/compte/connexion', {'email': 'papa@example.com', 'motDePasse': MDP2})
verifie('pendant le blocage, même le bon mot de passe attend', s == 429, r)
s, r = appel('GET', '/config', entetes=session(jeton_papa))
verifie('…mais la session déjà ouverte de papa continue de marcher', s == 200, r)
s, r = appel('POST', '/compte/creer', None, {'content-type': 'application/json'})
verifie('demande vide ou mal formée : refus propre (400)', s == 400, r)
statuts = [appel('POST', '/compte/oubli', {'email': 'intrus@example.com'})[0] for _ in range(90)]
verifie('trop de demandes depuis le même appareil : bloqué (429)', 429 in statuts and statuts[-1] == 429, statuts)

print(f'\n{ok_total} vérifications réussies.', flush=True)
