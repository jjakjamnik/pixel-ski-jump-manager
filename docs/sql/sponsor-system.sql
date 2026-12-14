-- Pixel Ski Jump Manager — random sponsor event
-- One random sponsor event per player in each two-season cycle.
-- The event pays $25,000 and adds +2.00 morale, clamped to the 1–7 range.

create table if not exists public.sponsors (
  id bigint generated always as identity primary key,
  name text not null unique,
  created_at timestamptz not null default now()
);

insert into public.sponsors(name) values
  ('Polar Peak'),('Snowforge'),('Northwind Energy'),('Alpine Edge'),('Frostline'),
  ('Summit Fuel'),('IceTrack'),('Nordic Pulse'),('Glacier Works'),('AeroNord'),
  ('WinterCore'),('PeakMotion'),('Blue Summit'),('SnowPulse'),('FrostPeak')
on conflict(name) do nothing;

alter table public.players
  add column if not exists active_sponsor_id bigint
    references public.sponsors(id) on delete set null;

create table if not exists public.player_sponsor_events (
  id bigint generated always as identity primary key,
  player_id bigint not null references public.players(id) on delete cascade,
  sponsor_id bigint not null references public.sponsors(id) on delete restrict,
  cycle_number integer not null check(cycle_number>=1),
  season_number integer not null check(season_number>=1),
  week_number smallint not null check(week_number between 1 and 20),
  payout bigint not null default 25000 check(payout=25000),
  morale_change numeric(3,2) not null default 2.00 check(morale_change=2.00),
  status text not null default 'scheduled' check(status in ('scheduled','paid')),
  created_at timestamptz not null default now(),
  applied_at timestamptz,
  unique(player_id,cycle_number)
);

alter table public.sponsors enable row level security;
alter table public.player_sponsor_events enable row level security;

drop policy if exists "Sponsors are publicly readable" on public.sponsors;
create policy "Sponsors are publicly readable" on public.sponsors
for select to anon,authenticated using (true);

drop policy if exists "Players can read their own sponsor history" on public.player_sponsor_events;
create policy "Players can read their own sponsor history" on public.player_sponsor_events
for select to authenticated using (
  exists (select 1 from public.players p
    where p.id=player_sponsor_events.player_id and p.user_id=auth.uid())
);

grant select on public.sponsors to anon,authenticated;
grant select on public.player_sponsor_events to authenticated;

create or replace function public.ensure_player_sponsor_schedule(
  p_player_id bigint,p_current_season integer,p_current_week smallint
)
returns bigint language plpgsql security definer set search_path=''
as $function$
declare
  v_cycle integer;
  v_cycle_end integer;
  v_remaining_current integer;
  v_remaining_total integer;
  v_offset integer;
  v_event_season integer;
  v_event_week smallint;
  v_sponsor_id bigint;
  v_event_id bigint;
begin
  if p_player_id is null or p_current_season is null
     or p_current_season<1 or p_current_week not between 1 and 20 then
    raise exception 'Nieprawidłowe dane harmonogramu sponsora.';
  end if;
  v_cycle:=floor((p_current_season-1)/2.0)::integer+1;
  v_cycle_end:=v_cycle*2;
  select id into v_event_id from public.player_sponsor_events
  where player_id=p_player_id and cycle_number=v_cycle;
  if v_event_id is not null then return v_event_id; end if;

  v_remaining_current:=21-p_current_week;
  v_remaining_total:=(v_cycle_end-p_current_season)*20+v_remaining_current;
  if v_remaining_total<1 then raise exception 'Brak dostępnych tygodni w bieżącym cyklu sponsorskim.'; end if;
  v_offset:=floor(random()*v_remaining_total)::integer;
  if v_offset<v_remaining_current then
    v_event_season:=p_current_season;
    v_event_week:=(p_current_week+v_offset)::smallint;
  else
    v_offset:=v_offset-v_remaining_current;
    v_event_season:=p_current_season+1+floor(v_offset/20.0)::integer;
    v_event_week:=(mod(v_offset,20)+1)::smallint;
  end if;

  select id into v_sponsor_id from public.sponsors order by random() limit 1;
  if v_sponsor_id is null then raise exception 'Brak dostępnych sponsorów.'; end if;

  insert into public.player_sponsor_events
    (player_id,sponsor_id,cycle_number,season_number,week_number,payout,morale_change)
  values (p_player_id,v_sponsor_id,v_cycle,v_event_season,v_event_week,25000,2.00)
  on conflict(player_id,cycle_number) do nothing
  returning id into v_event_id;
  if v_event_id is null then
    select id into v_event_id from public.player_sponsor_events
    where player_id=p_player_id and cycle_number=v_cycle;
  end if;
  return v_event_id;
