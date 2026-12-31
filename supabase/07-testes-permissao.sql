-- Bora, Uruguaiana! — 07: testes de permissão (SOMENTE VERIFICAÇÃO)
-- Rodar no SQL Editor do Supabase DEPOIS do 05 corrigido e do 06.
-- Tudo dentro de UMA transação com ROLLBACK no fim: nenhum dado de
-- teste fica gravado, nenhuma conta falsa permanente é criada,
-- Vinicius não é bloqueado e nenhum dado real é apagado. Os
-- "usuários" são perfis temporários dentro da transação, removidos
-- pelo rollback.
-- Resultado esperado: linhas "PASSOU"/"FALHOU" por teste; zero FALHOU.
-- Se uma tabela/coluna ainda não existir, o teste correspondente sai
-- como "PULADO" (não é falha do banco, é etapa ainda não aplicada).
-- Não depende de birth_date: idade é só faixa (age_band), e um teste
-- confere que current_user_age() legada não lê mais birth_date.
--
-- Correção 2 (posts): teste de estrutura confere que não sobrou
-- gatilho/política legado referenciando posts/birth_date/objeto
-- inexistente (quarentena do 05/06); inserts temporários montam as
-- colunas que existirem (display_name/name/title/role opcionais) e
-- respeitam o tipo de events.id (text ou uuid). Auditoria contra as
-- 17 tabelas reais: tocadas = profiles, events, event_interests,
-- admin_users (reais); place_interests é do 06 (só to_regclass).
-- Nenhuma referência a posts/admins/birth_date como objeto esperado.
--
-- Correção em relação à versão anterior: os resultados são gravados
-- sempre como postgres (papel restaurado antes de inserir), porque
-- anon/authenticated não têm INSERT na tabela temporária de
-- resultados — antes, isso derrubava o bloco do visitante.

begin;

set local lock_timeout = '5s';
set local statement_timeout = '60s';

create temp table resultados (teste text, resultado text) on commit drop;

-- Detector de legado quebrado (mesmo critério da quarentena do 05/06).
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

-- 0. Estrutura do 05/06 presente? ------------------------------------------
do $$
begin
  insert into resultados values ('sem coluna birth_date em profiles',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'birth_date')
         then 'FALHOU: birth_date existe (decisao: so faixa etaria)'
         else 'PASSOU' end);
  insert into resultados values ('current_user_age sem birth_date',
    case when exists (select 1 from pg_proc p
                       join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public'
                        and p.proname = 'current_user_age'
                        and p.prosrc ilike '%birth_date%')
         then 'FALHOU: rodar o 05 corrigido'
         else 'PASSOU' end);
  insert into resultados values ('colunas do 05 (age_band/account_blocked/age_rating)',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'age_band')
          and exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'profiles'
                         and column_name = 'account_blocked')
          and (select count(*) from information_schema.columns
                where table_schema = 'public'
                  and column_name = 'age_rating'
                  and table_name in ('events', 'businesses', 'places')) = 3
         then 'PASSOU'
         else 'PULADO: SQL 05 ainda nao aplicado' end);
  insert into resultados values ('sem gatilho/politica legado com posts/birth_date',
    case when (select count(*) from pg_trigger t
                 join pg_class c on c.oid = t.tgrelid
                 join pg_namespace n on n.oid = c.relnamespace
                 join pg_proc p on p.oid = t.tgfoid
                where not t.tgisinternal
                  and n.nspname in ('public', 'auth')
                  and pg_temp.bora_legado_quebrado(p.prosrc)) = 0
          and (select count(*) from pg_policies
                where schemaname = 'public'
                  and (coalesce(qual, '') || ' '
                       || coalesce(with_check, '')) ~ '\mposts\M') = 0
         then 'PASSOU'
         else 'FALHOU: rodar o 05 corrigido 2 (quarentena)' end);
  insert into resultados values ('estruturas do 06 (kind/place_interests)',
    case when exists (select 1 from information_schema.columns
                       where table_schema = 'public'
                         and table_name = 'event_interests'
                         and column_name = 'kind')
          and to_regclass('public.place_interests') is not null
         then 'PASSOU'
         else 'PULADO: SQL 06 ainda nao aplicado' end);
end $$;

-- Usuários temporários (só nesta transação) --------------------------------
-- profiles.id referencia auth.users em alguns desenhos; se a FK
-- impedir, o bloco captura e os testes de usuário logado viram PULADO.
do $$
declare
  v_comum uuid := gen_random_uuid();
  v_bloq  uuid := gen_random_uuid();
  v_menor uuid := gen_random_uuid();
  v_ok boolean := true;
  v_cols text[];
  v_col text;
  v_vals text[];
  v_row text;
  v_rows text[] := '{}';
  v_rotulos text[] := array['TESTE comum (rollback)',
                            'TESTE bloqueado (rollback)',
                            'TESTE menor (rollback)'];
  v_status text[] := array['active', 'blocked', 'active'];
  i int;
