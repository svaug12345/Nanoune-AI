# Test de bout en bout de la version web (lancé par .github/workflows/test-web.yml) :
# se connecte, envoie un premier message dans une nouvelle conversation, puis un 2e,
# puis « Nouvelle conversation » et encore un premier message.
# Affiche la console du navigateur et l'arbre d'accessibilité pour comprendre ce qui se passe.
import asyncio, sys
from playwright.async_api import async_playwright

URL = sys.argv[1]

async def etat(page, titre):
    print(f'\n===== {titre} =====', flush=True)
    # Instantané de l'arbre d'accessibilité (rôles + noms), en texte.
    print(await page.locator('body').aria_snapshot(), flush=True)

async def main():
    async with async_playwright() as pw:
        nav = await pw.chromium.launch()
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
        await page.get_by_role('textbox', name="Code d'accès").click()
        await page.keyboard.type('test')
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(5000)
        await etat(page, 'après connexion')

        async def envoyer(texte, avec_entree=True):
            boite = page.get_by_role('textbox').last
            await boite.click()
            await page.keyboard.type(texte)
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
        import os
        os.makedirs('/tmp/captures', exist_ok=True)
        for i, m in enumerate(['Français', 'Histoire', 'Géographie', 'EMC', 'Français', 'Physique-chimie', 'SVT', 'Technologie', 'Langues vivantes', 'Maths']):
            print('--- MATIERE', m, flush=True)
            await page.get_by_role('checkbox', name=m).first.click()
            await page.wait_for_timeout(1500)
            await page.screenshot(path=f'/tmp/captures/matiere-{i}.png')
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
            await page.get_by_role('button', name=r, exact=r != 'Programme de 3e').first.click()  # exact : « Brevet » ≠ « Focus brevet »
            await page.wait_for_timeout(2500)
            await page.screenshot(path='/tmp/captures/rubrique-' + r.replace(' ', '_') + '.png')
            import base64
            img = await page.screenshot(type='jpeg', quality=35, scale='css')
            print('CAPTURE', 'R-' + r.replace(' ', '_'), base64.b64encode(img).decode(), flush=True)
            await etat(page, 'rubrique ' + r)
        # 1.9.0 : une activité écrite d'Orientation lance une conversation.
        await page.get_by_text('Les voies après la 3e').first.click()
        await page.wait_for_timeout(4000)
        await etat(page, 'après « Les voies après la 3e »')
        await nav.close()

asyncio.run(main())
