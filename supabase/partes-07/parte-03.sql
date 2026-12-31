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

