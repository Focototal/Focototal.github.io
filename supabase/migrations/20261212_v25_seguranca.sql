-- =============================================================================
-- Foco Total v25 — segurança (RLS), limite de IA definido só no servidor,
-- aprovação de contas com auditoria, gestão de Assinantes e registro de aprovações.
-- Supabase → SQL Editor → cole tudo → Run. Pode rodar mais de uma vez. Não apaga dados de alunos
-- (só remove reportes DUPLICADOS da mesma pessoa para a mesma questão).
-- =============================================================================

-- ---------- 1) LIMITE DE IA: definido só no servidor ----------
create table if not exists public.ft_ai_config (
  id int primary key default 1 check (id = 1),
  limite_dia int not null default 20,
  intervalo_seg int not null default 5
);
insert into public.ft_ai_config(id) values (1) on conflict do nothing;
alter table public.ft_ai_config enable row level security;
drop policy if exists ai_cfg_admin on public.ft_ai_config;
create policy ai_cfg_admin on public.ft_ai_config for all to authenticated using (public.ft_is_admin()) with check (public.ft_is_admin());

create table if not exists public.ft_ai_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  dia date not null default current_date,
  n integer not null default 0,
  ultimo_em timestamptz,
  primary key (user_id, dia)
);
alter table public.ft_ai_usage add column if not exists ultimo_em timestamptz;
alter table public.ft_ai_usage enable row level security;
drop policy if exists ai_usage_le on public.ft_ai_usage;
create policy ai_usage_le on public.ft_ai_usage for select to authenticated using (user_id = auth.uid() or public.ft_is_admin());

drop function if exists public.ft_ai_consumir(int);
create or replace function public.ft_ai_consumir()
returns json language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_lim int; v_int int; v_n int;
begin
  if v_uid is null then return json_build_object('ok', false, 'motivo', 'sem_login'); end if;
  if public.ft_is_admin() then return json_build_object('ok', true, 'usado', 0, 'limite', null); end if;
  select limite_dia, intervalo_seg into v_lim, v_int from ft_ai_config where id = 1;
  v_lim := coalesce(v_lim, 20); v_int := coalesce(v_int, 5);
  insert into ft_ai_usage(user_id, dia, n) values (v_uid, current_date, 0) on conflict do nothing;
  update ft_ai_usage set n = n + 1, ultimo_em = now()
   where user_id = v_uid and dia = current_date and n < v_lim
     and (ultimo_em is null or ultimo_em < now() - make_interval(secs => v_int))
  returning n into v_n;
  if v_n is null then
    if exists (select 1 from ft_ai_usage where user_id = v_uid and dia = current_date and n >= v_lim)
      then return json_build_object('ok', false, 'motivo', 'limite', 'limite', v_lim);
      else return json_build_object('ok', false, 'motivo', 'muito_rapido', 'intervalo', v_int); end if;
  end if;
  return json_build_object('ok', true, 'usado', v_n, 'limite', v_lim);
end $$;
revoke execute on function public.ft_ai_consumir() from public, anon;
grant execute on function public.ft_ai_consumir() to authenticated;

-- ---------- 2) PERFIS E APROVAÇÃO DE CONTAS ----------
drop policy if exists "User own profile" on public.vip_profiles;
drop policy if exists perfil_le_proprio on public.vip_profiles;
drop policy if exists perfil_cria_proprio on public.vip_profiles;
drop policy if exists perfil_edita_proprio on public.vip_profiles;
create policy perfil_le_proprio on public.vip_profiles for select to authenticated
  using (lower(email) = lower(auth.jwt() ->> 'email'));
create policy perfil_cria_proprio on public.vip_profiles for insert to authenticated
  with check (lower(email) = lower(auth.jwt() ->> 'email') and role = 'user' and plan = 'free');
create policy perfil_edita_proprio on public.vip_profiles for update to authenticated
  using (lower(email) = lower(auth.jwt() ->> 'email')) with check (lower(email) = lower(auth.jwt() ->> 'email'));

-- regra comercial decidida no servidor: require_approval = false → conta nova entra aprovada no Free.
-- O app hoje já libera contas novas no Free (desde a v17), então deixamos a configuração coerente com isso.
-- Para voltar a exigir aprovação manual, ligue "Exigir aprovação" no painel admin (ou mude para true aqui).
update public.vip_app_config set require_approval = false where id = 1;
create or replace function public.ft_aprovacao_automatica() returns boolean language sql stable security definer set search_path = public as $$
  select not coalesce((select require_approval from vip_app_config where id = 1), true)
