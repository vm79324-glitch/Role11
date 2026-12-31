--     public.<nome> que não é tabela/view/sequência, função nem tipo;
--   * REMOVE gatilho/event trigger/política/trava/default que dependa
--     dela (objeto quebrado: dispará-lo já falha hoje; removê-lo não
--     apaga dado nenhum) e avisa por NOTICE o nome de cada um;
--   * revoga execute (public/anon/authenticated) das funções quebradas
--     que sobrarem sem uso, para cliente não chamá-las via RPC.
-- Funções nossas/conhecidas (is_admin, protect_*, handle_new_user etc.)
-- nunca entram na quarentena. current_user_age() só entra na 2ª passada
-- (depois do reparo da seção 2): se o reparo funcionar, ela fica.
create or replace function pg_temp.bora_legado_quebrado(p_src text)
returns boolean
language sql
stable
as $q$
  select p_src ~ '\mposts\M'
      or p_src ~ '\mbirth_date\M'
      or exists (
           select 1
             from regexp_matches(lower(p_src),
                                 'public\.([a-z_][a-z0-9_]*)', 'g') as m(ref)
            where to_regclass('public.' || m.ref[1]) is null
              and not exists (select 1 from pg_proc f
                               join pg_namespace fn on fn.oid = f.pronamespace
                              where fn.nspname = 'public'
                                and f.proname = m.ref[1])
              and not exists (select 1 from pg_type ty
                               join pg_namespace tn on tn.oid = ty.typnamespace
                              where tn.nspname = 'public'
                                and ty.typname = m.ref[1]))
$q$;

create or replace function pg_temp.bora_quarentena(p_incluir_age boolean)
returns void
language plpgsql
as $q$
declare
  v record;
  v_nomes text[];
  v_expr text;
begin
  select coalesce(array_agg(distinct p.proname), '{}'::text[])
    into v_nomes
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname not in ('is_admin', 'am_i_admin', 'is_active_user',
       'profile_is_active', 'my_age_band', 'can_see_age_rating',
       'can_participate', 'protect_age_band', 'sync_account_blocked',
       'protect_profile_fields', 'protect_business_fields',
       'protect_event_fields', 'prepare_profile_insert',
       'handle_new_user')
     and (p_incluir_age or p.proname <> 'current_user_age')
     and pg_temp.bora_legado_quebrado(p.prosrc);
  if coalesce(array_length(v_nomes, 1), 0) = 0 then
    raise notice 'quarentena: nenhum objeto legado quebrado encontrado.';
    return;
  end if;
  raise notice 'quarentena: funcoes legadas quebradas: %', v_nomes;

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

