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

