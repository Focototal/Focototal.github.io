"""Teste de fumaça do Foco Total: abre o app, navega por todas as abas e
falha se aparecer qualquer erro de JavaScript.
Uso: python3 -m http.server 8765 (na pasta do app) e depois python3 tests/smoke.py"""
import asyncio, sys
from playwright.async_api import async_playwright

URL = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8765/index.html"

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 400, "height": 800})
        erros = []
        pg.on("pageerror", lambda e: erros.append(str(e)))
        await pg.goto(URL); await pg.wait_for_timeout(4000)
        abas = await pg.evaluate("[...document.querySelectorAll('nav.sidebar .nav-btn[data-tab]')].map(b => b.dataset.tab)")
        for t in abas:
            await pg.evaluate(f"App.switchTab('{t}')"); await pg.wait_for_timeout(250)
        checks = await pg.evaluate("""() => ({
          grupos: document.querySelectorAll('#ft19GNav .ft19-gbtn').length,
          plano: !!document.getElementById('tab-plano'),
          proximo: !!document.getElementById('ft19Prox'),
          criarq: !!document.querySelector('[data-tab=criarq]')
        })""")
        await b.close()
        print("abas:", abas); print("checks:", checks)
        falhas = erros + ([] if checks["grupos"] >= 10 else ["menu agrupado ausente"]) + ([] if checks["plano"] else ["aba Plano ausente"]) + (["Criar questão voltou"] if checks["criarq"] else [])
        if falhas: print("FALHOU:", falhas); sys.exit(1)
        print("OK — nenhum erro.")

asyncio.run(main())
