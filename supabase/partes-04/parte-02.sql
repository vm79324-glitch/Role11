                    and table_name = 'admin_users'
                    and column_name = 'user_id') then
    raise exception '04 abortado: admin_users sem coluna user_id. Rodar o 04b e reportar.';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 1. Colunas das correções diretas + alinhamento do núcleo (aditivo,
--    guardado por existência da tabela)
-- ---------------------------------------------------------------------------

do $$
begin
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists description text not null default '',
      add column if not exists category text not null default 'comercio',
      add column if not exists address_text text not null default '',
      add column if not exists neighborhood text not null default '',
      add column if not exists instagram_url text,
      add column if not exists status text not null default 'pending',
      add column if not exists reviewed_by uuid references auth.users (id),
      add column if not exists reviewed_at timestamptz,
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.businesses set neighborhood = '' where neighborhood is null;
    update public.businesses set status = 'pending' where status is null;
    update public.businesses set description = '' where description is null;
    update public.businesses set category = 'comercio' where category is null;
    update public.businesses set address_text = '' where address_text is null;
    alter table public.businesses
      alter column neighborhood set default '',
      alter column neighborhood set not null,
      alter column status set default 'pending',
      alter column status set not null;
  end if;

  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists organizer_id uuid references public.profiles (id) on delete cascade,
      add column if not exists business_id uuid,
      add column if not exists description text not null default '',
      add column if not exists category text not null default 'cultura',
      add column if not exists period text not null default 'dia',
      add column if not exists location_text text not null default '',
      add column if not exists starts_at timestamptz,
      add column if not exists ends_at timestamptz,
      add column if not exists status text not null default 'draft',
      add column if not exists price_cents integer not null default 500,
      add column if not exists published_at timestamptz,
      add column if not exists removed_by uuid references auth.users (id),
      add column if not exists removed_reason text,
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.events set location_text = '' where location_text is null;
    update public.events set period = 'dia'
     where period is null or period::text not in ('dia', 'noite', 'madrugada');
    update public.events set category = 'cultura'
     where category is null
        or category::text not in ('esporte','jovens','rimas','cursos','cultura','natureza','noite');
    update public.events set status = 'draft'
     where status is null
        or status::text not in ('draft','pending_payment','published','cancelled','removed');
    update public.events set description = '' where description is null;
    update public.events set price_cents = 500 where price_cents is null;
    alter table public.events
      alter column period set default 'dia',
      alter column period set not null,
      alter column location_text set default '',
      alter column location_text set not null,
      alter column status set default 'draft',
      alter column status set not null;
  end if;

  if to_regclass('public.profiles') is not null then
    alter table public.profiles
      add column if not exists account_type text not null default 'pf',
      add column if not exists display_name text not null default '',
      add column if not exists status text not null default 'active',
      add column if not exists is_active boolean not null default true,
      add column if not exists role text not null default 'user',
      add column if not exists blocked_reason text,
      add column if not exists blocked_at timestamptz,
      add column if not exists blocked_by uuid references auth.users (id),
      add column if not exists created_at timestamptz not null default now(),
      add column if not exists updated_at timestamptz not null default now();
    update public.profiles set display_name = '' where display_name is null;
    update public.profiles set account_type = 'pf'
     where account_type is null or account_type::text not in ('pf', 'empresa');
    update public.profiles set status = 'active'
     where status is null or status::text not in ('active', 'blocked');
    update public.profiles set role = 'user'
     where role is null or role::text not in ('user', 'admin');
    update public.profiles set is_active = (status = 'active')
     where is_active is null;
    alter table public.profiles
      alter column account_type set default 'pf',
      alter column account_type set not null,
      alter column display_name set default '',
      alter column display_name set not null,
      alter column status set default 'active',
      alter column status set not null,
      alter column is_active set default true,
      alter column is_active set not null,
      alter column role set default 'user',
      alter column role set not null;
  end if;

  if to_regclass('public.reports') is not null then
    alter table public.reports
      add column if not exists details text not null default '',
      add column if not exists status text not null default 'open',
      add column if not exists reviewed_by uuid references auth.users (id),
      add column if not exists reviewed_at timestamptz,
      add column if not exists created_at timestamptz not null default now();
    update public.reports set details = '' where details is null;
    update public.reports set status = 'open' where status is null;
    alter table public.reports
      alter column details set default '',
      alter column details set not null,
      alter column status set default 'open',
      alter column status set not null;
  end if;

  if to_regclass('public.places') is not null then
