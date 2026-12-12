# Auditoria do banco (Supabase) — 12/12/2026

Projeto: `hvydvnitdmijcyorouid`. Todas as 23 tabelas do esquema `public` têm RLS ligado.
Para gerar o esquema completo atual (tabelas, regras, funções, gatilhos), rode `exportar_schema.sql` no SQL Editor.

## Problemas encontrados (corrigidos em `migrations/20261212_ft23_seguranca_e_limite_ia.sql`)

| # | Tabela | Problema | Correção |
|---|--------|----------|----------|
| 1 | `vip_profiles` | Regra "User own profile" era `FOR ALL`: o próprio usuário podia mudar `status`, `plan` e `role` pela API (se aprovar, virar VIP). | Regras separadas (ler/criar/editar) + gatilho que impede mudar status/plano/papel. |
| 2 | `ft_question_bank` | Qualquer usuário logado podia inserir questões no Banco aberto pela API. | Inserção só para admin. |
| 3 | `ft_reports` | Um único usuário podia mandar 3 reportes e esconder qualquer questão. | Índice único: 1 reporte por pessoa por questão. |
| 4 | IA | A Edge Function `corrigir-discursiva` não tinha limite por usuário (custo sem teto). | Tabela `ft_ai_usage` + função `ft_ai_consumir` (20/dia por padrão, admin sem limite) e função atualizada em `functions/`. |

## Pontos de atenção (não alterados)

- `vip_app_config`, `vip_audit_logs` e `vip_profiles` usam o e-mail do admin fixo na regra. Funciona, mas o ideal é usar `ft_is_admin()`.
- `ft_study_stats` é legível por todos os logados (necessário para o ranking). Contém nome, avatar e tempo de estudo.
- `ft_app_errors` aceita inserção anônima (para registrar falhas antes do login); limitado a 2000 caracteres.
- Chaves de IA do aluno (Gemini/Claude) ficam no aparelho dele e vão direto ao provedor; o app tem um limite diário configurável em Configurações → Uso da IA.

## Como aplicar

1. Supabase → SQL Editor → cole `migrations/20261212_ft23_seguranca_e_limite_ia.sql` → Run.
2. Supabase → Edge Functions → `corrigir-discursiva` → substitua pelo código de `functions/corrigir-discursiva/index.ts`.
