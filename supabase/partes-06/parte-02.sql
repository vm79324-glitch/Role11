  for v in
    select e.evtname, p.proname
      from pg_event_trigger e
      join pg_proc p on p.oid = e.evtfoid
     where p.proname = any (v_nomes)
  loop
    execute format('drop event trigger if exists %I', v.evtname);
    raise notice 'quarentena: event trigger % removido (funcao %).',
      v.evtname, v.proname;
  end loop;

  for v in
    select t.tgname, c.relname as tabela, n.nspname as esquema, p.proname
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
      join pg_proc p on p.oid = t.tgfoid
     where not t.tgisinternal
       and n.nspname in ('public', 'auth')
       and p.proname = any (v_nomes)
  loop
    execute format('drop trigger if exists %I on %I.%I',
                   v.tgname, v.esquema, v.tabela);
    raise notice 'quarentena: gatilho % em %.% removido (funcao %).',
      v.tgname, v.esquema, v.tabela, v.proname;
  end loop;

  for v in
    select schemaname, tablename, policyname,
           coalesce(qual, '') || ' ' || coalesce(with_check, '') as expr
      from pg_policies
     where schemaname = 'public'
  loop
    if v.expr ~ '\mposts\M' or v.expr ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.expr ~ ('\m' || nm || '\s*\(')) then
      execute format('drop policy if exists %I on %I.%I',
                     v.policyname, v.schemaname, v.tablename);
      raise notice 'quarentena: politica % em % removida (legado quebrado).',
        v.policyname, v.tablename;
    end if;
  end loop;

  for v in
    select c.conname, t.relname as tabela,
           pg_get_constraintdef(c.oid) as def
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
      join pg_namespace n on n.oid = t.relnamespace
     where c.contype = 'c' and n.nspname = 'public'
  loop
    if v.def ~ '\mposts\M' or v.def ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.def ~ ('\m' || nm || '\s*\(')) then
      execute format('alter table public.%I drop constraint if exists %I',
                     v.tabela, v.conname);
      raise notice 'quarentena: trava % em % removida (legado quebrado).',
        v.conname, v.tabela;
    end if;
  end loop;

  for v in
    select t.relname as tabela, a.attname as coluna,
           pg_get_expr(d.adbin, d.adrelid) as expr
      from pg_attrdef d
      join pg_class t on t.oid = d.adrelid
      join pg_namespace n on n.oid = t.relnamespace
      join pg_attribute a on a.attrelid = t.oid and a.attnum = d.adnum
     where n.nspname = 'public'
  loop
    if v.expr ~ '\mposts\M' or v.expr ~ '\mbirth_date\M'
       or exists (select 1 from unnest(v_nomes) as nm
                   where v.expr ~ ('\m' || nm || '\s*\(')) then
      execute format('alter table public.%I alter column %I drop default',
                     v.tabela, v.coluna);
      raise notice 'quarentena: default de %.% removido (legado quebrado).',
        v.tabela, v.coluna;
    end if;
  end loop;

  for v in
    select p.oid, p.proname,
           pg_get_function_identity_arguments(p.oid) as args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = any (v_nomes)
  loop
    if not exists (select 1 from pg_trigger t where t.tgfoid = v.oid)
       and not exists (select 1 from pg_event_trigger e
                        where e.evtfoid = v.oid)
       and not exists (select 1 from pg_policies
                        where schemaname = 'public'
                          and (coalesce(qual, '') || ' '
                               || coalesce(with_check, ''))
                              ~ ('\m' || v.proname || '\s*\('))
       and not exists (select 1 from pg_views
                        where schemaname = 'public'
                          and definition ~ ('\m' || v.proname || '\s*\('))
    then
      execute format(
        'revoke all on function public.%I(%s) '
        'from public, anon, authenticated', v.proname, v.args);
      raise notice 'quarentena: execute revogado de %(%) (legado quebrado).',
        v.proname, v.args;
    end if;
  end loop;
end
$q$;

select pg_temp.bora_quarentena(true);
-- is_admin() é do 04; se faltar (ordem trocada), cria a versão mínima
-- a partir do que existir (admin_users e/ou profiles.role), para as
-- funções/políticas abaixo não abortarem por função ausente.
do $$
declare
  v_expr text;
begin
  if exists (select 1 from pg_proc p
              join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname = 'is_admin'
               and p.pronargs = 0) then
    return;
  end if;
  raise notice 'is_admin() ausente (04 nao aplicado?): criando versao minima.';
  if to_regclass('public.admin_users') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'profiles'
                    and column_name = 'role') then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid()) or exists '
           || '(select 1 from public.profiles p where p.id = auth.uid() '
           || 'and p.role = ''admin'')';
  elsif to_regclass('public.admin_users') is not null then
    v_expr := 'exists (select 1 from public.admin_users a '
           || 'where a.user_id = auth.uid())';
  elsif exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles'
                   and column_name = 'role') then
    v_expr := 'exists (select 1 from public.profiles p '
           || 'where p.id = auth.uid() and p.role = ''admin'')';
  else
    v_expr := 'false';
  end if;
  execute format(
    'create or replace function public.is_admin() returns boolean '
    'language sql stable security definer set search_path = public '
    'as $fn$ select auth.uid() is not null and (%s) $fn$', v_expr);
  revoke all on function public.is_admin() from public;
  grant execute on function public.is_admin() to anon, authenticated;
end $$;

