# Foco Total — histórico de versões

## v25 (12/12/2026)
**Segurança (arquivo `supabase/migrations/20261212_v25_seguranca.sql` — precisa ser aplicado no Supabase)**
- Limite de IA definido só no servidor (`ft_ai_config`), sem parâmetro do usuário; contagem por usuário; UPDATE atômico (chamadas simultâneas não passam do limite); intervalo mínimo de 5 s contra abuso. Edge Function atualizada.
- Perfis: usuário não muda status/plano/papel. A aprovação automática de contas Free é decidida no servidor (`vip_app_config.require_approval`); toda mudança de status/plano/papel vai para `vip_audit_logs`.
- Banco aberto: só admin insere. Reportes: 1 por pessoa por questão.
- Funções antigas de amigos sem checagem: bloqueadas para usuários. Funções novas de admin com checagem.
- Tabela `ft_aprovacoes` (aprovações informadas pelos alunos, verificadas pelo admin).
- `supabase/testes_seguranca.sql`: testes de acesso indevido entre contas (com ROLLBACK).

**Funcionalidades**
- Central de Revisões: botões ✅ Acertei / ❌ Errei, 👁 Ver questão (com gabarito e resolução) e 🗂 Virar flashcard (sem duplicar).
- Diagnóstico: cada diagnóstico é salvo (por matéria, assunto, nível, pontos fracos, histórico) e atualiza o Plano automaticamente.
- Plano adaptativo: peso das matérias por prova (EsPCEx/AFA/EFOMM excluem o que não cai; Medicina prioriza Biologia/Química), dias indisponíveis, meta de questões por dia, foco no assunto mais fraco de cada matéria, aviso de conteúdo não estudado, reorganização do que ficou de ontem, botões − / + para editar a prioridade, motivos explicados.
- Mapa de Domínio: confiança (baixa/média/alta pela quantidade), acertos por dificuldade, data da última atividade e tendência das últimas 3 semanas.
- Sincronização: redações, favoritas, relatórios de simulado, diagnósticos e preferências agora sincronizam entre aparelhos.
- Primeiro acesso guiado (3 passos), Central de ajuda, suporte por e-mail, política de privacidade (LGPD), baixar meus dados, pedir exclusão de conta, “Fui aprovado(a)”, alto contraste, foco visível no teclado, “pular para o conteúdo”, redução de movimento.

## v24 — XP por aprendizagem, diagnóstico inicial, revisões unificadas, lembretes de vestibular
## v23 — offline com fila, limite de IA local, Revisões, Vestibulares, diagnóstico por área, Laboratório de Redação, auditoria do banco
## v22 — Início em painel e Desempenho com mapa de calor
## v21 — repaginação visual
## v20 — relatório pós-simulado, desafios semanais, plano na nuvem
## v19 — Plano de Aprovação, próximo passo, prontidão, relatório semanal, menu agrupado
## v18 — botão voltar, favoritas, reportar, filtros, revisão 1-3-7
