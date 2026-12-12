-- Gera o esquema atual do Foco Total (tabelas, regras RLS, funções e gatilhos) num único texto.
-- Supabase → SQL Editor → cole e rode → copie o resultado da coluna "sql".
select string_agg(x, E'\n\n' order by ord, nm) as sql from (
 select 1 ord, c.relname nm, '-- tabela ' || c.relname || E'\ncreate table if not exists public.' || c.relname || ' (' || E'\n  ' ||
   (select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod) || case when a.attnotnull then ' not null' else '' end ||
     coalesce(' default ' || pg_get_expr(d.adbin, d.adrelid), ''), E',\n  ' order by a.attnum)
    from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
    where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) ||
   coalesce((select E',\n  ' || string_agg(pg_get_constraintdef(k.oid), E',\n  ') from pg_constraint k where k.conrelid = c.oid and k.contype in ('p','u','f','c')), '') ||
   E'\n);' || case when c.relrowsecurity then E'\nalter table public.' || c.relname || ' enable row level security;' else '' end x
 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind = 'r'
 union all
 select 2, p.polrelid::regclass::text || p.polname, 'create policy ' || quote_ident(p.polname) || ' on ' || p.polrelid::regclass || ' for ' ||
   case p.polcmd when 'r' then 'select' when 'a' then 'insert' when 'w' then 'update' when 'd' then 'delete' else 'all' end ||
   ' to ' || coalesce((select string_agg(rolname, ', ') from pg_roles where oid = any(p.polroles)), 'public') ||
   coalesce(' using (' || pg_get_expr(p.polqual, p.polrelid) || ')', '') || coalesce(' with check (' || pg_get_expr(p.polwithcheck, p.polrelid) || ')', '') || ';'
 from pg_policy p join pg_class c on c.oid = p.polrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public'
 union all
 select 3, p.proname, pg_get_functiondef(p.oid) || ';' from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.prokind = 'f'
 union all
 select 4, t.tgname, pg_get_triggerdef(t.oid) || ';' from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and not t.tgisinternal
) s;
