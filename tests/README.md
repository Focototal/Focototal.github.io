# Testes do Foco Total

Precisa de Python 3 e do Playwright com o Chromium:

```
pip install playwright
python -m playwright install chromium
```

Na pasta do app, suba um servidor e rode os testes:

```
python -m http.server 8765
python tests/smoke.py        # abre todas as abas e falha se houver erro de JavaScript
python tests/sw_update.py    # atualiza o Service Worker e confere que nenhum dado se perde + modo offline
python tests/fluxos_v25.py   # revisão com botão, diagnóstico → plano, peso por prova, confiança do mapa
```

O banco (Supabase) não é testado aqui; as regras estão em `supabase/`.