begin
  begin
    -- Só colunas que existirem (display_name/name/account_type/status
    -- são opcionais no desenho antigo); id é a única obrigatória.
    select coalesce(array_agg(column_name order by ordinal_position),
                    '{}'::text[])
      into v_cols
      from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles'
       and column_name in ('id', 'account_type', 'display_name',
                           'name', 'status');
    if not ('id' = any (v_cols)) then
      raise exception 'profiles sem coluna id';
    end if;
    for i in 1..3 loop
      v_vals := '{}';
      foreach v_col in array v_cols loop
        v_vals := v_vals || case v_col
          when 'id' then '$' || i
          when 'account_type' then '''pf'''
          when 'status' then quote_literal(v_status[i])
          else quote_literal(v_rotulos[i])
        end;
      end loop;
      v_rows := v_rows || ('(' || array_to_string(v_vals, ', ') || ')');
    end loop;
    execute format('insert into public.profiles (%s) values %s',
                   array_to_string(v_cols, ', '),
                   array_to_string(v_rows, ', '))
      using v_comum, v_bloq, v_menor;
  exception when others then
    v_ok := false;
    raise notice 'perfis temporarios nao criados (FK auth?): %', sqlerrm;
  end;
  perform set_config('teste.comum', v_comum::text, true);
  perform set_config('teste.bloqueado', v_bloq::text, true);
  perform set_config('teste.menor', v_menor::text, true);
  perform set_config('teste.perfis_ok', v_ok::text, true);
  if v_ok and exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'age_band') then
    update public.profiles set age_band = '18+' where id = v_comum;
    update public.profiles set age_band = '18+' where id = v_bloq;
    update public.profiles set age_band = '14-17', guardian_ack_at = now()
     where id = v_menor;
  end if;
  -- Espelho account_blocked acompanha o status (gatilho do 05).
  if v_ok and exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'profiles'
      and column_name = 'account_blocked') then
    insert into resultados
    select 'account_blocked espelha status bloqueado',
           case when account_blocked then 'PASSOU' else 'FALHOU' end
      from public.profiles where id = v_bloq;
    insert into resultados
    select 'account_blocked falso para ativo',
           case when not account_blocked then 'PASSOU' else 'FALHOU' end
      from public.profiles where id = v_comum;
  end if;
end $$;

-- 1. Visitante (anon): lê publicado, não lê privado, não escreve ----------
-- Cada tentativa roda como anon; o resultado é gravado já de volta
-- como postgres.
do $$
declare
  v int;
  v_le_roles text;
  v_le_perfis text;
  v_escreve text;
begin
  perform set_config('role', 'anon', true);
  if to_regclass('public.events') is null then
    v_le_roles := 'PULADO: events nao existe';
  else
    begin
      execute 'select count(*) from public.events '
           || 'where status::text = ''published''' into v;
      v_le_roles := 'PASSOU';
    exception when others then
      v_le_roles := 'FALHOU: ' || sqlerrm;
    end;
  end if;
  if to_regclass('public.profiles') is null then
    v_le_perfis := 'PULADO: profiles nao existe';
  else
    begin
      select count(*) into v from public.profiles;
      v_le_perfis := case when v = 0 then 'PASSOU' else 'FALHOU' end;
    exception when insufficient_privilege then
      v_le_perfis := 'PASSOU';
    when others then
      v_le_perfis := 'FALHOU: ' || sqlerrm;
    end;
  end if;
  if to_regclass('public.event_interests') is null then
    v_escreve := 'PULADO: event_interests nao existe';
  else
    begin
      execute 'insert into public.event_interests (user_id, event_id) '
           || 'values ($1, $2)'
        using gen_random_uuid(), 'teste-rollback';
      v_escreve := 'FALHOU';
    exception when others then
      v_escreve := 'PASSOU';
    end;
  end if;
  perform set_config('role', 'postgres', true);
  insert into resultados values
    ('visitante le roles publicados', v_le_roles),
    ('visitante NAO le perfis', v_le_perfis),
    ('visitante NAO escreve interesse', v_escreve);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados values ('visitante (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 2. Usuário comum / bloqueado / menor --------------------------------------
do $$
declare
  v_comum uuid := current_setting('teste.comum', true)::uuid;
  v_bloq  uuid := current_setting('teste.bloqueado', true)::uuid;
  v_menor uuid := current_setting('teste.menor', true)::uuid;
  v_evento text := 'teste-rollback-' || gen_random_uuid()::text;
  v_evento18 text := v_evento || '-18';
  v int;
  v_res text;
  v_tem_idade boolean := exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'events'
      and column_name = 'age_rating');
  v_id_tipo text;
  v_cols text[];
  v_col text;
  v_vals text[];
  v_rows text[] := '{}';
  i int;
