-- =============================================================================
-- Foco Total v23 — segurança das regras (RLS) + limite de IA por usuário
-- + gestão de Assinantes pelo painel admin.
-- Rode no Supabase: SQL Editor → cole tudo → Run. Pode rodar mais de uma vez.
-- =============================================================================

-- 1) vip_profiles: o próprio usuário NÃO pode mais mudar status/plano/papel.
--    Antes: "User own profile" era FOR ALL → qualquer pessoa podia se aprovar ou virar VIP pelo console.
drop policy if exists "User own profile" on public.vip_profiles;
drop policy if exists perfil_le_proprio on public.vip_profiles;
drop policy if exists perfil_cria_proprio on public.vip_profiles;
drop policy if exists perfil_edita_proprio on public.vip_profiles;
create policy perfil_le_proprio on public.vip_profiles for select to authenticated
  using (lower(email) = lower(auth.jwt() ->> 'email'));
create policy perfil_cria_proprio on public.vip_profiles for insert to authenticated
  with check (lower(email) = lower(auth.jwt() ->> 'email') and role = 'user' and status in ('pending', 'approved') and plan = 'free'); -- o app cria a conta já aprovada no plano Free
create policy perfil_edita_proprio on public.vip_profiles for update to authenticated
  using (lower(email) = lower(auth.jwt() ->> 'email'))
  with check (lower(email) = lower(auth.jwt() ->> 'email'));
-- impede que o usuário altere os campos sensíveis mesmo no update
create or replace function public.ft_protege_perfil() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.ft_is_admin() or (auth.jwt() ->> 'email') = 'edcleyresolve@gmail.com' then return new; end if;
  new.role := old.role; new.plan := old.plan; new.email := old.email;
  -- só permite a liberação automática pendente → aprovado (bloqueado continua bloqueado)
  if not (old.status = 'pending' and new.status = 'approved') then new.status := old.status; end if;
  return new;
end $$;
drop trigger if exists ft_protege_perfil on public.vip_profiles;
create trigger ft_protege_perfil before update on public.vip_profiles for each row execute function public.ft_protege_perfil();

-- 2) Banco aberto: só admin insere (a tela "Criar questão" foi removida; isso fecha a API também).
drop policy if exists banco_insere on public.ft_question_bank;
create policy banco_insere on public.ft_question_bank for insert to authenticated
  with check (public.ft_is_admin() and created_by = auth.uid());

-- 3) Reportes: 1 reporte por pessoa por questão (antes 1 usuário sozinho escondia uma questão com 3 reportes).
delete from public.ft_reports a using public.ft_reports b
  where a.user_id = b.user_id and a.bank_hash = b.bank_hash and a.created_at > b.created_at;
create unique index if not exists ft_reports_um_por_usuario on public.ft_reports(user_id, bank_hash) where bank_hash is not null;

-- 4) Limite diário de IA no servidor (usado pela Edge Function corrigir-discursiva)
create table if not exists public.ft_ai_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  dia date not null default current_date,
  n integer not null default 0,
  primary key (user_id, dia)
);
alter table public.ft_ai_usage enable row level security;
drop policy if exists ai_usage_le on public.ft_ai_usage;
create policy ai_usage_le on public.ft_ai_usage for select to authenticated using (user_id = auth.uid() or public.ft_is_admin());

create or replace function public.ft_ai_consumir(p_limite int default 20)
returns json language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_n int;
begin
  if v_uid is null then return json_build_object('ok', false, 'motivo', 'sem_login'); end if;
  if public.ft_is_admin() then return json_build_object('ok', true, 'usado', 0, 'limite', null); end if;
  insert into ft_ai_usage(user_id, dia, n) values (v_uid, current_date, 0) on conflict do nothing;
  update ft_ai_usage set n = n + 1 where user_id = v_uid and dia = current_date and n < p_limite returning n into v_n;
  if v_n is null then return json_build_object('ok', false, 'motivo', 'limite', 'limite', p_limite); end if;
  return json_build_object('ok', true, 'usado', v_n, 'limite', p_limite);
end $$;
revoke execute on function public.ft_ai_consumir(int) from public, anon;
grant execute on function public.ft_ai_consumir(int) to authenticated;

-- 5) Gestão dos Assinantes pelo painel admin (aba 👑 Assinantes)
create or replace function public.ft_admin_membros(p_grupo text default 'Assinantes')
returns table(email text, adicionado_em timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  if not public.ft_is_admin() then raise exception 'somente admin'; end if;
  return query select u.email::text, m.adicionado_em
    from ft_grupo_membros m join ft_grupos g on g.id = m.grupo_id join auth.users u on u.id = m.member_id
    where g.nome = p_grupo order by m.adicionado_em;
end $$;
create or replace function public.ft_admin_add_membro(p_email text, p_grupo text default 'Assinantes')
returns text language plpgsql security definer set search_path = public as $$
declare v_uid uuid; v_gid uuid;
begin
  if not public.ft_is_admin() then raise exception 'somente admin'; end if;
  select id into v_uid from auth.users where lower(email) = lower(trim(p_email));
  if v_uid is null then return 'nao_encontrado'; end if;
  select id into v_gid from ft_grupos where nome = p_grupo;
  if v_gid is null then return 'grupo_inexistente'; end if;
  insert into ft_grupo_membros(grupo_id, member_id) values (v_gid, v_uid) on conflict do nothing;
  return 'ok';
end $$;
create or replace function public.ft_admin_rm_membro(p_email text, p_grupo text default 'Assinantes')
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.ft_is_admin() then raise exception 'somente admin'; end if;
  delete from ft_grupo_membros m using ft_grupos g, auth.users u
   where g.id = m.grupo_id and u.id = m.member_id and g.nome = p_grupo and lower(u.email) = lower(trim(p_email));
  return 'ok';
end $$;
revoke execute on function public.ft_admin_membros(text), public.ft_admin_add_membro(text,text), public.ft_admin_rm_membro(text,text) from public, anon;
grant execute on function public.ft_admin_membros(text), public.ft_admin_add_membro(text,text), public.ft_admin_rm_membro(text,text) to authenticated;
