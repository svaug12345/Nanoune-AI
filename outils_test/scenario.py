# Test de bout en bout de la version web (lancé par .github/workflows/test-web.yml) :
# crée un compte (le mail part vers le faux Resend de faux_services.py, où le scénario
# lit le code), envoie un premier message dans une nouvelle conversation, puis un 2e,
# puis « Nouvelle conversation » et encore un premier message.
# 1.10.0 : à la fin, déconnexion, mauvais mot de passe, mot de passe oublié (lien du mail),
# reconnexion, puis l'ancien code d'accès ; et vérification du journal (colonne « Compte »).
# Affiche la console du navigateur et l'arbre d'accessibilité pour comprendre ce qui se passe.
import asyncio, json, os, re, sys, urllib.error, urllib.parse, urllib.request
from playwright.async_api import async_playwright

URL = sys.argv[1]
FAUX = 'http://127.0.0.1:8798'            # faux Resend + fausse Google Sheet
ADRESSE = 'nanon.test@example.com'        # autorisée par outils_test/preparer_worker.sh
MDP, MDP2, MDP3 = 'tortue-verte-42', 'girafe-bleue-77', 'hibou-rouge-19'   # mots de passe de test, sans valeur
RELAIS = 'http://127.0.0.1:8787'
CAPTURES = os.environ.get('CAPTURES', '/tmp/captures')
os.makedirs(CAPTURES, exist_ok=True)

def faux(chemin):
    return json.loads(urllib.request.urlopen(FAUX + chemin, timeout=10).read())

async def mail_suivant(page, avant):
    """Attend le prochain mail reçu par le faux Resend."""
    for _ in range(40):
        m = faux('/dernier-mail')
        if m and m != avant: return m
        await page.wait_for_timeout(250)
    raise Exception('aucun mail reçu')

async def remplir(page, nom, texte):
    """Vide un champ (repéré par son libellé) puis y tape un texte."""
    await page.get_by_label(nom, exact=True).click()
    await page.wait_for_timeout(300)  # le temps que le champ prenne la main
    await page.keyboard.press('Control+A')
    await page.wait_for_timeout(150)
    await page.keyboard.press('Backspace')
    await page.keyboard.type(texte)
    await page.wait_for_timeout(150)

async def voir(page, texte, nom_capture=None):
    """Vérifie qu'un texte est affiché (sinon le scénario s'arrête en erreur)."""
    # On cherche dans l'arbre d'accessibilité : Flutter y regroupe parfois plusieurs lignes.
    for _ in range(60):
        if texte in await page.locator('body').aria_snapshot(): break
        await page.wait_for_timeout(250)
    if nom_capture: await page.screenshot(path=f'{CAPTURES}/{nom_capture}.png')
    assert texte in await page.locator('body').aria_snapshot(), f'texte attendu absent : {texte}'
    print('OK  affiché :', texte, flush=True)

async def etat(page, titre):
    print(f'\n===== {titre} =====', flush=True)
    # Instantané de l'arbre d'accessibilité (rôles + noms), en texte.
    print(await page.locator('body').aria_snapshot(), flush=True)

