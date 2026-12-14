-- HISTORYCZNE / SUPERSEDED: używaj docs/sql/season-engine-automation-and-potential.sql.
-- Ten plik zawiera pośredni wariant 15-week, ale nie tworzy automatycznie kolejnego sezonu; nie uruchamiaj go samodzielnie.

-- Season format: 15 competition weekends, then a 14-day off-season.
-- The age update runs only after the off-season has elapsed.

alter table public.competition_season_transitions
  add column if not exists age_updated_at timestamptz;

create or replace function public.process_competition_season_end(p_season_id uuid)
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare
  v_season public.competition_seasons%rowtype;
  v_event_count integer;
  v_transition_id bigint;
  v_completed_at timestamptz := clock_timestamp();
begin
  select * into v_season from public.competition_seasons
  where id=p_season_id for update;
  if not found or v_season.status<>'running' then return false; end if;

  select count(*) into v_event_count from public.competition_events
  where season_id=p_season_id;
  if v_event_count<>45 or exists (
    select 1 from public.competition_events
    where season_id=p_season_id and status<>'completed'
  ) then return false; end if;

  insert into public.competition_season_transitions
    (season_id,season_number,completed_at,offseason_ends_at)
  values (p_season_id,v_season.season_number,v_completed_at,v_completed_at+interval '14 days')
  on conflict (season_id) do nothing returning id into v_transition_id;
  if v_transition_id is null then return false; end if;

  update public.competition_seasons set status='completed',updated_at=v_completed_at
  where id=p_season_id;
  return true;
end;
$function$;

revoke all on function public.process_competition_season_end(uuid) from public,anon,authenticated;
grant execute on function public.process_competition_season_end(uuid) to service_role;

create or replace function public.process_due_competition_offseasons(p_now timestamptz default null)
returns integer language plpgsql security definer set search_path = ''
as $function$
declare
  v_transition record;
  v_processed integer:=0;
  v_now timestamptz:=coalesce(p_now,clock_timestamp());
begin
  for v_transition in
    select t.id from public.competition_season_transitions t
    where t.age_updated_at is null and t.offseason_ends_at<=v_now
    order by t.offseason_ends_at for update skip locked
  loop
    update public.players set age=age+1,updated_at=v_now;
    update public.competition_bots set age=age+1,updated_at=v_now;
    update public.competition_season_transitions set age_updated_at=v_now
    where id=v_transition.id and age_updated_at is null;
    if found then v_processed:=v_processed+1; end if;
  end loop;
  return v_processed;
end;
$function$;

revoke all on function public.process_due_competition_offseasons(timestamptz)
  from public,anon,authenticated;
grant execute on function public.process_due_competition_offseasons(timestamptz)
  to service_role;

-- Cron invokes the function every minute; age advances as soon as the 14-day break has elapsed.
do $schedule$
begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.unschedule(jobid) from cron.job
    where jobname='pixel-ski-offseason-age-update';
    perform cron.schedule(
      'pixel-ski-offseason-age-update','* * * * *',
      'select public.process_due_competition_offseasons();'
    );
  end if;
end;
$schedule$;

-- First season calendar update. Only unstarted season 1 is modified.
update public.competition_seasons
set starts_on='2026-12-18',ends_on='2027-03-28',updated_at=now()
where season_number=1 and status='setup';

update public.competition_events
set scheduled_at=(
  (date '2026-12-18'+((week_number-1)*7)+
   case event_type when 'qualification' then 0 when 'saturday' then 1 when 'sunday' then 2 end
  )::timestamp+time '16:00'
) at time zone 'Europe/Warsaw',
updated_at=now()
where season_id=(select id from public.competition_seasons where season_number=1 and status='setup')
and week_number<=15 and status='scheduled';

delete from public.competition_events
where season_id=(select id from public.competition_seasons where season_number=1 and status='setup')
and week_number>15 and status='scheduled';

with venues(week_number,city,hill_name,k_point,host_country) as (
 values
 (1,'Liberec','Ještěd',120,'Czechy'),
 (2,'Zakopane','Wielka Krokiew',120,'Polska'),
 (3,'Oberstdorf','Schattenbergschanze',120,'Niemcy'),
 (4,'Garmisch-Partenkirchen','Große Olympiaschanze',120,'Niemcy'),
 (5,'Innsbruck','Bergiselschanze',120,'Austria'),
 (6,'Bischofshofen','Paul-Ausserleitner-Schanze',120,'Austria'),
 (7,'Courchevel','Tremplin du Praz',120,'Francja'),
 (8,'Sapporo','Ōkurayama',120,'Japonia'),
 (9,'Hakuba','Hakuba Ski Jumping Stadium',90,'Japonia'),
 (10,'Predazzo','Trampolino Dal Ben',120,'Włochy'),
 (11,'Nizhny Tagil','Aist Ski Jumping Complex',120,'Rosja'),
 (12,'Salt Lake City','Utah Olympic Park',120,'USA'),
 (13,'Oslo','Holmenkollbakken',120,'Norwegia'),
 (14,'Vikersund','Vikersundbakken',200,'Norwegia'),
 (15,'Planica','Letalnica bratov Gorišek',185,'Słowenia')
)
update public.competition_events e
set city=v.city,hill_name=v.hill_name,k_point=v.k_point,host_country=v.host_country,updated_at=now()
from venues v
where e.season_id=(select id from public.competition_seasons where season_number=1 and status='setup')
and e.week_number=v.week_number and e.status='scheduled';
