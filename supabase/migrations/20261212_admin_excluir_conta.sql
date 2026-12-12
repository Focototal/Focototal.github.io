-- Permite ao administrador excluir uma conta (login + perfil + dados sincronizados).
-- A pessoa pode se cadastrar de novo depois. Contas BLOQUEADAS não devem ser excluídas: o bloqueio é o que impede o retorno.
create or replace function public.ft_admin_excluir_conta(p_email text)
returns text language plpgsql security definer set search_path = public, auth as $$
declare v_email text := lower(trim(p_email)); v_uid uuid;
begin
  if lower(coalesce(auth.jwt() ->> 'email','')) <> 'edcleyresolve@gmail.com' then raise exception 'apenas o administrador'; end if;
  if v_email = 'edcleyresolve@gmail.com' then raise exception 'não é possível excluir o administrador'; end if;
  select id into v_uid from auth.users where lower(email) = v_email;
  if v_uid is not null then delete from public.foco_total_sync where user_id = v_uid; end if;
  delete from public.vip_profiles where lower(email) = v_email;
  if v_uid is not null then delete from auth.users where id = v_uid; end if;
  return 'excluida';
end $$;
revoke all on function public.ft_admin_excluir_conta(text) from public, anon;
grant execute on function public.ft_admin_excluir_conta(text) to authenticated;
