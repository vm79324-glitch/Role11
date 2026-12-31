-- notifications: destinatário lê/atualiza/apaga a própria; criar é só
-- admin/servidor. business_members: membro lê a própria; dono da empresa
-- e admin escrevem. app_settings: só admin.
-- Em deals/promos/reviews o SELECT exclui colunas sensíveis (e, para
-- anon, a do dono): select=* nessas tabelas falha para o cliente,
-- consulta com colunas explícitas continua funcionando.

do $$
declare
  rec record;
  v_relkind "char";
  v_owner_col text;
  v_biz_owner_col text;
  v_has_status boolean;
  v_has_business_id boolean;
  v_owner_cond text;
  v_biz_owner_cond text;
  v_public_cond text;
  v_status_guard text;
  v_read_roles text;
  v_safe_cols text;
  v_safe_cols_anon text;
  v_sensitive constant text :=
    '(email|e_mail|phone|telefone|whatsapp|cpf|cnpj|document|password|senha|token|secret|internal|privad|admin_note|moderation|birth|nascimento|(^|_)ip(_|$))';
begin
  select column_name into v_biz_owner_col from information_schema.columns
   where table_schema = 'public' and table_name = 'businesses'
     and column_name in ('owner_id','user_id','created_by','profile_id')
   order by case column_name when 'owner_id' then 1 when 'user_id' then 2
                             when 'created_by' then 3 else 4 end
   limit 1;

  for rec in
    select * from (values
      ('deals', 'publico'), ('promos', 'publico'), ('reviews', 'avaliacao'),
      ('submissions', 'privado_moderado'), ('owner_claims', 'claim'),
      ('favorites', 'privado'), ('event_interests', 'privado'),
      ('promo_likes', 'privado'), ('notifications', 'destinatario'),
      ('business_members', 'membros'), ('app_settings', 'admin')
    ) as v(tbl, kind)
  loop
    select c.relkind into v_relkind
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = rec.tbl;
    if v_relkind is null then
      raise notice 'tabela % nao existe: nada a endurecer.', rec.tbl;
      continue;
    end if;
    if v_relkind not in ('r', 'p') then
      raise notice 'objeto % nao e tabela (relkind %): pulado, auditar no 04b.', rec.tbl, v_relkind;
      continue;
    end if;

    select c.column_name into v_owner_col
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = rec.tbl
       and c.column_name in ('user_id','owner_id','created_by','author_id',
                             'claimant_id','submitted_by','profile_id',
                             'reporter_id','recipient_id','member_id')
     order by case c.column_name
                when 'recipient_id' then 1 when 'user_id' then 2
                when 'member_id' then 3 when 'owner_id' then 4
                when 'created_by' then 5 when 'author_id' then 6
                when 'claimant_id' then 7 when 'submitted_by' then 8
                when 'profile_id' then 9 else 10 end
     limit 1;

    -- submissions: o dono real é user_id (achado da aplicação); mesmo
    -- que exista submitted_by, ele não manda nas políticas.
    if rec.tbl = 'submissions' and exists (
         select 1 from information_schema.columns c
          where c.table_schema = 'public' and c.table_name = 'submissions'
            and c.column_name = 'user_id') then
      v_owner_col := 'user_id';
    end if;

    v_has_status := exists (select 1 from information_schema.columns c
                             where c.table_schema = 'public'
                               and c.table_name = rec.tbl
                               and c.column_name = 'status');
    v_has_business_id := exists (select 1 from information_schema.columns c
                                  where c.table_schema = 'public'
                                    and c.table_name = rec.tbl
                                    and c.column_name = 'business_id');

    v_owner_cond := case when v_owner_col is not null
                         then format('%I::text = auth.uid()::text', v_owner_col)
                         else 'false' end;

    -- Dono da empresa dona da linha (só business_members com business_id
    -- e businesses com coluna de dono detectável).
    if rec.kind = 'membros' and v_has_business_id
       and v_biz_owner_col is not null then
      v_biz_owner_cond := format(
        'exists (select 1 from public.businesses b '
        || 'where b.id::text = %I.business_id::text '
        || 'and b.%I::text = auth.uid()::text)', rec.tbl, v_biz_owner_col);
    else
      v_biz_owner_cond := 'false';
    end if;

    if rec.kind in ('publico', 'avaliacao') and v_has_status then
      v_public_cond := 'status::text in (''published'',''approved'',''active'',''visible'',''public'')';
      v_read_roles := 'anon, authenticated';
    else
      v_public_cond := 'false';
      v_read_roles := 'authenticated';
    end if;

    if v_has_status and rec.kind in ('publico','avaliacao','privado_moderado','claim') then
      v_status_guard := 'status is null or status::text not in '
        || '(''published'',''approved'',''accepted'',''active'',''visible'',''public'')';
    else
      v_status_guard := 'true';
    end if;

    if rec.kind in ('publico', 'avaliacao') then
      select string_agg(quote_ident(column_name), ', ' order by ordinal_position),
             string_agg(quote_ident(column_name), ', ' order by ordinal_position)
               filter (where column_name is distinct from v_owner_col)
        into v_safe_cols, v_safe_cols_anon
        from information_schema.columns
       where table_schema = 'public' and table_name = rec.tbl
         and column_name !~* v_sensitive;
      if v_safe_cols is not null then
        execute format('grant select (%s) on public.%I to authenticated',
                       v_safe_cols, rec.tbl);
      end if;
      if v_read_roles like 'anon%' and v_safe_cols_anon is not null then
        execute format('grant select (%s) on public.%I to anon',
                       v_safe_cols_anon, rec.tbl);
      end if;
    else
      execute format('grant select on public.%I to authenticated', rec.tbl);
    end if;
    execute format('grant insert, update, delete on public.%I to authenticated', rec.tbl);

    if rec.kind = 'admin' then
      -- app_settings: só administrador, em tudo.
      execute format('create policy %I on public.%I for all to authenticated '
                     || 'using (public.is_admin()) with check (public.is_admin())',
                     rec.tbl || '_admin_only', rec.tbl);
    elsif rec.kind = 'destinatario' then
      -- notifications: destinatário lê/atualiza/apaga a própria; criar é
      -- só administrador/servidor (ninguém forja aviso).
      execute format('create policy %I on public.%I for select to authenticated '
