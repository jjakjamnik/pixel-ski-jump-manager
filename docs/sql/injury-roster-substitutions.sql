-- Temporary bot replacements for injured competitors.
-- The 72 regular bots remain the original roster pool; 72 additional bots form the reserve pool.
-- The roster slot remains stable during an injury, so qualification/competition start lists stay at 72.
-- When the injury schedule becomes recovered, the exact original player/bot identity is restored.

alter table public.competition_bots
  add column if not exists is_reserve boolean not null default false;
alter table public.competition_bots
  drop constraint if exists competition_bots_slot_number_check;
alter table public.competition_bots
  add constraint competition_bots_slot_number_check check (slot_number between 1 and 144);

insert into public.competition_bots (
  slot_number,first_name,last_name,nationality,age,
  skill_technique,skill_takeoff,skill_landing,skill_condition,
  form_level,morale,is_core_character,is_active,replaced_by_user_id,
  training_technique_step,training_takeoff_step,training_landing_step,training_condition_step,
  injury_type,injury_return_season,injury_return_week,is_reserve
)
select 72+g.i,
  (array['Milan','Pavel','Niklas','Henrik','Mads','Kasper','Arvid','Isak','Elias','Ville','Lauri','Rasmus','Sota','Koki','Takumi','Yuma','Marek','Ondřej','Filippo','Enzo','Theo','Julien','Marc','Adrian'])[((g.i-1)%24)+1],
  (array['Lindholm','Petrov','Nakamoto'])[((g.i-1)/24)+1],
  nationality_pool.nationality,18+floor(random()*16)::smallint,
  greatest(0,least(20,base.skill_technique+(random()*1.5-0.75)))::numeric(5,2),
  greatest(0,least(20,base.skill_takeoff+(random()*1.5-0.75)))::numeric(5,2),
  greatest(0,least(20,base.skill_landing+(random()*1.5-0.75)))::numeric(5,2),
  greatest(0,least(20,base.skill_condition+(random()*1.5-0.75)))::numeric(5,2),
  'medium',5.00,false,true,null,0,0,0,0,null,null,null,true
from generate_series(1,72) g(i)
cross join lateral (
  select b.skill_technique,b.skill_takeoff,b.skill_landing,b.skill_condition
  from public.competition_bots b where b.is_reserve=false order by random() limit 1
) base
cross join lateral (
  select b.nationality from public.competition_bots b where b.is_reserve=false order by random() limit 1
) nationality_pool
where not exists(select 1 from public.competition_bots x where x.slot_number=72+g.i);

create table if not exists public.competition_roster_substitutions (
  id bigint generated always as identity primary key,
  injury_schedule_id bigint not null unique references public.competition_injury_schedule(id) on delete cascade,
  roster_entry_id bigint not null references public.competition_roster(id) on delete cascade,
  season_id uuid not null references public.competition_seasons(id) on delete cascade,
  injured_player_id bigint references public.players(id) on delete cascade,
  injured_bot_id bigint references public.competition_bots(id) on delete cascade,
  replacement_bot_id bigint not null references public.competition_bots(id) on delete restrict,
  status text not null default 'active' check(status in ('active','restored')),
  replaced_at timestamptz not null default now(),
  restored_at timestamptz,
  check((injured_player_id is not null)::integer+(injured_bot_id is not null)::integer=1),
  check((status='active' and restored_at is null) or (status='restored' and restored_at is not null))
);
create unique index if not exists competition_roster_substitutions_active_roster_uidx
  on public.competition_roster_substitutions(roster_entry_id) where status='active';
create unique index if not exists competition_roster_substitutions_active_reserve_uidx
  on public.competition_roster_substitutions(replacement_bot_id) where status='active';
alter table public.competition_roster_substitutions enable row level security;
revoke all on public.competition_roster_substitutions from public,anon,authenticated;

create or replace function public.assign_injury_replacement(p_injury_schedule_id bigint)
returns boolean language plpgsql security definer set search_path=''
as $function$
declare
  v_injury public.competition_injury_schedule%rowtype;
  v_roster public.competition_roster%rowtype;
  v_season_id uuid;
  v_reserve_bot_id bigint;
