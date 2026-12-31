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

select pg_temp.bora_quarentena(false);

-- 1. Colunas que faltam (só DDL; nenhum UPDATE ainda) ----------------------
do $$
begin
  if to_regclass('public.profiles') is null then
    raise exception '05 abortado: public.profiles nao existe. Rodar o 04b e reportar.';
  end if;
  alter table public.profiles
    add column if not exists account_type text not null default 'pf',
    add column if not exists status text not null default 'active',
    add column if not exists is_active boolean not null default true,
    add column if not exists age_band text,
    add column if not exists guardian_ack_at timestamptz,
    add column if not exists age_declared_at timestamptz,
    add column if not exists account_blocked boolean not null default false;
  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists age_rating smallint not null default 14,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
  if to_regclass('public.places') is not null then
    alter table public.places
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
  end if;
end $$;

-- 2. Reparo da função legada current_user_age() ----------------------------
-- Se ela existir (qualquer sobrecarga em public), o corpo passa a ler
-- SÓ profiles.age_band. Tipo de retorno e argumentos são preservados
-- (CREATE OR REPLACE não muda assinatura); os grants existentes também
-- são preservados, para não quebrar política legada que a chame como
-- anon/authenticated. Sem faixa declarada, devolve null/false: nunca
-- inventa idade. Se não existir, nada é criado com esse nome.
do $$
declare
  v_fn record;
  v_uid text;
  v_expr text;
begin
  for v_fn in
    select p.oid,
           pg_get_function_identity_arguments(p.oid) as args,
           p.pronargs as nargs,
           format_type(p.prorettype, null) as rettype
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'current_user_age'
  loop
    if v_fn.nargs = 0 then
      v_uid := 'auth.uid()';
    elsif v_fn.nargs = 1 then
      v_uid := '(select p2.id from public.profiles p2 where p2.id::text = $1::text)';
    else
      raise notice 'current_user_age(%) com % argumentos: nao reparada, auditar a mao.',
        v_fn.args, v_fn.nargs;
      continue;
    end if;
    if v_fn.rettype in ('smallint', 'integer', 'bigint', 'numeric',
                         'real', 'double precision') then
      v_expr := 'case p.age_band when ''18+'' then 18 '
             || 'when ''14-17'' then 14 else null end';
    elsif v_fn.rettype in ('text', 'character varying', 'character') then
      v_expr := 'p.age_band';
    elsif v_fn.rettype = 'boolean' then
      v_expr := 'coalesce(p.age_band = ''18+'', false)';
    else
      raise notice 'current_user_age(%) retorna %: nao reparada, auditar a mao.',
        v_fn.args, v_fn.rettype;
      continue;
    end if;
    execute format(
      'create or replace function public.current_user_age(%s) '
      || 'returns %s language sql stable security definer '
      || 'set search_path = public as $fn$ '
      || 'select %s from public.profiles p where p.id = %s '
      || '$fn$',
      v_fn.args, v_fn.rettype, v_expr, v_uid);
    raise notice 'current_user_age(%) reparada: agora le so age_band.', v_fn.args;
  end loop;
end $$;

