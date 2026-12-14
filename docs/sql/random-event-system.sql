-- Random non-injury events: trainer argument and lost equipment.
-- Trainer argument: one random event per two-season cycle, morale -1.50 and form -1.50.
-- Lost equipment: one random event per three-season cycle, form -1.00 only.

create table if not exists public.competition_random_event_plans (
  id bigint generated always as identity primary key,
  player_id bigint references public.players(id) on delete cascade,
  bot_id bigint references public.competition_bots(id) on delete cascade,
  next_trainer_cycle_start_season integer not null check(next_trainer_cycle_start_season>=1),
  next_lost_equipment_cycle_start_season integer not null check(next_lost_equipment_cycle_start_season>=1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check((player_id is not null)::integer+(bot_id is not null)::integer=1)
);
create unique index if not exists competition_random_event_plans_player_uidx
  on public.competition_random_event_plans(player_id) where player_id is not null;
create unique index if not exists competition_random_event_plans_bot_uidx
  on public.competition_random_event_plans(bot_id) where bot_id is not null;

create table if not exists public.competition_random_event_schedule (
  id bigint generated always as identity primary key,
  plan_id bigint not null references public.competition_random_event_plans(id) on delete cascade,
  player_id bigint references public.players(id) on delete cascade,
  bot_id bigint references public.competition_bots(id) on delete cascade,
  event_type text not null check(event_type in ('trainer_argument','lost_equipment')),
  cycle_start_season integer not null check(cycle_start_season>=1),
  season_number integer not null check(season_number>=1),
  week_number smallint not null check(week_number between 1 and 20),
  morale_change numeric(4,2) not null default 0,
  form_change numeric(4,2) not null,
  status text not null default 'scheduled' check(status in ('scheduled','applied')),
  morale_before numeric(3,2),
  morale_after numeric(3,2),
  form_before text,
  form_after text,
  scheduled_at timestamptz not null default now(),
  applied_at timestamptz,
  check((player_id is not null)::integer+(bot_id is not null)::integer=1),
  unique(plan_id,event_type,cycle_start_season)
);
create index if not exists competition_random_event_schedule_due_idx
  on public.competition_random_event_schedule(status,season_number,week_number);

alter table public.competition_random_event_plans enable row level security;
alter table public.competition_random_event_schedule enable row level security;
revoke all on public.competition_random_event_plans from public,anon,authenticated;
revoke all on public.competition_random_event_schedule from public,anon,authenticated;

CREATE OR REPLACE FUNCTION public.ensure_competition_random_event_schedule(p_season_number integer, p_week_number smallint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_participant record;
  v_plan public.competition_random_event_plans%rowtype;
  v_cycle_start integer;
  v_cycle_end integer;
  v_start_abs integer;
  v_end_abs integer;
  v_candidate_abs integer;
  v_candidate_season integer;
  v_candidate_week smallint;
  v_scheduled integer:=0;
begin
  if p_season_number is null or p_season_number<1 or p_week_number not between 1 and 20 then
    raise exception 'Nieprawidłowy sezon lub tydzień dla zdarzeń losowych.';
  end if;

  for v_participant in
    select distinct r.player_id,r.bot_id
    from public.competition_roster r
    join public.competition_seasons s on s.id=r.season_id
    where s.season_number=p_season_number
  loop
    insert into public.competition_random_event_plans
      (player_id,bot_id,next_trainer_cycle_start_season,next_lost_equipment_cycle_start_season)
    values(v_participant.player_id,v_participant.bot_id,p_season_number,p_season_number)
    on conflict do nothing;

    select * into v_plan
    from public.competition_random_event_plans p
    where (v_participant.player_id is not null and p.player_id=v_participant.player_id)
       or (v_participant.bot_id is not null and p.bot_id=v_participant.bot_id)
    for update;

    if not found then continue; end if;

    if v_plan.next_trainer_cycle_start_season<=p_season_number then
      v_cycle_start:=greatest(v_plan.next_trainer_cycle_start_season,p_season_number);
      v_cycle_end:=v_cycle_start+1;
      v_start_abs:=greatest((p_season_number-1)*20+p_week_number,(v_cycle_start-1)*20+1);
      v_end_abs:=v_cycle_end*20;
      if v_start_abs<=v_end_abs then
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
        v_candidate_season:=((v_candidate_abs-1)/20)+1;
        v_candidate_week:=mod(v_candidate_abs-1,20)::smallint+1;
        insert into public.competition_random_event_schedule
          (plan_id,player_id,bot_id,event_type,cycle_start_season,season_number,week_number,morale_change,form_change)
        values(v_plan.id,v_plan.player_id,v_plan.bot_id,'trainer_argument',v_cycle_start,
          v_candidate_season,v_candidate_week,-1.50,-1.50)
        on conflict(plan_id,event_type,cycle_start_season) do nothing;
        update public.competition_random_event_plans
        set next_trainer_cycle_start_season=v_cycle_start+2,updated_at=now()
        where id=v_plan.id;
        v_scheduled:=v_scheduled+1;
      end if;
    end if;

    if v_plan.next_lost_equipment_cycle_start_season<=p_season_number then
      v_cycle_start:=greatest(v_plan.next_lost_equipment_cycle_start_season,p_season_number);
      v_cycle_end:=v_cycle_start+2;
      v_start_abs:=greatest((p_season_number-1)*20+p_week_number,(v_cycle_start-1)*20+1);
      v_end_abs:=v_cycle_end*20;
      if v_start_abs<=v_end_abs then
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
        v_candidate_season:=((v_candidate_abs-1)/20)+1;
        v_candidate_week:=mod(v_candidate_abs-1,20)::smallint+1;
        insert into public.competition_random_event_schedule
          (plan_id,player_id,bot_id,event_type,cycle_start_season,season_number,week_number,morale_change,form_change)
        values(v_plan.id,v_plan.player_id,v_plan.bot_id,'lost_equipment',v_cycle_start,
          v_candidate_season,v_candidate_week,0,-1.00)
        on conflict(plan_id,event_type,cycle_start_season) do nothing;
        update public.competition_random_event_plans
        set next_lost_equipment_cycle_start_season=v_cycle_start+3,updated_at=now()
        where id=v_plan.id;
        v_scheduled:=v_scheduled+1;
      end if;
    end if;
  end loop;

  return v_scheduled;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_weekly_random_events(p_current_date date DEFAULT ((now() AT TIME ZONE 'Europe/Warsaw'::text))::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_season_number integer;
  v_week_number smallint;
  v_current_abs integer;
  v_event record;
  v_morale numeric(3,2);
  v_morale_after numeric(3,2);
  v_form text;
  v_form_after text;
  v_form_steps integer;
  v_scheduled integer:=0;
  v_applied integer:=0;
begin
  if p_current_date is null then raise exception 'Data aktualizacji jest wymagana.'; end if;
  if extract(isodow from p_current_date)<>1 then
    return jsonb_build_object('status','not_weekly_update','date',p_current_date);
  end if;

  select s.season_number,e.week_number
  into v_season_number,v_week_number
  from public.competition_events e
  join public.competition_seasons s on s.id=e.season_id
  where s.status in ('setup','running')
    and e.event_type='qualification'
    and e.status='scheduled'
    and (e.scheduled_at at time zone 'Europe/Warsaw')::date>=p_current_date
  order by e.scheduled_at,e.week_number
  limit 1;

  if v_season_number is null then
    return jsonb_build_object('status','no_upcoming_week','date',p_current_date);
  end if;

  v_current_abs:=(v_season_number-1)*20+v_week_number;
  v_scheduled:=public.ensure_competition_random_event_schedule(v_season_number,v_week_number);

  for v_event in
    select s.*
    from public.competition_random_event_schedule s
    where s.status='scheduled'
      and (s.season_number-1)*20+s.week_number<=v_current_abs
    order by s.season_number,s.week_number,s.id
    for update
  loop
    if v_event.player_id is not null then
      select morale,form_level into v_morale,v_form
      from public.players where id=v_event.player_id for update;
    else
      select morale,form_level into v_morale,v_form
      from public.competition_bots where id=v_event.bot_id for update;
    end if;
    if not found then continue; end if;

    v_morale_after:=greatest(1.00,least(7.00,v_morale+v_event.morale_change));
    v_form_steps:=greatest(0,ceil(abs(v_event.form_change))::integer);
    v_form_after:=case
      when v_form_steps=0 then v_form
      when v_form='low' then 'low'
      when v_form='medium' then 'low'
      when v_form='high' and v_form_steps=1 then 'medium'
      else 'low'
    end;

    if v_event.player_id is not null then
      update public.players
      set morale=v_morale_after,form_level=v_form_after,updated_at=now()
      where id=v_event.player_id;
    else
      update public.competition_bots
      set morale=v_morale_after,form_level=v_form_after,updated_at=now()
      where id=v_event.bot_id;
    end if;

    update public.competition_random_event_schedule
    set status='applied',morale_before=v_morale,morale_after=v_morale_after,
        form_before=v_form,form_after=v_form_after,applied_at=clock_timestamp()
    where id=v_event.id;

    v_applied:=v_applied+1;
  end loop;

  return jsonb_build_object('status','processed','date',p_current_date,
    'season_number',v_season_number,'week_number',v_week_number,
    'new_schedule_entries',v_scheduled,'events_applied',v_applied);
end;
$function$;

revoke all on function public.ensure_competition_random_event_schedule(integer,smallint) from public,anon,authenticated,service_role;
revoke all on function public.process_weekly_random_events(date) from public,anon,authenticated;
grant execute on function public.process_weekly_random_events(date) to service_role;

do $$
begin
  if not exists(select 1 from cron.job where jobname='pixel-ski-weekly-random-events') then
    perform cron.schedule('pixel-ski-weekly-random-events','* * * * *',$cron$
      select public.process_weekly_random_events((now() at time zone 'Europe/Warsaw')::date)
      where extract(isodow from now() at time zone 'Europe/Warsaw')=1;
    $cron$);
  end if;
end $$;