begin
  select * into v_injury from public.competition_injury_schedule
  where id=p_injury_schedule_id for update;
  if not found or v_injury.status<>'active' then return false; end if;
  if exists(select 1 from public.competition_roster_substitutions s
    where s.injury_schedule_id=v_injury.id and s.status='active') then return true; end if;

  select r.* into v_roster
  from public.competition_roster r
  join public.competition_seasons s on s.id=r.season_id
  where s.season_number=v_injury.season_number
    and ((v_injury.player_id is not null and r.player_id=v_injury.player_id)
      or (v_injury.bot_id is not null and r.bot_id=v_injury.bot_id))
  order by r.id limit 1 for update of r;
  if not found then return false; end if;
  v_season_id:=v_roster.season_id;

  select b.id into v_reserve_bot_id
  from public.competition_bots b
  where b.is_reserve=true and b.is_active=true and b.injury_type is null
    and not exists(
      select 1 from public.competition_roster r
      join public.competition_seasons s on s.id=r.season_id
      where r.bot_id=b.id and s.status in ('setup','running')
    )
    and not exists(
      select 1 from public.competition_roster r
      join public.competition_seasons s on s.id=r.season_id
      where r.replaced_bot_id=b.id and s.status in ('setup','running')
    )
    and not exists(select 1 from public.competition_roster_substitutions sub
      where sub.replacement_bot_id=b.id and sub.status='active')
  order by random() limit 1 for update of b skip locked;
  if v_reserve_bot_id is null then raise exception 'Brak zdrowego bota rezerwowego dla kontuzjowanego zawodnika (uraz %).',v_injury.id; end if;

  insert into public.competition_roster_substitutions(
    injury_schedule_id,roster_entry_id,season_id,injured_player_id,injured_bot_id,replacement_bot_id
  ) values(v_injury.id,v_roster.id,v_season_id,v_injury.player_id,v_injury.bot_id,v_reserve_bot_id);

  update public.competition_roster
  set bot_id=v_reserve_bot_id,player_id=null,updated_at=now()
  where id=v_roster.id;
  return true;
end;
$function$;

create or replace function public.restore_injury_replacement(p_injury_schedule_id bigint)
returns boolean language plpgsql security definer set search_path=''
as $function$
declare
  v_substitution public.competition_roster_substitutions%rowtype;
begin
  select * into v_substitution from public.competition_roster_substitutions
  where injury_schedule_id=p_injury_schedule_id and status='active' for update;
  if not found then return false; end if;

  update public.competition_roster
  set bot_id=v_substitution.injured_bot_id,player_id=v_substitution.injured_player_id,updated_at=now()
  where id=v_substitution.roster_entry_id
    and bot_id=v_substitution.replacement_bot_id and player_id is null;
  if not found then raise exception 'Nie można przywrócić zawodnika: slot rosteru został zmieniony w trakcie zastępstwa (uraz %).',p_injury_schedule_id; end if;

  update public.competition_roster_substitutions
  set status='restored',restored_at=clock_timestamp()
  where id=v_substitution.id;
  return true;
end;
$function$;

create or replace function public.handle_injury_roster_substitution()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
  if old.status is distinct from new.status and new.status='active' then
    perform public.assign_injury_replacement(new.id);
  elsif old.status is distinct from new.status and new.status='recovered' then
    perform public.restore_injury_replacement(new.id);
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_injury_roster_substitution on public.competition_injury_schedule;
create trigger trg_injury_roster_substitution after update of status
on public.competition_injury_schedule for each row
execute function public.handle_injury_roster_substitution();

-- Do not allow a new human player to take a roster slot currently occupied by an injury substitute.
create or replace function public.assign_new_player_to_bot_slot()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
  v_season_id uuid;
  v_roster_id bigint;
begin
  select s.id into v_season_id from public.competition_seasons s
  where s.status in ('setup','running')
  order by s.season_number desc limit 1 for update;
  if v_season_id is null then return new; end if;

  select r.id into v_roster_id from public.competition_roster r
  where r.season_id=v_season_id and r.bot_id is not null and r.player_id is null
    and not exists(select 1 from public.competition_roster_substitutions sub
      where sub.roster_entry_id=r.id and sub.status='active')
  order by random() limit 1 for update of r skip locked;
  if v_roster_id is null then return new; end if;

  update public.competition_roster
  set replaced_bot_id=bot_id,bot_id=null,player_id=new.id,updated_at=now()
  where id=v_roster_id;
  return new;
end;
$function$;

revoke all on function public.assign_injury_replacement(bigint) from public,anon,authenticated,service_role;
revoke all on function public.restore_injury_replacement(bigint) from public,anon,authenticated,service_role;
revoke all on function public.handle_injury_roster_substitution() from public,anon,authenticated,service_role;
revoke all on function public.assign_new_player_to_bot_slot() from public,anon,authenticated,service_role;

-- Attach reserves to all injuries activated before this feature was deployed.
do $function$
declare v_injury record; v_count integer:=0;
begin
  for v_injury in select id from public.competition_injury_schedule where status='active' order by season_number,week_number,id loop
    if public.assign_injury_replacement(v_injury.id) then v_count:=v_count+1; end if;
  end loop;
  raise notice 'Applied % existing injury substitutions.',v_count;
end;
$function$;
