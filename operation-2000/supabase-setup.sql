-- NILLOC OPERATION 2,000: additive schema completion.
-- Back up the project before running. This script preserves existing records.
-- Run in Supabase SQL Editor as project owner.

create extension if not exists pgcrypto;

-- Weekly plan header: the exported schema has weekly_plan_items but no parent table.
create table if not exists public.weekly_plans (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  week_start date not null,
  week_end date not null,
  status text not null default 'draft' check (status in ('draft','submitted','approved','needs_changes')),
  team_notes text,
  admin_notes text,
  created_by uuid references auth.users(id),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint weekly_plan_dates_check check (week_end >= week_start)
);

alter table public.weekly_plan_items
  add column if not exists completion_status text not null default 'planned',
  add column if not exists completion_notes text,
  add column if not exists completed_at timestamptz;

do $$ begin
  if not exists (select 1 from pg_constraint where conname='weekly_plan_items_plan_id_fkey') then
    alter table public.weekly_plan_items
      add constraint weekly_plan_items_plan_id_fkey
      foreign key (plan_id) references public.weekly_plans(id) on delete cascade;
  end if;
end $$;

create index if not exists idx_locations_team_date on public.outreach_locations(team_id, visit_date);
create index if not exists idx_activities_team_date on public.outreach_activities(team_id, activity_date);
create index if not exists idx_memberships_team_date on public.memberships(team_id, registration_date);
create index if not exists idx_followups_team_date on public.follow_ups(team_id, follow_up_date);
create index if not exists idx_weekly_plans_team_week on public.weekly_plans(team_id, week_start);

-- Helper functions used by RLS policies.
create or replace function public.op2000_is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin' and p.active=true); $$;

create or replace function public.op2000_my_team()
returns uuid language sql stable security definer set search_path=public
as $$ select team_id from public.profiles where id=auth.uid() and active=true limit 1; $$;

grant execute on function public.op2000_is_admin() to authenticated;
grant execute on function public.op2000_my_team() to authenticated;

-- Enable RLS on all application tables.
alter table public.teams enable row level security;
alter table public.profiles enable row level security;
alter table public.outreach_locations enable row level security;
alter table public.outreach_activities enable row level security;
alter table public.memberships enable row level security;
alter table public.follow_ups enable row level security;
alter table public.contacts enable row level security;
alter table public.payments enable row level security;
alter table public.activity_logs enable row level security;
alter table public.weekly_plans enable row level security;
alter table public.weekly_plan_items enable row level security;

-- Read access: admins see all; team users see only their assigned team.
drop policy if exists op2000_teams_read on public.teams;
create policy op2000_teams_read on public.teams for select to authenticated
using (public.op2000_is_admin() or id=public.op2000_my_team());

drop policy if exists op2000_profiles_read on public.profiles;
create policy op2000_profiles_read on public.profiles for select to authenticated
using (public.op2000_is_admin() or id=auth.uid() or team_id=public.op2000_my_team());

-- Profiles may update their own non-privileged fields only via separate column controls/server functions.
drop policy if exists op2000_profiles_admin_all on public.profiles;
create policy op2000_profiles_admin_all on public.profiles for all to authenticated
using (public.op2000_is_admin()) with check (public.op2000_is_admin());

-- Team-owned operational tables.
do $$
declare t text;
begin
 foreach t in array array['outreach_locations','outreach_activities','memberships','follow_ups','contacts','weekly_plans'] loop
   execute format('drop policy if exists op2000_%I_team_access on public.%I',t,t);
   execute format('create policy op2000_%I_team_access on public.%I for all to authenticated using (public.op2000_is_admin() or team_id=public.op2000_my_team()) with check (public.op2000_is_admin() or team_id=public.op2000_my_team())',t,t);
 end loop;
end $$;

drop policy if exists op2000_weekly_items_team_access on public.weekly_plan_items;
create policy op2000_weekly_items_team_access on public.weekly_plan_items for all to authenticated
using (public.op2000_is_admin() or team_id=public.op2000_my_team())
with check (public.op2000_is_admin() or team_id=public.op2000_my_team());

-- Payments are visible to admins and to the team that owns the linked membership.
drop policy if exists op2000_payments_access on public.payments;
create policy op2000_payments_access on public.payments for all to authenticated
using (public.op2000_is_admin() or exists(select 1 from public.memberships m where m.id=membership_id and m.team_id=public.op2000_my_team()))
with check (public.op2000_is_admin() or exists(select 1 from public.memberships m where m.id=membership_id and m.team_id=public.op2000_my_team()));

drop policy if exists op2000_logs_read on public.activity_logs;
create policy op2000_logs_read on public.activity_logs for select to authenticated
using (public.op2000_is_admin() or user_id=auth.uid());
drop policy if exists op2000_logs_insert on public.activity_logs;
create policy op2000_logs_insert on public.activity_logs for insert to authenticated
with check (user_id=auth.uid() or public.op2000_is_admin());

-- Seed the four team labels only if no teams exist. Review/update zones after running.
insert into public.teams(name,zone)
select v.name,v.zone from (values
 ('Team A','Shiashie / Lagos Ave'),
 ('Team B','Boundary Rd / Zaire Ave / Mensah Wood Ave'),
 ('Team C','A&C / Garden Rd / Jungle Ave'),
 ('Team D','Legon side / Adjiringanor / Trasacco')
) as v(name,zone)
where not exists(select 1 from public.teams);

-- NOTE: user creation must be done by a trusted Edge Function using the service role key.
-- Never expose the service role key in config.js or browser JavaScript.