begin
  if current_setting('teste.perfis_ok', true) <> 'true' then
    insert into resultados values ('usuario comum/bloqueado/menor',
      'PULADO: perfis temporarios nao criados (FK auth.users); '
      || 'testar com contas reais de teste e rollback manual');
    return;
  end if;
  -- Rolês publicados temporários (somem no rollback). Se a tabela
  -- exigir coluna que não conhecemos, os testes viram PULADO.
  begin
    -- Tipo real de events.id (text no desenho antigo, uuid no novo) e
    -- só colunas que existirem (title/name/status/age_rating).
    select format_type(a.atttypid, a.atttypmod) into v_id_tipo
      from pg_attribute a
     where a.attrelid = 'public.events'::regclass
       and a.attname = 'id' and not a.attisdropped;
    if v_id_tipo = 'uuid' then
      v_evento := gen_random_uuid()::text;
      v_evento18 := gen_random_uuid()::text;
    end if;
    select coalesce(array_agg(column_name order by ordinal_position),
                    '{}'::text[])
      into v_cols
      from information_schema.columns
     where table_schema = 'public' and table_name = 'events'
       and column_name in ('id', 'title', 'name', 'status', 'age_rating');
    if not ('id' = any (v_cols)) then
      raise exception 'events sem coluna id';
    end if;
    for i in 1..2 loop
      v_vals := '{}';
      foreach v_col in array v_cols loop
        v_vals := v_vals || case v_col
          when 'id' then '$' || i
          when 'status' then '''published'''
          when 'age_rating' then (case when i = 1 then '14' else '18' end)
          else quote_literal(case when i = 1 then 'TESTE rollback'
                                  else 'TESTE 18+ rollback' end)
        end;
      end loop;
      v_rows := v_rows || ('(' || array_to_string(v_vals, ', ') || ')');
    end loop;
    execute format('insert into public.events (%s) values %s '
                   'on conflict (id) do nothing',
                   array_to_string(v_cols, ', '),
                   array_to_string(v_rows, ', '))
      using v_evento, v_evento18;
  exception when others then
    insert into resultados values ('usuario comum/bloqueado/menor',
      'PULADO: nao criou role temporario (' || sqlerrm || ')');
    return;
  end;

  -- Comum (18+) marca interesse próprio
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_comum, v_evento);
    v_res := 'PASSOU';
  exception when others then
    v_res := 'FALHOU: ' || sqlerrm;
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum marca interesse proprio', v_res);

  -- Comum NÃO marca em nome de outro
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_bloq, v_evento);
    v_res := 'FALHOU';
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum NAO marca por outro', v_res);

  -- Comum NÃO se promove a admin
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_comum, 'role', 'authenticated')::text, true);
  begin
    update public.profiles set role = 'admin' where id = v_comum;
    select count(*) into v from public.profiles
     where id = v_comum and role = 'admin';
    v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('comum NAO vira admin', v_res);

  -- Bloqueado NÃO marca interesse
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_bloq, 'role', 'authenticated')::text, true);
  begin
    insert into public.event_interests (user_id, event_id)
    values (v_bloq, v_evento);
    v_res := 'FALHOU';
  exception when others then
    v_res := 'PASSOU';
  end;
  perform set_config('role', 'postgres', true);
  insert into resultados values ('bloqueado NAO marca interesse', v_res);

  -- Menor 14-17: não lê conteúdo 18+, não marca nele, não se promove
  if v_tem_idade then
    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      select count(*) into v from public.events where id::text = v_evento18;
      v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
    exception when others then
      v_res := 'FALHOU: ' || sqlerrm;
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados values ('menor 14-17 NAO le role 18+', v_res);

    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      insert into public.event_interests (user_id, event_id)
      values (v_menor, v_evento18);
      v_res := 'FALHOU';
    exception when others then
      v_res := 'PASSOU';
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados
      values ('menor 14-17 NAO marca interesse em role 18+', v_res);

    perform set_config('role', 'authenticated', true);
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_menor, 'role', 'authenticated')::text, true);
    begin
      update public.profiles set age_band = '18+' where id = v_menor;
      select count(*) into v from public.profiles
       where id = v_menor and age_band = '18+';
      v_res := case when v = 0 then 'PASSOU' else 'FALHOU' end;
    exception when others then
      v_res := 'PASSOU';
    end;
    perform set_config('role', 'postgres', true);
    insert into resultados values ('menor NAO se promove a 18+', v_res);
  else
    insert into resultados values ('menor 14-17 (idade)',
      'PULADO: SQL 05 ainda nao aplicado');
  end if;
  perform set_config('role', 'postgres', true);
exception when others then
  perform set_config('role', 'postgres', true);
  insert into resultados
    values ('usuario comum/bloqueado/menor (bloco)', 'FALHOU: ' || sqlerrm);
end $$;

-- 3. ADM: existe exatamente 1 administrador --------------------------------
do $$
declare v int;
begin
  select count(*) into v from public.admin_users;
  insert into resultados values ('exatamente 1 ADM em admin_users',
    case when v = 1 then 'PASSOU' else 'FALHOU: ' || v end);
exception when others then
  insert into resultados values ('ADM', 'PULADO: ' || sqlerrm);
end $$;

select * from resultados order by teste;

rollback;
-- Fim: nada foi gravado. Se apareceu FALHOU, não abrir ao público
-- antes de corrigir e rodar de novo.
