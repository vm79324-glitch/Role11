                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_read_hardened', rec.tbl, v_owner_cond);
      execute format('create policy %I on public.%I for insert to authenticated '
                     || 'with check (public.is_admin())',
                     rec.tbl || '_insert_hardened', rec.tbl);
      execute format('create policy %I on public.%I for update to authenticated '
                     || 'using (%s or public.is_admin()) '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_update_hardened', rec.tbl,
                     v_owner_cond, v_owner_cond);
      execute format('create policy %I on public.%I for delete to authenticated '
                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_delete_hardened', rec.tbl, v_owner_cond);
    elsif rec.kind = 'membros' then
      -- business_members: membro lê a própria linha; dono da empresa e
      -- administrador leem/escrevem. Membro comum não se promove.
      execute format('create policy %I on public.%I for select to authenticated '
                     || 'using (%s or %s or public.is_admin())',
                     rec.tbl || '_read_hardened', rec.tbl,
                     v_owner_cond, v_biz_owner_cond);
      execute format('create policy %I on public.%I for insert to authenticated '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_insert_hardened', rec.tbl, v_biz_owner_cond);
      execute format('create policy %I on public.%I for update to authenticated '
                     || 'using (%s or public.is_admin()) '
                     || 'with check (%s or public.is_admin())',
                     rec.tbl || '_update_hardened', rec.tbl,
                     v_biz_owner_cond, v_biz_owner_cond);
      execute format('create policy %I on public.%I for delete to authenticated '
                     || 'using (%s or public.is_admin())',
                     rec.tbl || '_delete_hardened', rec.tbl, v_biz_owner_cond);
    else
      execute format(
        'create policy %I on public.%I for select to %s '
        || 'using (%s or %s or public.is_admin())',
        rec.tbl || '_read_hardened', rec.tbl, v_read_roles,
        v_public_cond, v_owner_cond);
      execute format(
        'create policy %I on public.%I for insert to authenticated '
        || 'with check (public.is_admin() or (%s and public.is_active_user() and (%s)))',
        rec.tbl || '_insert_hardened', rec.tbl, v_owner_cond, v_status_guard);
      execute format(
        'create policy %I on public.%I for update to authenticated '
        || 'using (%s or public.is_admin()) '
        || 'with check (public.is_admin() or (%s and public.is_active_user() and (%s)))',
        rec.tbl || '_update_hardened', rec.tbl,
        v_owner_cond, v_owner_cond, v_status_guard);
      if rec.kind = 'claim' then
        execute format(
          'create policy %I on public.%I for delete to authenticated '
          || 'using (public.is_admin())',
          rec.tbl || '_delete_hardened', rec.tbl);
      else
        execute format(
          'create policy %I on public.%I for delete to authenticated '
          || 'using (%s or public.is_admin())',
          rec.tbl || '_delete_hardened', rec.tbl, v_owner_cond);
      end if;
    end if;

    raise notice 'tabela % endurecida: dono=%, status=%, leitura_publica=%',
      rec.tbl, coalesce(v_owner_col, '(nenhuma coluna de dono conhecida)'),
      v_has_status, (v_public_cond <> 'false');
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 6. Views e funções: cliente não escreve em view; view desconhecida sem
--    acesso de cliente; função administrativa antiga fora do cliente
-- ---------------------------------------------------------------------------

do $$
declare
  v_view record;
  v_col record;
begin
  for v_view in
    select c.relname as nome
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind in ('v', 'm')
  loop
    for v_col in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = v_view.nome
    loop
      execute format('revoke all (%I) on table public.%I from public, anon, authenticated',
                     v_col.column_name, v_view.nome);
    end loop;
    execute format('revoke all on table public.%I from public, anon, authenticated',
                   v_view.nome);
    -- Explícito (achado da aplicação: as views de contagem tinham
    -- TRUNCATE para anon): nenhuma escrita de cliente em view.
    execute format('revoke insert, update, delete, truncate, references, trigger '
                   || 'on table public.%I from public, anon, authenticated',
                   v_view.nome);
    if v_view.nome in ('event_interest_counts', 'place_rating_summary',
                       'promo_like_counts') then
      execute format('grant select on public.%I to anon, authenticated', v_view.nome);
    else
      raise notice 'view % desconhecida: sem acesso de cliente ate auditar a definicao (04b Q8).',
        v_view.nome;
    end if;
  end loop;
end $$;

do $$
declare
  v_sig text;
begin
  foreach v_sig in array array[
    'public.admin_delete_content(text, text)',
    'public.admin_review_claim(uuid, text)',
    'public.admin_review_submission(uuid, text)',
    'public.admin_set_role(uuid, text)',
    'public.admin_upsert_deal(text, jsonb)',
    'public.admin_upsert_event(text, jsonb)',
    'public.admin_upsert_place(text, jsonb)',
    'public.admin_upsert_promo(text, jsonb)',
    'public.rls_auto_enable()',
    'public.handle_new_user()',
    'public.prepare_profile_insert()',
    'public.protect_business_fields()',
    'public.protect_event_fields()',
    'public.protect_profile_fields()'
  ] loop
    if to_regprocedure(v_sig) is not null then
      execute format('revoke all on function %s from public, anon, authenticated', v_sig);
    end if;
  end loop;

  -- Funções do app, se existirem: ação de ADM só authenticated (confere
  -- is_admin() por dentro); is_admin/profile_is_active também anon,
  -- porque as políticas de leitura pública as chamam.
  foreach v_sig in array array[
    'public.admin_block_user(uuid, text)',
    'public.admin_unblock_user(uuid)',
    'public.admin_review_business(uuid, text)',
    'public.admin_remove_event(uuid, text)',
    'public.admin_review_report(uuid, text)',
    'public.am_i_admin()',
    'public.is_active_user()'
