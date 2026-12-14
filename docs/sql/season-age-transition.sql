-- HISTORYCZNE / SUPERSEDED: używaj docs/sql/season-engine-automation-and-potential.sql.
-- Ten plik dokumentuje wcześniejszy wariant 20-week / 60-event season i nie powinien być uruchamiany samodzielnie.


create table if not exists public.competition_season_transitions (
  id bigint generated always as identity primary key,
  season_id uuid not null unique references public.competition_seasons(id) on delete restrict,
  season_number integer not null,
  completed_at timestamptz not null default clock_timestamp(),
  offseason_ends_at timestamptz not null,
  player_ages_advanced integer not null default 0,
  bot_ages_advanced integer not null default 0,
  created_at timestamptz not null default now(),
  constraint competition_season_transitions_offseason_check
    check (offseason_ends_at >= completed_at + interval '14 days')
);

alter table public.competition_season_transitions enable row level security;
revoke all on public.competition_season_transitions from public, anon, authenticated;

-- Careers continue beyond the initial bot-generation age range.
alter table public.competition_bots
  drop constraint if exists competition_bots_age_check;
alter table public.competition_bots
  add constraint competition_bots_age_check check (age >= 16);

create or replace function public.process_competition_season_end(p_season_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_season public.competition_seasons%rowtype;
  v_event_count integer;
  v_player_count integer;
  v_bot_count integer;
  v_transition_id bigint;
  v_completed_at timestamptz := clock_timestamp();
begin
  select * into v_season
  from public.competition_seasons
  where id = p_season_id
  for update;

  if not found or v_season.status <> 'running' then
    return false;
  end if;

  select count(*) into v_event_count
  from public.competition_events
  where season_id = p_season_id;

  if v_event_count <> 60 or exists (
    select 1 from public.competition_events
    where season_id = p_season_id and status <> 'completed'
  ) then
    return false;
  end if;

  insert into public.competition_season_transitions (
    season_id, season_number, completed_at, offseason_ends_at
  )
  values (
    p_season_id, v_season.season_number, v_completed_at,
    v_completed_at + interval '14 days'
  )
  on conflict (season_id) do nothing
  returning id into v_transition_id;

  if v_transition_id is null then
    return false;
  end if;

  update public.players
  set age = age + 1, updated_at = v_completed_at;
  get diagnostics v_player_count = row_count;

  update public.competition_bots
  set age = age + 1, updated_at = v_completed_at;
  get diagnostics v_bot_count = row_count;

  update public.competition_seasons
  set status = 'completed', updated_at = v_completed_at
  where id = p_season_id;

  update public.competition_season_transitions
  set player_ages_advanced = v_player_count,
      bot_ages_advanced = v_bot_count
  where id = v_transition_id;

  return true;
end;
$function$;

revoke all on function public.process_competition_season_end(uuid)
  from public, anon, authenticated;
grant execute on function public.process_competition_season_end(uuid)
  to service_role;

create or replace function public.handle_competition_season_end()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if old.status is distinct from new.status and new.status = 'completed' then
    perform public.process_competition_season_end(new.season_id);
  end if;
  return new;
end;
$function$;

revoke all on function public.handle_competition_season_end()
  from public, anon, authenticated, service_role;

drop trigger if exists trg_competition_season_end on public.competition_events;
create trigger trg_competition_season_end
after update of status on public.competition_events
for each row
execute function public.handle_competition_season_end();
