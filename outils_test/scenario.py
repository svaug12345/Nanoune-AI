# Test de bout en bout de la version web (lancé par .github/workflows/test-web.yml) :
# se connecte, envoie un premier message dans une nouvelle conversation, puis un 2e,
# puis « Nouvelle conversation » et encore un premier message.
# Affiche la console du navigateur et l'arbre d'accessibilité pour comprendre ce qui se passe.
import asyncio, sys
from playwright.async_api import async_playwright

URL = sys.argv[1]

async def etat(page, titre):
    print(f'\n===== {titre} =====', flush=True)
    snap = await page.accessibility.snapshot()
    def parcourir(n, p=0):
        if not n: return
        nom = (n.get('name') or '').replace('\n', ' ')[:90]
        if nom: print('  ' * p + f"{n.get('role')}: {nom}")
        for c in n.get('children', []) or []: parcourir(c, p + 1)
    parcourir(snap)

async def main():
    async with async_playwright() as pw:
        nav = await pw.chromium.launch()
        page = await nav.new_page(viewport={'width': 1600, 'height': 900})
        page.on('console', lambda m: print('CONSOLE', m.type, m.text[:500], flush=True))
        page.on('pageerror', lambda e: print('ERREUR PAGE', e, flush=True))
        await page.goto(URL)
        await page.wait_for_timeout(6000)
        # Active l'arbre d'accessibilité de Flutter (sinon tout est dessiné dans un canvas).
        await page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
        await page.wait_for_timeout(1500)
        await etat(page, 'page de connexion')
        await page.get_by_role('textbox').first.click()
        await page.keyboard.type('test')
        await page.keyboard.press('Enter')
        await page.wait_for_timeout(5000)
        await etat(page, 'après connexion')

        async def envoyer(texte, avec_entree=True):
            boite = page.get_by_role('textbox').first
            await boite.click()
            await page.keyboard.type(texte)
            await page.wait_for_timeout(300)
            await page.keyboard.press('Enter')
            await page.wait_for_timeout(4000)

        await envoyer('Premier message')
        await etat(page, 'après le 1er message (Entrée)')
        await envoyer('Deuxième message')
        await etat(page, 'après le 2e message')
        await page.get_by_role('button', name='Nouvelle conversation').first.click()
        await page.wait_for_timeout(1500)
        await etat(page, 'nouvelle conversation')
        await envoyer('Premier message bis')
        await etat(page, 'après le 1er message de la nouvelle conversation')
        await nav.close()

asyncio.run(main())