end;
$function$;

create or replace function public.process_weekly_sponsor_events(
  p_current_date date default (now() at time zone 'Europe/Warsaw')::date
)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_season_id uuid;
  v_season_number integer;
  v_week_number smallint;
  v_player record;
  v_event record;
  v_scheduled integer:=0;
  v_paid integer:=0;
  v_total_paid bigint:=0;
begin
  if extract(isodow from p_current_date)<>1 then
    return jsonb_build_object('status','not_weekly_update','date',p_current_date);
  end if;
  select s.id,s.season_number into v_season_id,v_season_number
  from public.competition_seasons s
  where s.status in ('setup','running')
  order by s.season_number desc limit 1;
  if v_season_id is null then
    return jsonb_build_object('status','no_active_season','date',p_current_date);
  end if;

  select e.week_number into v_week_number
  from public.competition_events e
  where e.season_id=v_season_id and e.event_type='qualification'
    and e.status='scheduled'
    and (e.scheduled_at at time zone 'Europe/Warsaw')::date>=p_current_date
  order by e.scheduled_at limit 1;
  if v_week_number is null then
    return jsonb_build_object('status','no_upcoming_week','date',p_current_date);
  end if;

  for v_player in select p.id from public.players p order by p.id loop
    if public.ensure_player_sponsor_schedule(v_player.id,v_season_number,v_week_number) is not null then
      v_scheduled:=v_scheduled+1;
    end if;
  end loop;

  for v_event in
    update public.player_sponsor_events pse
    set status='paid',applied_at=clock_timestamp()
    where pse.status='scheduled'
      and pse.season_number=v_season_number and pse.week_number=v_week_number
    returning pse.player_id,pse.sponsor_id,pse.payout,pse.morale_change
  loop
    update public.players p
    set balance=p.balance+v_event.payout,
        morale=least(7.00,greatest(1.00,p.morale+v_event.morale_change)),
        active_sponsor_id=v_event.sponsor_id,updated_at=now()
    where p.id=v_event.player_id;
    v_paid:=v_paid+1;
    v_total_paid:=v_total_paid+v_event.payout;
  end loop;

  return jsonb_build_object('status','processed','date',p_current_date,
    'season_number',v_season_number,'week_number',v_week_number,
    'players_scheduled',v_scheduled,'sponsors_paid',v_paid,'total_paid',v_total_paid);
end;
$function$;

revoke all on function public.ensure_player_sponsor_schedule(bigint,integer,smallint) from public,anon,authenticated,service_role;
revoke all on function public.process_weekly_sponsor_events(date) from public,anon,authenticated;
grant execute on function public.process_weekly_sponsor_events(date) to service_role;

do $$
begin
  if not exists(select 1 from cron.job where jobname='pixel-ski-weekly-sponsors') then
    perform cron.schedule('pixel-ski-weekly-sponsors','* * * * *',$cron$
      select public.process_weekly_sponsor_events((now() at time zone 'Europe/Warsaw')::date)
      where extract(isodow from now() at time zone 'Europe/Warsaw')=1;
    $cron$);
  end if;
end $$;
