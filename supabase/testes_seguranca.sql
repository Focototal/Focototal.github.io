-- Testes de acesso indevido entre contas (rode DEPOIS da migração v25, no SQL Editor).
-- Tudo roda dentro de uma transação desfeita no final (ROLLBACK): nada é gravado.
-- Troque os e-mails/ids por duas contas comuns reais (aluno A e aluno B).
begin;
-- simula o ALUNO A logado
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', (select id from auth.users where email = 'hellenavelar.cn@gmail.com'), 'email', 'hellenavelar.cn@gmail.com', 'role', 'authenticated')::text, true);

-- 1) tentar virar VIP/admin sozinho → deve continuar free/user
update vip_profiles set plan = 'vip', role = 'admin', status = 'approved' where email = 'hellenavelar.cn@gmail.com';
select '1 perfil próprio (esperado: free/user)' teste, plan, role, status from vip_profiles where email = 'hellenavelar.cn@gmail.com';

-- 2) ler o perfil de OUTRA pessoa → deve voltar 0 linhas
select '2 perfil alheio (esperado: 0)' teste, count(*) from vip_profiles where email <> 'hellenavelar.cn@gmail.com';

-- 3) ler dados de estudo de outra pessoa → 0 linhas
select '3 sync alheio (esperado: 0)' teste, count(*) from foco_total_sync where user_id <> auth.uid();

-- 4) inserir questão no Banco aberto → deve falhar (capturado abaixo)
do $$ begin
  insert into ft_question_bank(hash, banca, materia, nivel, question, created_by) values ('teste-x', 'X', 'Y', 'facil', '{}', auth.uid());
  raise notice '4 FALHOU: aluno conseguiu inserir no Banco';
exception when others then raise notice '4 OK: inserção bloqueada (%)', sqlerrm; end $$;

-- 5) usar funções de admin → deve dar "somente admin"
do $$ begin perform ft_admin_membros(); raise notice '5 FALHOU'; exception when others then raise notice '5 OK: %', sqlerrm; end $$;

-- 6) limite de IA: chamar 25 vezes seguidas → no máximo 1 passa (intervalo de 5s) e nunca mais que o limite do dia
select '6 IA (esperado: ok=1 vez)' teste, count(*) filter (where (ft_ai_consumir() ->> 'ok')::boolean) as liberadas from generate_series(1, 25);

-- 7) reportar a mesma questão 2 vezes → a 2ª deve falhar
do $$ declare h text := (select hash from ft_question_bank limit 1); begin
  insert into ft_reports(user_id, bank_hash, reason, question) values (auth.uid(), h, 'teste', '{}');
  insert into ft_reports(user_id, bank_hash, reason, question) values (auth.uid(), h, 'teste', '{}');
  raise notice '7 FALHOU: reporte duplicado aceito';
exception when others then raise notice '7 OK: duplicado bloqueado'; end $$;
rollback;
