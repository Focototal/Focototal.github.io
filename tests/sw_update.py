"""Testa a atualização do Service Worker sem perda de dados.
1) abre o app, grava dados do aluno; 2) publica um sw.js com versão nova; 3) recarrega;
4) confere que a versão nova assumiu e que os dados continuam lá. Também testa o modo offline.
Uso: python3 -m http.server 8765 (na pasta do app) e depois python3 tests/sw_update.py"""
import asyncio, sys, re, pathlib
from playwright.async_api import async_playwright
URL = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8765/index.html"
SW = pathlib.Path(__file__).resolve().parent.parent / "sw.js"

async def main():
    original = SW.read_text(encoding="utf-8")
    async with async_playwright() as p:
        b = await p.chromium.launch(); ctx = await b.new_context(); pg = await ctx.new_page()
        erros = []; pg.on("pageerror", lambda e: erros.append(str(e)))
        await pg.goto(URL); await pg.wait_for_timeout(3500)
        await pg.evaluate("navigator.serviceWorker.ready")
        await pg.evaluate("""() => { localStorage.setItem('teste_marcador', 'ok'); App.db.tasks.push({id: Utils.uid(), title: 'TAREFA-TESTE', subjectId: App.db.subjects[0].id, repeat: 'none', weekdays: [], doneDates: []}); Storage.set(App.db); }""")
        try:
            SW.write_text(re.sub(r'VERSION = "[^"]+"', 'VERSION = "foco-total-teste-9"', original), encoding="utf-8")
            await pg.evaluate("navigator.serviceWorker.getRegistration().then(r => r.update())"); await pg.wait_for_timeout(2500)
            await pg.reload(); await pg.wait_for_timeout(3500)
            caches = await pg.evaluate("caches.keys()")
            dados = await pg.evaluate("[localStorage.getItem('teste_marcador'), App.db.tasks.some(t => t.title === 'TAREFA-TESTE')]")
            await ctx.set_offline(True); await pg.reload(); await pg.wait_for_timeout(3000)
            offline_ok = await pg.evaluate("!!window.App && App.db.tasks.some(t => t.title === 'TAREFA-TESTE')")
        finally:
            SW.write_text(original, encoding="utf-8")
        await b.close()
    print("caches:", caches, "dados:", dados, "offline:", offline_ok)
    falhas = erros[:]
    if "core-foco-total-teste-9" not in caches: falhas.append("versão nova do SW não assumiu")
    if dados != ["ok", True]: falhas.append("dados perdidos na atualização")
    if not offline_ok: falhas.append("app não abriu offline")
    if falhas: print("FALHOU:", falhas); sys.exit(1)
    print("OK — atualização sem perda de dados e app abre offline.")
asyncio.run(main())
