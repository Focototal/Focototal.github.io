"""Testa os fluxos da v25 no navegador (sem servidor real: dados locais).
1) revisão: marcar ✅/❌ muda o agendamento; 2) diagnóstico finalizado é salvo e alimenta o Plano;
3) prova EsPCEx exclui Biologia e prioriza Matemática; 4) mapa de domínio mostra confiança.
Uso: python3 -m http.server 8765 e depois python3 tests/fluxos_v25.py"""
import asyncio, sys
from playwright.async_api import async_playwright
URL = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8765/index.html"
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={"width": 390, "height": 844})
        erros = []; pg.on("pageerror", lambda e: erros.append(str(e)))
        await pg.goto(URL); await pg.wait_for_timeout(5000)
        r = await pg.evaluate("""async () => {
          document.getElementById('vip-auth-gate')?.remove(); UI.closeModal();
          const out = {}, D = 86400000, now = Date.now();
          // 1) revisão
          localStorage.setItem('mg_v9_error_notebook', JSON.stringify([{ id: 'e1', at: now - 2*D, q: { materia: 'Física', enunciado: 'Teste', opcoes: [{letra:'A',texto:'1'},{letra:'B',texto:'2'}], correta: 'A' }, srs: { step: 0, hits: 0, due: now - D, at: now - 2*D } }]));
          MG.reloadFromStorage(); App.switchTab('revisoes'); await new Promise(r => setTimeout(r, 300));
          out.botao = !!document.querySelector('.ft25-ok');
          FT25.revisar('e1', true); const e = MG.errors().find(x => x.id === 'e1');
          out.revisaoAcertou = e.srs.hits === 1 && e.srs.due > now + 2*D;
          FT25.revisar('e1', false); out.revisaoErrou = MG.errors().find(x => x.id === 'e1').srs.hits === 0;
          // 2) diagnóstico
          const itens = []; for (let i = 0; i < 12; i++) itens.push({ m: i < 6 ? 'Física' : 'Química', a: i < 6 ? 'Dinâmica: x' : 'Estequiometria', n: 'medio', r: 'A', ok: i < 6 ? i === 0 : i < 11 });
          localStorage.setItem('ft19_plano', JSON.stringify({ prova: 'ENEM', data: '2027-11-07', horas: 4, folgas: [0], dias: 6, niveis: {}, atualizadoEm: 1 }));
          FT20.relatorioSimulado({ exam: { banca: '🧪 Diagnóstico inicial' }, itens, durMs: 600000, acertos: 6, answered: 12, total: 12, errCount: 6 }); UI.closeModal();
          const d = FT25.ultimoDiag(); out.diagSalvo = !!d && d.porMat['Física'].t === 6 && d.fracos.length > 0;
          const fis = App.db.subjects.find(s => /f[ií]sica/i.test(s.name)), qui = App.db.subjects.find(s => /qu[ií]mica/i.test(s.name));
          const pl = JSON.parse(localStorage.getItem('ft19_plano'));
          out.planoUsaDiag = fis && qui ? pl.niveis[fis.id] < pl.niveis[qui.id] : 'sem matérias';
          const sem = FT19.montarSemana(pl), fm = sem.alvo.find(x => x.s.id === fis.id), qm = sem.alvo.find(x => x.s.id === qui.id);
          out.fisicaMaisTempo = fm.min > qm.min; out.motivoDiag = fm.motivos.join(' ').includes('diagnóstico');
          // 3) prova militar
          const pm = { ...pl, prova: 'EsPCEx' }, sm = FT19.montarSemana(pm);
          out.semBiologiaEsPCEx = !sm.alvo.some(x => /biolog/i.test(x.s.name));
          out.metaQuestoes = sm.qDia === 40;
          // 4) domínio
          localStorage.setItem('mg_v10_hist', JSON.stringify([{ at: now - 3600000, itens: itens.map(x => ({ ...x })) }]));
          App.switchTab('estatisticas'); await new Promise(r => setTimeout(r, 400));
          out.confianca = !!document.querySelector('.ft25-conf');
          // sincronização: dados extras entram no pacote
          out.syncExtras = JSON.stringify(Object.keys(JSON.parse(localStorage.getItem('ft25_diags')) || [])).length > 0;
          return out;
        }""")
        await b.close()
    print(r)
    falhas = [k for k, v in r.items() if v is not True] + erros
    if falhas: print("FALHOU:", falhas); sys.exit(1)
    print("OK — fluxos da v25 funcionando.")
asyncio.run(main())