$$;
create or replace function public.ft_eh_dono() returns boolean language sql stable as $$
  select public.ft_is_admin() or coalesce(auth.jwt() ->> 'email', '') = 'edcleyresolve@gmail.com'
$$;

create or replace function public.ft_perfil_novo() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.ft_eh_dono() then return new; end if;
  new.role := 'user'; new.plan := 'free';
  new.status := case when public.ft_aprovacao_automatica() then 'approved' else 'pending' end;
  return new;
end $$;
drop trigger if exists ft_perfil_novo on public.vip_profiles;
create trigger ft_perfil_novo before insert on public.vip_profiles for each row execute function public.ft_perfil_novo();

create or replace function public.ft_protege_perfil() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.ft_eh_dono() then return new; end if;
  new.role := old.role; new.plan := old.plan; new.email := old.email;
  if new.status is distinct from old.status then
    if not (old.status = 'pending' and new.status = 'approved' and public.ft_aprovacao_automatica()) then new.status := old.status; end if;
  end if;
  return new;
end $$;
drop trigger if exists ft_protege_perfil on public.vip_profiles;
create trigger ft_protege_perfil before update on public.vip_profiles for each row execute function public.ft_protege_perfil();

create or replace function public.ft_audita_perfil() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status or new.plan is distinct from old.plan or new.role is distinct from old.role then
    insert into vip_audit_logs(id, actor_email, action, target, details)
    values ((extract(epoch from clock_timestamp()) * 1000000)::bigint, coalesce(auth.jwt() ->> 'email', 'sistema'), 'perfil_alterado', new.email,
            format('status %s→%s | plano %s→%s | papel %s→%s', old.status, new.status, old.plan, new.plan, old.role, new.role));
  end if;
  return new;
end $$;
drop trigger if exists ft_audita_perfil on public.vip_profiles;
create trigger ft_audita_perfil after update on public.vip_profiles for each row execute function public.ft_audita_perfil();

-- ---------- 3) BANCO ABERTO: só admin insere ----------
drop policy if exists banco_insere on public.ft_question_bank;
create policy banco_insere on public.ft_question_bank for insert to authenticated
  with check (public.ft_is_admin() and created_by = auth.uid());

-- ---------- 4) REPORTES: 1 por pessoa por questão ----------
delete from public.ft_reports a using public.ft_reports b
  where a.user_id = b.user_id and a.bank_hash = b.bank_hash and a.created_at > b.created_at;
create unique index if not exists ft_reports_um_por_usuario on public.ft_reports(user_id, bank_hash) where bank_hash is not null;

-- ---------- 5) ASSINANTES pelo painel admin ----------
create or replace function public.ft_admin_membros(p_grupo text default 'Assinantes')
returns table(email text, adicionado_em timestamptz) language plpgsql security definer set search_path = public as $$
begin
  if not public.ft_is_admin() then raise exception 'somente admin'; end if;
  return query select u.email::text, m.adicionado_em from ft_grupo_membros m join ft_grupos g on g.id = m.grupo_id join auth.users u on u.id = m.member_id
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
revoke execute on function public.ft_adicionar_amigo(text,text), public.ft_remover_amigo(text,text) from public, anon, authenticated;

-- ---------- 6) APROVAÇÕES INFORMADAS PELOS ALUNOS ----------
create table if not exists public.ft_aprovacoes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vestibular text not null check (char_length(vestibular) between 2 and 80),
  curso text not null check (char_length(curso) between 2 and 80),
  ano int not null check (ano between 2020 and 2100),
  link_comprovante text check (link_comprovante is null or char_length(link_comprovante) <= 300),
  verificado boolean not null default false,
  criado_em timestamptz not null default now()
);
alter table public.ft_aprovacoes enable row level security;
drop policy if exists aprov_le on public.ft_aprovacoes;
drop policy if exists aprov_cria on public.ft_aprovacoes;
drop policy if exists aprov_admin on public.ft_aprovacoes;
create policy aprov_le on public.ft_aprovacoes for select to authenticated using (user_id = auth.uid() or public.ft_is_admin());
create policy aprov_cria on public.ft_aprovacoes for insert to authenticated with check (user_id = auth.uid() and verificado = false);
create policy aprov_admin on public.ft_aprovacoes for all to authenticated using (public.ft_is_admin()) with check (public.ft_is_admin());
create or replace function public.ft_aprovacoes_verificadas() returns bigint language sql stable security definer set search_path = public as $$
  select count(*) from ft_aprovacoes where verificado
$$;
grant execute on function public.ft_aprovacoes_verificadas() to anon, authenticated;