async def main():
    async with async_playwright() as pw:
        # CHROMIUM : chemin d'un navigateur déjà installé (sinon celui de Playwright).
        nav = await pw.chromium.launch(executable_path=os.environ.get('CHROMIUM') or None)
        page = await nav.new_page(viewport={'width': 1600, 'height': 900})
        page.on('console', lambda m: print('CONSOLE', m.type, m.text[:500], flush=True))
        page.on('pageerror', lambda e: print('ERREUR PAGE', e.message, '\n', (e.stack or '')[:3000], flush=True))
        await page.goto(URL)
        # 1.8.5 : capture de l'écran de chargement stylisé (avant que l'appli s'affiche).
        import base64
        await page.wait_for_timeout(500)
        img = await page.screenshot(type='jpeg', quality=45, scale='css')
        print('CAPTURE', 'chargement', base64.b64encode(img).decode(), flush=True)
        await page.wait_for_timeout(6000)
        # Active l'arbre d'accessibilité de Flutter (sinon tout est dessiné dans un canvas).
        await page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
        await page.wait_for_timeout(1500)
        await etat(page, 'page de connexion')
        # ---- 1.10.0 : création de compte ----
        await voir(page, 'Connecte-toi pour retrouver tes conversations.', 'connexion')
        await page.get_by_role('button', name='Créer un compte').click()
        await page.wait_for_timeout(800)
        # Une adresse qui n'est pas dans la liste : refusée.
        await remplir(page, 'Adresse mail', 'intrus@example.com')
        await remplir(page, 'Mot de passe (8 caractères ou plus)', MDP)
        await remplir(page, 'Encore une fois', MDP)
        await page.get_by_role('button', name='Créer mon compte').click()
        await voir(page, "Cette adresse n'est pas autorisée à créer un compte.", 'adresse-non-autorisee')
        # La bonne adresse (tapée avec des majuscules) : un code part par mail.
        await remplir(page, 'Adresse mail', 'Nanon.Test@Example.com')
        await page.get_by_role('button', name='Créer mon compte').click()
        await voir(page, 'Un code à 6 chiffres vient', 'code-envoye')
        mail = faux('/dernier-mail')
        assert mail['to'] == [ADRESSE], mail
        code = re.search(r'\b(\d{6})\b', mail['text']).group(1)
        await remplir(page, 'Code reçu par mail', '000000' if code != '000000' else '111111')
        await page.get_by_role('button', name='Valider').click()
        await voir(page, 'Code incorrect', 'mauvais-code')
        await remplir(page, 'Code reçu par mail', code)
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(6000)
        await page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
        await etat(page, 'après création du compte')
        await page.screenshot(path=f'{CAPTURES}/apres-creation.png')

        async def envoyer(texte, avec_entree=True):
            boite = page.get_by_role('textbox').last
            await boite.click()
            await page.wait_for_timeout(500)  # le temps que le champ prenne la main (sinon les 1res lettres se perdent)
            await page.keyboard.type(texte, delay=30)
            await page.wait_for_timeout(300)
            await page.keyboard.press('Enter')
            await page.wait_for_timeout(4000)

        await envoyer('Premier message')
        await etat(page, 'après le 1er message (Entrée)')
        await envoyer('Deuxième message')
        await etat(page, 'après le 2e message')
        await page.get_by_role('button', name='Nouvelle conversation').last.click()
        await page.wait_for_timeout(1500)
        await etat(page, 'nouvelle conversation')
        await envoyer('Premier message bis')
        await etat(page, 'après le 1er message de la nouvelle conversation')
        # 1.8.0 : l'écran « Programme de 3e » s'ouvre et un bouton lance une conversation.
        # 1.8.4 : « Focus brevet » est replié par défaut : on le déplie d'abord.
        await page.get_by_role('button', name='Focus brevet').first.click()
        await page.wait_for_timeout(800)
        await page.get_by_role('button', name='Programme de 3e').first.click()
        await page.wait_for_timeout(2000)
        await etat(page, 'écran Programme de 3e')
        # 1.8.3 : chaque matière doit s'afficher (repérer les écrans gris).
        for i, m in enumerate(['Français', 'Histoire', 'Géographie', 'EMC', 'Français', 'Physique-chimie', 'SVT', 'Technologie', 'Langues vivantes', 'Maths']):
            print('--- MATIERE', m, flush=True)
            await page.get_by_role('checkbox', name=m).first.click()
            await page.wait_for_timeout(1500)
            await page.screenshot(path=f'{CAPTURES}/matiere-{i}.png')
            # Image dans le journal (en base64, réduite) pour pouvoir la regarder sans artefact.
            import base64
            img = await page.screenshot(type='jpeg', quality=35, scale='css')
            print('CAPTURE', f'{i}-{m}'.replace(' ', '_'), base64.b64encode(img).decode(), flush=True)
        await etat(page, 'Programme : retour sur Maths')
        # 1.8.3 : faire défiler une matière, en changer, puis y revenir (provoquait l'écran gris).
        await page.mouse.move(900, 600)
        await page.mouse.wheel(0, 1500)
        await page.wait_for_timeout(800)
        await page.get_by_role('checkbox', name='Français').first.click()
        await page.wait_for_timeout(800)
        await page.get_by_role('checkbox', name='Maths').first.click()
        await page.wait_for_timeout(1500)
        import base64
        img = await page.screenshot(type='jpeg', quality=35, scale='css')
        print('CAPTURE', 'retour-maths-apres-defilement', base64.b64encode(img).decode(), flush=True)
        # Un chapitre se déplie, puis « Explique-moi » lance une conversation.
        await page.mouse.move(900, 600)
        await page.mouse.wheel(0, -3000)  # remonter en haut de la liste
        await page.wait_for_timeout(800)
        await page.get_by_text('Arithmétique').first.click()  # ouvre la fiche du chapitre
        await page.wait_for_timeout(1200)
        import base64
        img = await page.screenshot(type='jpeg', quality=35, scale='css')
        print('CAPTURE', 'fiche-chapitre', base64.b64encode(img).decode(), flush=True)
        await etat(page, 'chapitre Arithmétique déplié')
        await page.get_by_text('Explique-moi').first.click()
        await page.wait_for_timeout(4000)
        await etat(page, 'après « Explique-moi » (nouvelle conversation)')
        # 1.8.1 : le menu « ⋯ » d'une conversation du menu de gauche agit vraiment.
        await page.get_by_role('button', name='Options', exact=True).first.click()
        await page.wait_for_timeout(1000)
        await page.get_by_role('menuitem', name='Épingler').first.click()
        await page.wait_for_timeout(2000)
        await etat(page, 'après « Épingler » (doit montrer « Épinglées »)')
        # 1.8.1 : une rubrique s'ouvre à droite du menu, qui reste visible.
        await page.get_by_role('button', name='Langues').first.click()
        await page.wait_for_timeout(2000)
        await etat(page, 'rubrique Langues (le menu doit rester visible)')
        # 1.8.3 : chaque rubrique doit s'afficher sans erreur.
        for r in ['Mes cours', 'Réviser', 'Brevet', 'Programme de 3e', 'Langues', 'Orientation']:
            print('--- RUBRIQUE', r, flush=True)
            await page.get_by_role('button', name=r, exact=r == 'Brevet').first.click()  # exact : « Brevet » ≠ « Focus brevet »
            await page.wait_for_timeout(2500)
            await page.screenshot(path=CAPTURES + '/rubrique-' + r.replace(' ', '_') + '.png')
            import base64
            img = await page.screenshot(type='jpeg', quality=35, scale='css')
            print('CAPTURE', 'R-' + r.replace(' ', '_'), base64.b64encode(img).decode(), flush=True)
            await etat(page, 'rubrique ' + r)
        # 1.9.0 : une activité écrite d'Orientation lance une conversation.
        await page.get_by_text('Les voies après la 3e').first.click()
        await page.wait_for_timeout(4000)
        await etat(page, 'après « Les voies après la 3e »')

        # ---- 1.10.0 : réglages, déconnexion, mauvais mot de passe, mot de passe oublié ----
        async def ouvrir_reglages():
            await page.get_by_role('button', name='N Nanon').click()  # la ligne du profil, en bas du menu
            await page.wait_for_timeout(2000)

        async def se_deconnecter():
            await ouvrir_reglages()
            await page.get_by_role('button', name='Se déconnecter').click()
            await page.wait_for_timeout(800)
            await page.get_by_role('button', name='Se déconnecter').last.click()  # confirmation
            await voir(page, 'Connecte-toi pour retrouver tes conversations.')

        await ouvrir_reglages()
        await voir(page, f'Compte : {ADRESSE}', 'reglages-compte')
        await etat(page, 'réglages (compte connecté)')
        await page.get_by_role('button', name='Se déconnecter').click()
        await page.wait_for_timeout(800)
        await page.get_by_role('button', name='Se déconnecter').last.click()  # confirmation
        await voir(page, 'Connecte-toi pour retrouver tes conversations.')
        # L'adresse est déjà proposée ; un mauvais mot de passe est refusé.
        await remplir(page, 'Mot de passe', 'pas-le-bon-mot')
        await page.get_by_role('button', name='Se connecter').click()
        await voir(page, 'Adresse mail ou mot de passe incorrect.', 'mauvais-mot-de-passe')
        # Mot de passe oublié : le lien du mail ouvre une page du relais.
        avant = faux('/dernier-mail')
        await page.get_by_role('button', name='Mot de passe oublié ?').click()
        await page.wait_for_timeout(800)
        await page.get_by_role('button', name='Envoyer le lien').click()
        await voir(page, 'un mail vient de partir', 'oubli-envoye')
        mail = await mail_suivant(page, avant)
        lien = re.search(r'(http\S+/compte/reinitialiser\?jeton=[\w-]+)', mail['text']).group(1)
        page2 = await nav.new_page(viewport={'width': 420, 'height': 800})
        await page2.goto(lien)
        await page2.screenshot(path=f'{CAPTURES}/page-nouveau-mot-de-passe.png')
        await page2.get_by_label('Nouveau mot de passe').fill(MDP2)
        await page2.get_by_label('Encore une fois').fill(MDP2)
        await page2.get_by_role('button', name='Enregistrer').click()
        await voir(page2, 'Ton mot de passe est changé', 'mot-de-passe-change')
        await page2.goto(lien)  # le lien ne marche qu'une fois
        await voir(page2, 'Ce lien a expiré ou a déjà servi.', 'lien-deja-utilise')
        await page2.close()
        # Retour dans l'appli : l'ancien mot de passe ne marche plus, le nouveau oui.
        await page.get_by_role('button', name='Retour à la connexion').click()
        await page.wait_for_timeout(800)
        await remplir(page, 'Mot de passe', MDP)
        await page.get_by_role('button', name='Se connecter').click()
        await voir(page, 'Adresse mail ou mot de passe incorrect.')
        await remplir(page, 'Mot de passe', MDP2)
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(6000)
        await etat(page, 'après reconnexion avec le nouveau mot de passe')
        await voir(page, 'sage bis', 'reconnexion')  # les conversations sont revenues

        # ---- Journal : chaque ligne porte l'adresse du compte ----
        lignes = faux('/journal')
        print('JOURNAL :', [(l.get('compte'), l.get('appareil'), l.get('type')) for l in lignes], flush=True)
        assert len(lignes) >= 3 and all(l['compte'] == ADRESSE and l['appareil'] == 'web' for l in lignes), lignes
        print('OK  journal : toutes les lignes sont rattachées à', ADRESSE, flush=True)

        # ---- Session fermée ailleurs : l'appli revient toute seule à l'écran de connexion ----
        # On change le mot de passe « depuis un autre appareil » (directement auprès du relais) :
        # toutes les sessions du compte sont alors fermées, y compris celle de cette page.
        avant = faux('/dernier-mail')
        urllib.request.urlopen(urllib.request.Request(RELAIS + '/compte/oubli', data=json.dumps({'email': ADRESSE}).encode(),
                                                      headers={'content-type': 'application/json'}))
        mail = await mail_suivant(page, avant)
        jeton_lien = re.search(r'jeton=([\w-]+)', mail['text']).group(1)
        urllib.request.urlopen(urllib.request.Request(RELAIS + '/compte/reinitialiser', data=urllib.parse.urlencode(
            {'jeton': jeton_lien, 'motDePasse': MDP3, 'confirmation': MDP3}).encode()))
        await envoyer('Message après changement de mot de passe')
        await voir(page, 'Ta session a expiré. Reconnecte-toi.', 'session-expiree')
        await remplir(page, 'Mot de passe', MDP3)
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(6000)
        await voir(page, 'sage bis', 'apres-session-expiree')

        # ---- L'ancien code d'accès marche encore, et ouvre les mêmes conversations ----
        await se_deconnecter()
        await page.get_by_role('button', name="J'ai un code d'accès").click()
        await page.wait_for_timeout(800)
        await remplir(page, "Code d'accès", 'test')
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(6000)
        await voir(page, 'sage bis', 'ancien-code')
        await ouvrir_reglages()
        await voir(page, 'Tu utilises encore', 'reglages-ancien-code')

        # ---- 1.11.0 : famille. Papa (parent, gère la famille) regarde l'espace de Nanon ----
        PAPA, MDP_PAPA = 'papa@example.com', 'castor-jaune-55'
        def relais(chemin, corps, jeton=None, methode='POST', entetes=None):
            h = {'content-type': 'application/json', **(entetes or {})}
            if jeton: h['authorization'] = 'Bearer ' + jeton
            req = urllib.request.Request(RELAIS + chemin, data=json.dumps(corps).encode() if corps is not None else None, headers=h, method=methode)
            try:
                with urllib.request.urlopen(req, timeout=20) as r: return r.status, json.loads(r.read() or b'{}')
            except urllib.error.HTTPError as e:
                return e.code, json.loads(e.read() or b'{}')
        # Le compte de papa est créé directement auprès du relais (son code arrive au faux Resend).
        avant = faux('/dernier-mail')
        assert relais('/compte/creer', {'email': PAPA, 'motDePasse': MDP_PAPA})[0] == 200
        mail = await mail_suivant(page, avant)
        st, session = relais('/compte/confirmer', {'email': PAPA, 'code': re.search(r'\b(\d{6})\b', mail['text']).group(1)})
        assert st == 200, session
        # Dans l'appli (encore ouverte avec l'ancien code) : « J'ai déjà un compte ».
        await page.get_by_role('button', name="J'ai déjà un compte").click()
        await page.wait_for_timeout(1000)
        await remplir(page, 'Adresse mail', PAPA)
        await remplir(page, 'Mot de passe', MDP_PAPA)
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(7000)
        await etat(page, 'papa connecté')
        await voir(page, 'Mes enfants', 'parent-menu')
        await voir(page, 'Famille')
        assert 'sage bis' not in await page.locator('body').aria_snapshot(), 'papa ne doit pas voir les conversations de Nanon dans SON espace'
        # L'espace de Nanon, en lecture seule.
        await page.get_by_role('button', name='Nanon', exact=True).first.click()
        await page.wait_for_timeout(3000)
        await etat(page, 'espace de Nanon vu par papa')
        await voir(page, 'Espace de Nanon')
        await voir(page, 'Lecture seule', 'parent-espace-enfant')
        await voir(page, 'sage bis')
        await page.get_by_text('sage bis').first.click()
        await page.wait_for_timeout(2500)
        await etat(page, 'discussion de Nanon vue par papa')
        await voir(page, 'Lecture seule', 'parent-discussion-enfant')
        assert await page.get_by_role('textbox').count() == 0, 'aucune zone de saisie dans la vue du parent'
        await page.go_back()
        await page.wait_for_timeout(1500)
        # Contexte : les indications de papa, que Nanon ne voit pas.
        await page.get_by_role('tab', name='Contexte').click()
        await page.wait_for_timeout(2000)
        await voir(page, 'Nanon ne voit pas ce texte', 'parent-contexte')
        await page.get_by_role('textbox').last.click()
        await page.keyboard.type('Avancer par petites étapes en maths.')
        await page.get_by_role('button', name='Enregistrer').click()
        await voir(page, 'Enregistré')
        # Vérification côté relais : papa le relit, Nanon ne le reçoit jamais.
        st, c = relais('/contexte', None, session['jeton'], 'GET', {'x-enfant': ADRESSE})
        assert st == 200 and 'petites étapes' in c.get('parent', ''), c
        st, s_nanon = relais('/compte/connexion', {'email': ADRESSE, 'motDePasse': MDP3})
        st, c = relais('/contexte', None, s_nanon['jeton'], 'GET')
        assert st == 200 and 'parent' not in c and 'petites étapes' not in json.dumps(c), c
        print('OK  contexte du parent : relu par papa, jamais envoyé à Nanon', flush=True)
        # Même avec une appli modifiée, papa ne peut ni écrire ni faire parler Claude chez Nanon.
        st, _ = relais('/claude', {'messages': []}, session['jeton'], 'POST', {'x-enfant': ADRESSE})
        assert st == 403, st
        print('OK  le relais refuse à papa de déclencher une conversation chez Nanon', flush=True)

        # Écran « Famille » : papa invite Tom.
        await page.get_by_role('button', name='Famille', exact=True).first.click()
        await page.wait_for_timeout(2500)
        await etat(page, 'écran Famille')
        await voir(page, 'Foyer « Ma famille »', 'famille')
        avant = faux('/dernier-mail')
        await page.get_by_role('button', name="Inviter quelqu'un").click()
        await page.wait_for_timeout(1200)
        await remplir(page, 'Adresse mail', 'tom@example.com')
        await remplir(page, 'Prénom', 'Tom')
        await page.screenshot(path=f'{CAPTURES}/famille-invitation.png')
        await page.get_by_role('button', name="Envoyer l'invitation").click()
        await voir(page, 'Tom est invité(e)', 'famille-invite')
        mail = await mail_suivant(page, avant)
        assert mail['to'] == ['tom@example.com'] and 'Nanoune AI' in mail['text'], mail
        await voir(page, 'tom@example.com')
        await voir(page, 'compte pas encore créé')
        # Tom peut maintenant créer son compte ; un inconnu toujours pas.
        assert relais('/compte/creer', {'email': 'tom@example.com', 'motDePasse': MDP})[0] == 200
        assert relais('/compte/creer', {'email': 'intrus@example.com', 'motDePasse': MDP})[0] == 403
        print('OK  invitation : Tom peut créer son compte, un inconnu non', flush=True)
        print('\nSCÉNARIO RÉUSSI', flush=True)
        await nav.close()

asyncio.run(main())
