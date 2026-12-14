-- Pixel Ski Jump Manager: season engine, 15-week seasons, automatic age progression,
-- injury/random-event scheduling, weighted performance potential and public calendar pages.
-- Apply after season-1-calendar-2026-12-18.sql. One-time migration; it rebuilds future schedules.

begin;

alter table public.competition_season_transitions
  add column if not exists age_updated_at timestamptz,
  add column if not exists player_ages_advanced integer not null default 0,
  add column if not exists bot_ages_advanced integer not null default 0;

alter table public.competition_jump_results
  add column if not exists event_total_points numeric(8,1);

alter table public.competition_bots
  add column if not exists gear_helmet_level smallint not null default 0,
  add column if not exists gear_goggles_level smallint not null default 0,
  add column if not exists gear_suit_level smallint not null default 0,
  add column if not exists gear_pants_level smallint not null default 0,
  add column if not exists gear_skis_level smallint not null default 0;

do $gear_check$
begin
  if not exists(select 1 from pg_constraint where conname='competition_bots_gear_levels_check') then
    alter table public.competition_bots add constraint competition_bots_gear_levels_check
      check (gear_helmet_level between 0 and 4 and gear_goggles_level between 0 and 4
        and gear_suit_level between 0 and 4 and gear_pants_level between 0 and 4
        and gear_skis_level between 0 and 4);
  end if;
end;
$gear_check$;

-- Rebuild future random schedules; preserve already active/recovered injuries and applied random events.
delete from public.competition_injury_schedule where status='scheduled';
update public.competition_injury_plans p
set next_cycle_start_season=1,
    acl_scheduled_occurrences=(
      select count(*)::smallint from public.competition_injury_schedule s
      where s.plan_id=p.id and s.injury_type='acl_tear'
        and s.status in ('active','recovered')
    ),
    updated_at=now();

delete from public.competition_random_event_schedule where status='scheduled';
update public.competition_random_event_plans p
set next_trainer_cycle_start_season=coalesce((
      select max(s.cycle_start_season)+2 from public.competition_random_event_schedule s
      where s.plan_id=p.id and s.event_type='trainer_argument' and s.status='applied'
    ),1),
    next_lost_equipment_cycle_start_season=coalesce((
      select max(s.cycle_start_season)+3 from public.competition_random_event_schedule s
      where s.plan_id=p.id and s.event_type='lost_equipment' and s.status='applied'
    ),1),
    updated_at=now();

delete from public.player_sponsor_events where status='scheduled';

alter table public.competition_events drop constraint if exists competition_events_week_number_check;
alter table public.competition_events add constraint competition_events_week_number_check
  check (week_number between 1 and 15);
alter table public.competition_injury_schedule drop constraint if exists competition_injury_schedule_week_number_check;
alter table public.competition_injury_schedule add constraint competition_injury_schedule_week_number_check
  check (week_number between 1 and 15);
alter table public.competition_injury_schedule drop constraint if exists competition_injury_schedule_check1;
alter table public.competition_injury_schedule add constraint competition_injury_schedule_check1
  check (
    (status='scheduled' and return_season_number is null and return_week_number is null)
    or
    (status in ('active','recovered') and return_season_number is not null
      and return_week_number between 1 and 15)
  );
alter table public.competition_random_event_schedule drop constraint if exists competition_random_event_schedule_week_number_check;
alter table public.competition_random_event_schedule add constraint competition_random_event_schedule_week_number_check
  check (week_number between 1 and 15);

-- Convert the remaining week arithmetic from 20 to 15 weeks per season.
do $replace_week_math$
declare v_def text;
begin
  select pg_get_functiondef('public.process_weekly_injuries(date)'::regprocedure) into v_def;
  v_def:=replace(v_def,'*20','*15');
  v_def:=replace(v_def,'/20','/15');
  v_def:=replace(v_def,',20)',',15)');
  execute v_def;

  select pg_get_functiondef('public.process_weekly_random_events(date)'::regprocedure) into v_def;
  v_def:=replace(v_def,'*20','*15');
  v_def:=replace(v_def,'/20','/15');
  v_def:=replace(v_def,',20)',',15)');
  execute v_def;

  select pg_get_functiondef('public.ensure_competition_random_event_schedule(integer,smallint)'::regprocedure) into v_def;
  v_def:=replace(v_def,'between 1 and 20','between 1 and 15');
  v_def:=replace(v_def,'*20','*15');
  v_def:=replace(v_def,'/20','/15');
  v_def:=replace(v_def,',20)',',15)');
  execute v_def;

  select pg_get_functiondef('public.ensure_player_sponsor_schedule(bigint,integer,smallint)'::regprocedure) into v_def;
  v_def:=replace(v_def,'between 1 and 20','between 1 and 15');
  v_def:=replace(v_def,'21-p_current_week','16-p_current_week');
  v_def:=replace(v_def,'*20','*15');
  v_def:=replace(v_def,'/20.0','/15.0');
  v_def:=replace(v_def,'mod(v_offset,20)','mod(v_offset,15)');
  execute v_def;
end;
$replace_week_math$;

-- assign_new_player_to_bot_slot
CREATE OR REPLACE FUNCTION public.assign_new_player_to_bot_slot()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_season_id uuid;
  v_roster_id bigint;
begin
  select s.id into v_season_id
  from public.competition_seasons s
  where s.status in ('setup','running')
  order by s.season_number desc limit 1
  for update;

  if v_season_id is null then return new; end if;

  select r.id into v_roster_id
  from public.competition_roster r
  join public.competition_bots b on b.id=r.bot_id
  where r.season_id=v_season_id
    and r.bot_id is not null and r.player_id is null
    and b.is_core_character=false
    and b.is_reserve=false
    and not exists(
      select 1 from public.competition_roster_substitutions sub
      where sub.roster_entry_id=r.id and sub.status='active'
    )
  order by random() limit 1
  for update of r skip locked;

  if v_roster_id is null then return new; end if;

  update public.competition_roster
  set replaced_bot_id=bot_id,bot_id=null,player_id=new.id,updated_at=now()
  where id=v_roster_id;
  return new;
end;
$function$
;

-- ensure_competition_injury_schedule
CREATE OR REPLACE FUNCTION public.ensure_competition_injury_schedule(p_season_number integer, p_week_number smallint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_participant record;
  v_plan public.competition_injury_plans%rowtype;
  v_cycle_start integer;
  v_start_abs integer;
  v_end_abs integer;
  v_current_abs integer;
  v_event_type text;
  v_absence smallint;
  v_existing_count integer;
  v_needed integer;
  v_occurrence integer;
  v_candidate_abs integer;
  v_candidate_season integer;
  v_candidate_week smallint;
  v_attempt integer;
  v_acl_total integer;
  v_available boolean;
  v_scheduled integer:=0;
begin
  if p_season_number is null or p_season_number<1 or p_week_number not between 1 and 15 then
    raise exception 'Nieprawidłowy sezon lub tydzień dla harmonogramu kontuzji.';
  end if;

  v_current_abs:=(p_season_number-1)*15+p_week_number;

  for v_participant in
    select distinct r.player_id,r.bot_id
    from public.competition_roster r
    join public.competition_seasons s on s.id=r.season_id
    where s.season_number=p_season_number and (r.player_id is not null or not exists(select 1 from public.competition_bots b where b.id=r.bot_id and b.is_reserve=true))
  loop
    insert into public.competition_injury_plans
      (player_id,bot_id,next_cycle_start_season,acl_target_occurrences)
    values
      (v_participant.player_id,v_participant.bot_id,p_season_number,(1+floor(random()*2))::smallint)
    on conflict do nothing;

    select * into v_plan
    from public.competition_injury_plans p
    where (v_participant.player_id is not null and p.player_id=v_participant.player_id)
       or (v_participant.bot_id is not null and p.bot_id=v_participant.bot_id)
    for update;

    if not found then continue; end if;
    v_cycle_start:=v_plan.next_cycle_start_season;
    if v_cycle_start>p_season_number then continue; end if;
    if p_season_number>v_cycle_start+2 then
      v_cycle_start:=p_season_number;
    end if;

    v_start_abs:=greatest(v_current_abs,(v_cycle_start-1)*15+1);
    v_end_abs:=(v_cycle_start+2)*15;
    if v_start_abs>v_end_abs then
      update public.competition_injury_plans
      set next_cycle_start_season=v_cycle_start+3,updated_at=now()
      where id=v_plan.id;
      continue;
    end if;

    foreach v_event_type in array array['ankle_sprain','quadriceps_strain'] loop
      v_absence:=case v_event_type when 'ankle_sprain' then 1 else 2 end;
      v_existing_count:=(
        select count(*) from public.competition_injury_schedule s
        where s.plan_id=v_plan.id and s.cycle_start_season=v_cycle_start
          and s.injury_type=v_event_type
          and s.status in ('scheduled','active','recovered')
      );
      v_needed:=greatest(0,case v_event_type when 'ankle_sprain' then 2 else 1 end-v_existing_count);

      for v_occurrence in 1..v_needed loop
        v_available:=false;
        for v_attempt in 1..1000 loop
          v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
          select not exists (
            select 1
            from public.competition_injury_schedule s
            where s.status in ('scheduled','active')
              and (
                (v_plan.player_id is not null and s.player_id=v_plan.player_id)
                or (v_plan.bot_id is not null and s.bot_id=v_plan.bot_id)
              )
              and not (
                v_candidate_abs >= ((s.season_number-1)*15+s.week_number+s.absence_weekends)
                or ((s.season_number-1)*15+s.week_number) >= v_candidate_abs+v_absence
              )
          ) into v_available;
          if v_available then exit; end if;
        end loop;

        if not v_available then
          raise exception 'Nie udało się rozmieścić kontuzji bez nakładania okresów absencji (plan %).',v_plan.id;
        end if;

        v_candidate_season:=((v_candidate_abs-1)/15)+1;
        v_candidate_week:=mod(v_candidate_abs-1,15)::smallint+1;
        insert into public.competition_injury_schedule
          (plan_id,player_id,bot_id,injury_type,cycle_start_season,occurrence_number,
           season_number,week_number,absence_weekends,morale_change,form_change)
        values
          (v_plan.id,v_plan.player_id,v_plan.bot_id,v_event_type,v_cycle_start,
           v_existing_count+v_occurrence,v_candidate_season,v_candidate_week,v_absence,
           case v_event_type when 'ankle_sprain' then -1.00 else -2.00 end,
           case v_event_type when 'ankle_sprain' then -1.00 else -2.00 end);
        v_scheduled:=v_scheduled+1;
      end loop;
    end loop;

    select count(*) into v_acl_total
    from public.competition_injury_schedule s
    where s.plan_id=v_plan.id and s.injury_type='acl_tear'
      and s.status in ('scheduled','active','recovered');
    v_needed:=greatest(0,v_plan.acl_target_occurrences-v_acl_total);

    for v_occurrence in 1..v_needed loop
      v_available:=false;
      for v_attempt in 1..1000 loop
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
        select not exists (
          select 1
          from public.competition_injury_schedule s
          where s.status in ('scheduled','active')
            and (
              (v_plan.player_id is not null and s.player_id=v_plan.player_id)
              or (v_plan.bot_id is not null and s.bot_id=v_plan.bot_id)
            )
            and not (
              v_candidate_abs >= ((s.season_number-1)*15+s.week_number+s.absence_weekends)
              or ((s.season_number-1)*15+s.week_number) >= v_candidate_abs+4
            )
        ) into v_available;
        if v_available then exit; end if;
      end loop;

      if not v_available then
        raise exception 'Nie udało się rozmieścić ACL bez nakładania okresów absencji (plan %).',v_plan.id;
      end if;

      v_candidate_season:=((v_candidate_abs-1)/15)+1;
      v_candidate_week:=mod(v_candidate_abs-1,15)::smallint+1;
      insert into public.competition_injury_schedule
        (plan_id,player_id,bot_id,injury_type,cycle_start_season,occurrence_number,
         season_number,week_number,absence_weekends,morale_change,form_change)
      values
        (v_plan.id,v_plan.player_id,v_plan.bot_id,'acl_tear',v_cycle_start,
         v_acl_total+v_occurrence,v_candidate_season,v_candidate_week,4,-3.00,-3.00);
      v_scheduled:=v_scheduled+1;
    end loop;

    select count(*) into v_acl_total
    from public.competition_injury_schedule s
    where s.plan_id=v_plan.id and s.injury_type='acl_tear'
      and s.status in ('scheduled','active','recovered');

    update public.competition_injury_plans
    set next_cycle_start_season=v_cycle_start+3,
        acl_scheduled_occurrences=v_acl_total::smallint,
        updated_at=now()
    where id=v_plan.id;
  end loop;

  return v_scheduled;
end;
$function$
;

-- process_weekly_injuries
CREATE OR REPLACE FUNCTION public.process_weekly_injuries(p_current_date date DEFAULT ((now() AT TIME ZONE 'Europe/Warsaw'::text))::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_season_number integer;
  v_week_number smallint;
  v_current_abs integer;
  v_injury record;
  v_morale numeric(3,2);
  v_morale_after numeric(3,2);
  v_form text;
  v_form_after text;
  v_form_steps integer;
  v_return_abs integer;
  v_return_season integer;
  v_return_week smallint;
  v_scheduled integer:=0;
  v_activated integer:=0;
  v_recovered integer:=0;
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

  v_current_abs:=(v_season_number-1)*15+v_week_number;

  for v_injury in
    select s.*
    from public.competition_injury_schedule s
    where s.status='active'
      and ((s.return_season_number-1)*15+s.return_week_number)<=v_current_abs
    for update
  loop
    if v_injury.player_id is not null then
      update public.players
      set injury_type=null,injury_return_season=null,injury_return_week=null,updated_at=now()
      where id=v_injury.player_id and injury_type=v_injury.injury_type;
    else
      update public.competition_bots
      set injury_type=null,injury_return_season=null,injury_return_week=null,updated_at=now()
      where id=v_injury.bot_id and injury_type=v_injury.injury_type;
    end if;

    update public.competition_injury_schedule
    set status='recovered',recovered_at=clock_timestamp()
    where id=v_injury.id;
    v_recovered:=v_recovered+1;
  end loop;

  v_scheduled:=public.ensure_competition_injury_schedule(v_season_number,v_week_number);

  for v_injury in
    select s.*
    from public.competition_injury_schedule s
    where s.status='scheduled'
      and (s.season_number-1)*15+s.week_number<=v_current_abs
    order by s.season_number,s.week_number,s.id
    for update
  loop
    if v_injury.player_id is not null then
      select morale,form_level into v_morale,v_form
      from public.players where id=v_injury.player_id for update;
      if not found or exists(select 1 from public.players p where p.id=v_injury.player_id and p.injury_type is not null) then
        continue;
      end if;
    else
      select morale,form_level into v_morale,v_form
      from public.competition_bots where id=v_injury.bot_id for update;
      if not found or exists(select 1 from public.competition_bots b where b.id=v_injury.bot_id and b.injury_type is not null) then
        continue;
      end if;
    end if;

    v_morale_after:=greatest(1.00,least(7.00,v_morale+v_injury.morale_change));
    v_form_steps:=greatest(1,round(abs(v_injury.form_change))::integer);
    v_form_after:=case
      when v_form='low' then 'low'
      when v_form='medium' then 'low'
      when v_form='high' and v_form_steps=1 then 'medium'
      else 'low'
    end;

    v_return_abs:=v_current_abs+v_injury.absence_weekends;
    v_return_season:=((v_return_abs-1)/15)+1;
    v_return_week:=mod(v_return_abs-1,15)::smallint+1;

    if v_injury.player_id is not null then
      update public.players
      set morale=v_morale_after,form_level=v_form_after,
          injury_type=v_injury.injury_type,
          injury_return_season=v_return_season,
          injury_return_week=v_return_week,
          updated_at=now()
      where id=v_injury.player_id;
    else
      update public.competition_bots
      set morale=v_morale_after,form_level=v_form_after,
          injury_type=v_injury.injury_type,
          injury_return_season=v_return_season,
          injury_return_week=v_return_week,
          updated_at=now()
      where id=v_injury.bot_id;
    end if;

    update public.competition_injury_schedule
    set status='active',return_season_number=v_return_season,
        return_week_number=v_return_week,
        morale_before=v_morale,morale_after=v_morale_after,
        form_before=v_form,form_after=v_form_after,
        activated_at=clock_timestamp()
    where id=v_injury.id;

    if v_injury.injury_type='acl_tear' then
      update public.competition_injury_plans
      set acl_completed_occurrences=least(2,acl_completed_occurrences+1),updated_at=now()
      where id=v_injury.plan_id;
    end if;

    v_activated:=v_activated+1;
  end loop;

  return jsonb_build_object(
    'status','processed','date',p_current_date,
    'season_number',v_season_number,'week_number',v_week_number,
    'new_schedule_entries',v_scheduled,
    'injuries_activated',v_activated,
    'injuries_recovered',v_recovered
  );
end;
$function$
;

-- ensure_competition_random_event_schedule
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
  if p_season_number is null or p_season_number<1 or p_week_number not between 1 and 15 then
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
      v_start_abs:=greatest((p_season_number-1)*15+p_week_number,(v_cycle_start-1)*15+1);
      v_end_abs:=v_cycle_end*15;
      if v_start_abs<=v_end_abs then
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
        v_candidate_season:=((v_candidate_abs-1)/15)+1;
        v_candidate_week:=mod(v_candidate_abs-1,15)::smallint+1;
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
      v_start_abs:=greatest((p_season_number-1)*15+p_week_number,(v_cycle_start-1)*15+1);
      v_end_abs:=v_cycle_end*15;
      if v_start_abs<=v_end_abs then
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;
        v_candidate_season:=((v_candidate_abs-1)/15)+1;
        v_candidate_week:=mod(v_candidate_abs-1,15)::smallint+1;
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
$function$
;

-- process_weekly_random_events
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

  v_current_abs:=(v_season_number-1)*15+v_week_number;
  v_scheduled:=public.ensure_competition_random_event_schedule(v_season_number,v_week_number);

  for v_event in
    select s.*
    from public.competition_random_event_schedule s
    where s.status='scheduled'
      and (s.season_number-1)*15+s.week_number<=v_current_abs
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
$function$
;

-- ensure_player_sponsor_schedule
CREATE OR REPLACE FUNCTION public.ensure_player_sponsor_schedule(p_player_id bigint, p_current_season integer, p_current_week smallint)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
     or p_current_season<1 or p_current_week not between 1 and 15 then
    raise exception 'Nieprawidłowe dane harmonogramu sponsora.';
  end if;

  v_cycle:=floor((p_current_season-1)/2.0)::integer+1;
  v_cycle_end:=v_cycle*2;

  select id into v_event_id
  from public.player_sponsor_events
  where player_id=p_player_id and cycle_number=v_cycle;

  if v_event_id is not null then return v_event_id; end if;

  v_remaining_current:=16-p_current_week;
  v_remaining_total:=(v_cycle_end-p_current_season)*15+v_remaining_current;
  if v_remaining_total<1 then
    raise exception 'Brak dostępnych tygodni w bieżącym cyklu sponsorskim.';
  end if;

  v_offset:=floor(random()*v_remaining_total)::integer;
  if v_offset<v_remaining_current then
    v_event_season:=p_current_season;
    v_event_week:=(p_current_week+v_offset)::smallint;
  else
    v_offset:=v_offset-v_remaining_current;
    v_event_season:=p_current_season+1+floor(v_offset/15.0)::integer;
    v_event_week:=(mod(v_offset,15)+1)::smallint;
  end if;

  select id into v_sponsor_id from public.sponsors order by random() limit 1;
  if v_sponsor_id is null then raise exception 'Brak dostępnych sponsorów.'; end if;

  insert into public.player_sponsor_events
    (player_id,sponsor_id,cycle_number,season_number,week_number,payout,morale_change)
  values
    (p_player_id,v_sponsor_id,v_cycle,v_event_season,v_event_week,25000,2.00)
  on conflict(player_id,cycle_number) do nothing
  returning id into v_event_id;

  if v_event_id is null then
    select id into v_event_id from public.player_sponsor_events
    where player_id=p_player_id and cycle_number=v_cycle;
  end if;

  return v_event_id;
end;
$function$
;

-- simulate_competition_round
CREATE OR REPLACE FUNCTION public.simulate_competition_round(p_round_id uuid, p_fall_probability numeric DEFAULT 0.02)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_round public.competition_rounds%rowtype;
  v_event public.competition_events%rowtype;
  v_entry record;
  v_skill record;
  v_expected integer;
  v_created integer:=0;
  v_falls integer:=0;
  v_wind_tenths integer;
  v_wind numeric(3,1);
  v_initial_wind numeric(3,1);
  v_last_wind numeric(3,1);
  v_distance numeric(5,1);
  v_distance_noise numeric;
  v_distance_rate numeric;
  v_distance_points numeric(7,1);
  v_wind_points numeric(7,1);
  v_judge_base numeric;
  v_judge_variation numeric;
  v_judge_note numeric(3,1);
  v_judges numeric[]:=array[]::numeric[];
  v_judge_total numeric(5,1);
  v_total numeric(8,1);
  v_fell boolean;
  v_avg_skill numeric;
  v_gear_percent numeric;
  v_gear_score numeric;
  v_form_score numeric;
  v_morale_score numeric;
  v_potential numeric;
begin
  if p_fall_probability is null or p_fall_probability<0 or p_fall_probability>1 then
    raise exception 'Prawdopodobieństwo upadku musi mieścić się w zakresie 0–1.';
  end if;

  select r.* into v_round from public.competition_rounds r
  where r.id=p_round_id for update;
  if not found then raise exception 'Nie znaleziono serii konkursowej.'; end if;
  if v_round.status<>'scheduled' then raise exception 'Można symulować wyłącznie zaplanowaną serię.'; end if;

  select e.* into v_event from public.competition_events e
  where e.id=v_round.event_id for update;

  if v_event.k_point between 90 and 100 then v_distance_rate:=2.0;
  elsif v_event.k_point between 110 and 140 then v_distance_rate:=1.8;
  elsif v_event.k_point between 180 and 250 then v_distance_rate:=1.2;
  else raise exception 'Nieobsługiwany punkt K skoczni.';
  end if;

  if exists(select 1 from public.competition_jump_results jr where jr.round_id=p_round_id) then
    raise exception 'W tej serii istnieją już wyniki; symulacja nie może zostać powtórzona.';
  end if;

  if v_round.round_number=1 then
    select count(*) into v_expected from public.competition_event_entries ee
    where ee.event_id=v_event.id and ee.entry_status in ('entered','qualified');
  else
    select count(*) into v_expected from public.competition_event_entries ee
    where ee.event_id=v_event.id and ee.entry_status='qualified';
  end if;
  if v_expected=0 then raise exception 'Seria nie ma zawodników na liście startowej.'; end if;

  if v_round.initial_wind is null then
    v_wind_tenths:=floor(random()*41)::integer-20;
    update public.competition_rounds set initial_wind=v_wind_tenths::numeric/10,
      status='live',updated_at=now() where id=p_round_id;
  else
    v_wind_tenths:=round(v_round.initial_wind*10)::integer;
    update public.competition_rounds set status='live',updated_at=now() where id=p_round_id;
  end if;

  v_initial_wind:=v_wind_tenths::numeric/10;
  v_last_wind:=v_initial_wind;
  update public.competition_events set status='live',updated_at=now() where id=v_event.id;

  for v_entry in
    select ee.id as event_entry_id,ee.roster_entry_id,ee.start_number
    from public.competition_event_entries ee
    where ee.event_id=v_event.id
      and (
        (v_round.round_number=1 and ee.entry_status in ('entered','qualified'))
        or (v_round.round_number=2 and ee.entry_status='qualified')
      )
    order by ee.start_number
  loop
    select
      coalesce(b.skill_technique,p.skill_technique)::numeric as technique,
      coalesce(b.skill_takeoff,p.skill_takeoff)::numeric as takeoff,
      coalesce(b.skill_landing,p.skill_landing)::numeric as landing,
      coalesce(b.skill_condition,p.skill_condition)::numeric as condition,
      coalesce(b.gear_helmet_level,p.gear_helmet_level,0)::integer as helmet_level,
      coalesce(b.gear_goggles_level,p.gear_goggles_level,0)::integer as goggles_level,
      coalesce(b.gear_suit_level,p.gear_suit_level,0)::integer as suit_level,
      coalesce(b.gear_pants_level,p.gear_pants_level,0)::integer as pants_level,
      coalesce(b.gear_skis_level,p.gear_skis_level,0)::integer as skis_level,
      coalesce(b.form_level,p.form_level,'medium')::text as form_level,
      coalesce(b.morale,p.morale,5)::numeric as morale
    into v_skill
    from public.competition_roster r
    left join public.competition_bots b on b.id=r.bot_id
    left join public.players p on p.id=r.player_id
    where r.id=v_entry.roster_entry_id;

    if v_skill.technique is null or v_skill.takeoff is null or v_skill.landing is null or v_skill.condition is null then
      raise exception 'Brak kompletnych umiejętności zawodnika w slocie %.',v_entry.roster_entry_id;
    end if;
    if least(v_skill.helmet_level,v_skill.goggles_level,v_skill.suit_level,v_skill.pants_level,v_skill.skis_level)<0
       or greatest(v_skill.helmet_level,v_skill.goggles_level,v_skill.suit_level,v_skill.pants_level,v_skill.skis_level)>4 then
      raise exception 'Nieprawidłowy poziom wyposażenia zawodnika w slocie %.',v_entry.roster_entry_id;
    end if;

    v_avg_skill:=(v_skill.technique+v_skill.takeoff+v_skill.landing+v_skill.condition)/4.0;
    v_gear_percent:=
      (case v_skill.helmet_level when 0 then 0 when 1 then 5 when 2 then 10 when 3 then 15 else 25 end)*0.05+
      (case v_skill.goggles_level when 0 then 0 when 1 then 5 when 2 then 10 when 3 then 15 else 25 end)*0.05+
      (case v_skill.suit_level when 0 then 0 when 1 then 5 when 2 then 10 when 3 then 15 else 25 end)*0.30+
      (case v_skill.pants_level when 0 then 0 when 1 then 5 when 2 then 10 when 3 then 15 else 25 end)*0.30+
      (case v_skill.skis_level when 0 then 0 when 1 then 5 when 2 then 10 when 3 then 15 else 25 end)*0.30;
    v_gear_score:=10.0+v_gear_percent*0.4;
    v_form_score:=case v_skill.form_level when 'low' then 0 when 'medium' then 10 when 'high' then 20 else null end;
    v_morale_score:=case round(v_skill.morale)::integer
      when 1 then 0 when 2 then 5 when 3 then 7 when 4 then 10
      when 5 then 13 when 6 then 15 when 7 then 20 else null end;
    if v_form_score is null or v_morale_score is null then
      raise exception 'Nieprawidłowa forma lub morale zawodnika w slocie %.',v_entry.roster_entry_id;
    end if;
    v_potential:=round(
      v_avg_skill*0.60+v_gear_score*0.20+v_form_score*0.15+v_morale_score*0.05,3
    );

    v_distance_noise:=random()*12.0-6.0;
    v_distance:=round(v_event.k_point+(v_potential-10.0)+v_distance_noise,1);
    v_distance_points:=round(60.0+(v_distance-v_event.k_point)*v_distance_rate,1);

    v_wind:=v_wind_tenths::numeric/10;
    v_last_wind:=v_wind;
    v_wind_points:=round(v_wind*15.0,1);

    v_judge_base:=17.0+(v_potential-10.0)*0.15;
    v_fell:=random()<p_fall_probability;
    v_falls:=v_falls+case when v_fell then 1 else 0 end;
    v_judges:=array[]::numeric[];

    for i in 1..5 loop
      v_judge_variation:=(floor(random()*5)::integer-2)::numeric/2.0;
      v_judge_note:=round((v_judge_base+v_judge_variation-case when v_fell then 7.0 else 0.0 end)*2.0)/2.0;
      v_judge_note:=greatest(0.0,least(20.0,v_judge_note));
      v_judges:=array_append(v_judges,v_judge_note);
    end loop;

    select coalesce(sum(score),0)::numeric(5,1) into v_judge_total
    from (
      select unnest(v_judges) as score order by score offset 1 limit 3
    ) middle_judges;

    v_total:=round(v_distance_points+v_wind_points+v_judge_total,1);
    insert into public.competition_jump_results(
      round_id,event_entry_id,distance_m,wind_ms,distance_points,wind_points,
      judge_a,judge_b,judge_c,judge_d,judge_e,judge_total,total_points,fell
    ) values (
      p_round_id,v_entry.event_entry_id,v_distance,v_wind,v_distance_points,v_wind_points,
      v_judges[1],v_judges[2],v_judges[3],v_judges[4],v_judges[5],
      v_judge_total,v_total,v_fell
    );

    v_created:=v_created+1;
    v_wind_tenths:=greatest(-20,least(20,v_wind_tenths+floor(random()*9)::integer-4));
  end loop;

  return jsonb_build_object(
    'status','simulated','event_type',v_event.event_type,'round_number',v_round.round_number,
    'participants',v_created,'falls',v_falls,'initial_wind',v_initial_wind,'final_wind',v_last_wind
  );
end;
$function$
;

-- process_competition_season_end
CREATE OR REPLACE FUNCTION public.process_competition_season_end(p_season_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_season public.competition_seasons%rowtype;
  v_event_count integer;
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

  if v_event_count <> 45 or exists (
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

  update public.competition_seasons
  set status = 'completed', updated_at = v_completed_at
  where id = p_season_id;

  return true;
end;
$function$
;

-- create_next_competition_season
CREATE OR REPLACE FUNCTION public.create_next_competition_season(p_previous_season_id uuid, p_offseason_ends_at timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_previous public.competition_seasons%rowtype;
  v_existing_id uuid;
  v_new_id uuid;
  v_next_number integer;
  v_break_date date;
  v_days_to_friday integer;
  v_start_date date;
  v_first_event_date date;
  v_end_date date;
  v_player record;
  v_roster_id bigint;
  v_roster_count integer;
begin
  select * into v_previous
  from public.competition_seasons
  where id=p_previous_season_id
  for update;
  if not found or v_previous.status<>'completed' then
    raise exception 'Poprzedni sezon musi być zakończony przed utworzeniem następnego.';
  end if;
  if p_offseason_ends_at is null then
    raise exception 'Data zakończenia przerwy jest wymagana.';
  end if;

  v_next_number:=v_previous.season_number+1;
  select id into v_existing_id from public.competition_seasons
  where season_number=v_next_number;
  if v_existing_id is not null then return v_existing_id; end if;

  v_break_date:=(p_offseason_ends_at at time zone 'Europe/Warsaw')::date;
  v_days_to_friday:=mod(5-extract(isodow from v_break_date)::integer+7,7);
  if v_days_to_friday=0 then v_days_to_friday:=7; end if;
  v_start_date:=v_break_date;
  v_first_event_date:=v_break_date+v_days_to_friday;
  v_end_date:=v_first_event_date+100;

  insert into public.competition_seasons(season_number,status,starts_on,ends_on)
  values(v_next_number,'setup',v_start_date,v_end_date)
  returning id into v_new_id;

  insert into public.competition_events
    (season_id,week_number,event_type,scheduled_at,start_time,status)
  select v_new_id,w.week_number::smallint,e.event_type,
    ((v_first_event_date+((w.week_number-1)*7)+e.day_offset)::timestamp+time '16:00')
      at time zone 'Europe/Warsaw',
    time '16:00','scheduled'
  from generate_series(1,15) as w(week_number)
  cross join (values
    ('qualification'::text,0),('saturday'::text,1),('sunday'::text,2)
  ) as e(event_type,day_offset);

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
  where e.season_id=v_new_id and e.week_number=v.week_number;

  insert into public.competition_roster
    (season_id,slot_number,bot_id,player_id,replaced_bot_id,season_points)
  select v_new_id,r.slot_number,r.bot_id,r.player_id,r.replaced_bot_id,0
  from public.competition_roster r
  where r.season_id=p_previous_season_id
  order by r.slot_number;

  select count(*) into v_roster_count from public.competition_roster where season_id=v_new_id;
  if v_roster_count<>72 then
    raise exception 'Nowy sezon wymaga 72 slotów; skopiowano %.',v_roster_count;
  end if;

  -- Players created during the break are assigned before the next season starts.
  for v_player in
    select p.id from public.players p
    where not exists(select 1 from public.competition_roster r
      where r.season_id=v_new_id and r.player_id=p.id)
    order by p.id
  loop
    select r.id into v_roster_id
    from public.competition_roster r
    join public.competition_bots b on b.id=r.bot_id
    where r.season_id=v_new_id and r.bot_id is not null and r.player_id is null
      and b.is_core_character=false and b.is_reserve=false
      and not exists(select 1 from public.competition_roster_substitutions sub
        where sub.roster_entry_id=r.id and sub.status='active')
    order by random() limit 1
    for update of r skip locked;
    if v_roster_id is null then
      raise exception 'Brak wolnego slotu w nowym sezonie dla gracza %.',v_player.id;
    end if;
    update public.competition_roster
    set replaced_bot_id=bot_id,bot_id=null,player_id=v_player.id,updated_at=now()
    where id=v_roster_id;
  end loop;

  -- Carry active reserve replacements into the new season's matching roster slot.
  update public.competition_roster_substitutions sub
  set season_id=v_new_id,roster_entry_id=new_r.id
  from public.competition_roster old_r
  join public.competition_roster new_r
    on new_r.season_id=v_new_id and new_r.slot_number=old_r.slot_number
  where sub.status='active'
    and sub.season_id=p_previous_season_id
    and sub.roster_entry_id=old_r.id
    and old_r.season_id=p_previous_season_id;

  return v_new_id;
end;
$function$
;

-- process_due_competition_offseasons
CREATE OR REPLACE FUNCTION public.process_due_competition_offseasons(p_now timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_transition record;
  v_now timestamptz:=coalesce(p_now,clock_timestamp());
  v_players integer;
  v_bots integer;
  v_processed integer:=0;
begin
  for v_transition in
    select t.id,t.season_id,t.offseason_ends_at
    from public.competition_season_transitions t
    where t.age_updated_at is null and t.offseason_ends_at<=v_now
    order by t.offseason_ends_at
    for update skip locked
  loop
    update public.players set age=age+1,updated_at=v_now;
    get diagnostics v_players=row_count;

    update public.competition_bots set age=age+1,updated_at=v_now;
    get diagnostics v_bots=row_count;

    update public.competition_season_transitions
    set age_updated_at=v_now,
        player_ages_advanced=v_players,
        bot_ages_advanced=v_bots
    where id=v_transition.id and age_updated_at is null;

    if found then
      perform public.create_next_competition_season(
        v_transition.season_id,v_transition.offseason_ends_at
      );
      v_processed:=v_processed+1;
    end if;
  end loop;
  return v_processed;
end;
$function$
;

-- process_due_competition_events
CREATE OR REPLACE FUNCTION public.process_due_competition_events(p_now timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz:=coalesce(p_now,clock_timestamp());
  v_round record;
  v_event_id uuid;
  v_round_id uuid;
  v_participants integer;
  v_required_seconds integer;
  v_elapsed_seconds numeric;
  v_advanced integer:=0;
  v_started integer:=0;
  v_activated integer:=0;
begin
  if not pg_try_advisory_xact_lock(hashtext('pixel-ski-season-engine')) then
    return jsonb_build_object('status','busy');
  end if;

  update public.competition_seasons s
  set status='running',updated_at=v_now
  where s.status='setup'
    and s.starts_on<=(v_now at time zone 'Europe/Warsaw')::date
    and not exists(select 1 from public.competition_seasons active
      where active.status='running' and active.id<>s.id)
    and (
      s.season_number=1
      or exists(
        select 1 from public.competition_seasons prev
        join public.competition_season_transitions t on t.season_id=prev.id
        where prev.season_number=s.season_number-1
          and prev.status='completed' and t.age_updated_at is not null
      )
    );
  get diagnostics v_activated=row_count;

  select r.id,r.event_id,r.round_number,r.broadcast_started_at
  into v_round
  from public.competition_rounds r
  join public.competition_events e on e.id=r.event_id
  join public.competition_seasons s on s.id=e.season_id
  where r.status='live' and r.broadcast_started_at is not null
    and s.status='running'
  order by r.broadcast_started_at
  for update of r skip locked
  limit 1;

  if found then
    if v_round.round_number=1 then
      select count(*) into v_participants
      from public.competition_event_entries ee
      where ee.event_id=v_round.event_id
        and ee.entry_status in ('entered','qualified');
    else
      select count(*) into v_participants
      from public.competition_event_entries ee
      where ee.event_id=v_round.event_id and ee.entry_status='qualified';
    end if;

    v_required_seconds:=v_participants*60;
    v_elapsed_seconds:=extract(epoch from (v_now-v_round.broadcast_started_at));
    if v_participants=0 then
      raise exception 'Aktywna seria nie ma zawodników.';
    end if;
    if v_elapsed_seconds>=v_required_seconds then
      perform public.advance_competition_round(v_round.id);
      v_advanced:=1;
    else
      return jsonb_build_object(
        'status','broadcast_live','round_id',v_round.id,
        'participants',v_participants,
        'seconds_remaining',greatest(0,ceil(v_required_seconds-v_elapsed_seconds)::integer),
        'season_activated',v_activated
      );
    end if;
  end if;

  if exists(
    select 1 from public.competition_rounds r
    join public.competition_events e on e.id=r.event_id
    join public.competition_seasons s on s.id=e.season_id
    where r.status='live' and s.status='running'
  ) then
    return jsonb_build_object(
      'status','round_advanced','rounds_advanced',v_advanced,
      'season_activated',v_activated
    );
  end if;

  select e.id into v_event_id
  from public.competition_events e
  join public.competition_seasons s on s.id=e.season_id
  where s.status='running'
    and e.status in ('scheduled','live')
    and e.scheduled_at<=v_now
    and not exists(select 1 from public.competition_rounds r
      where r.event_id=e.id and r.status='live')
  order by e.scheduled_at,e.week_number,
    case e.event_type when 'qualification' then 1 when 'saturday' then 2 else 3 end
  for update of e skip locked
  limit 1;

  if v_event_id is null then
    return jsonb_build_object(
      'status','waiting','rounds_advanced',v_advanced,
      'season_activated',v_activated
    );
  end if;

  if exists(select 1 from public.competition_events e
    where e.id=v_event_id and e.status='scheduled') then
    perform public.prepare_competition_event(v_event_id);
  end if;

  select r.id into v_round_id
  from public.competition_rounds r
  where r.event_id=v_event_id and r.status='scheduled'
  order by r.round_number
  for update
  limit 1;

  if v_round_id is null then
    return jsonb_build_object('status','no_scheduled_round','event_id',v_event_id);
  end if;

  perform public.simulate_competition_round(v_round_id,0.02);
  v_started:=1;

  return jsonb_build_object(
    'status','broadcast_started','event_id',v_event_id,'round_id',v_round_id,
    'rounds_advanced',v_advanced,'rounds_started',v_started,
    'season_activated',v_activated
  );
end;
$function$
;

-- get_public_season_calendar
CREATE OR REPLACE FUNCTION public.get_public_season_calendar(p_season_number integer DEFAULT NULL::integer)
 RETURNS TABLE(season_number integer, season_status text, starts_on date, ends_on date, event_id uuid, week_number smallint, event_type text, scheduled_at timestamp with time zone, city text, host_country text, hill_name text, k_point smallint, event_status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with selected_season as (
    select s.id,s.season_number,s.status,s.starts_on,s.ends_on
    from public.competition_seasons s
    where s.season_number=coalesce(
      p_season_number,(select max(season_number) from public.competition_seasons)
    )
  )
  select s.season_number,s.status,s.starts_on,s.ends_on,
    e.id,e.week_number,e.event_type,e.scheduled_at,e.city,e.host_country,
    e.hill_name,e.k_point,e.status
  from selected_season s
  join public.competition_events e on e.season_id=s.id
  order by e.scheduled_at,e.week_number,
    case e.event_type when 'qualification' then 1 when 'saturday' then 2 else 3 end;
$function$
;

-- get_public_world_cup_standings
CREATE OR REPLACE FUNCTION public.get_public_world_cup_standings(p_season_number integer DEFAULT NULL::integer)
 RETURNS TABLE(season_number integer, season_status text, place bigint, slot_number smallint, first_name text, last_name text, nationality text, age smallint, season_points numeric, is_player boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with selected_season as (
    select s.id,s.season_number,s.status
    from public.competition_seasons s
    where s.season_number=coalesce(
      p_season_number,(select max(season_number) from public.competition_seasons)
    )
  ),
  participants as (
    select s.season_number,s.status,r.slot_number,
      coalesce(p.first_name,b.first_name,'—') as first_name,
      coalesce(p.last_name,b.last_name,'—') as last_name,
      coalesce(p.nationality,b.nationality,'—') as nationality,
      coalesce(p.age,b.age)::smallint as age,
      coalesce(r.season_points,0)::numeric as season_points,
      (r.player_id is not null) as is_player
    from selected_season s
    join public.competition_roster r on r.season_id=s.id
    left join public.players p on p.id=r.player_id
    left join public.competition_bots b on b.id=r.bot_id
  )
  select p.season_number,p.status,
    row_number() over(order by p.season_points desc,p.slot_number)::bigint,
    p.slot_number,p.first_name,p.last_name,p.nationality,p.age,p.season_points,p.is_player
  from participants p
  order by p.season_points desc,p.slot_number;
$function$
;

-- advance_competition_round
CREATE OR REPLACE FUNCTION public.advance_competition_round(p_round_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_round public.competition_rounds%rowtype;
  v_event public.competition_events%rowtype;
  v_expected integer;
  v_result_count integer;
  v_cutoff integer;
  v_cutoff_points numeric(8,1);
  v_qualified integer := 0;
begin
  select r.* into v_round
  from public.competition_rounds r
  where r.id = p_round_id
  for update;

  if not found then
    raise exception 'Nie znaleziono serii konkursowej.';
  end if;

  select e.* into v_event
  from public.competition_events e
  where e.id = v_round.event_id
  for update;

  if v_round.status = 'completed' then
    return jsonb_build_object('status','already_completed','event_id',v_event.id,'round_number',v_round.round_number);
  end if;

  if v_round.round_number = 2 and v_event.event_type = 'qualification' then
    raise exception 'Kwalifikacje mają tylko jedną serię.';
  end if;

  if v_round.round_number = 1 then
    select count(*) into v_expected
    from public.competition_event_entries ee
    where ee.event_id = v_event.id
      and ee.entry_status in ('entered','qualified');
  else
    select count(*) into v_expected
    from public.competition_event_entries ee
    where ee.event_id = v_event.id
      and ee.entry_status = 'qualified';
  end if;

  select count(*) into v_result_count
  from public.competition_jump_results jr
  where jr.round_id = p_round_id;

  if v_expected = 0 or v_result_count <> v_expected then
    raise exception 'Niekompletne wyniki serii: oczekiwano %, zapisano %.', v_expected, v_result_count;
  end if;

  if v_round.round_number = 1 then
    v_cutoff := case when v_event.event_type = 'qualification' then 50 else 30 end;

    with ranked as (
      select
        jr.id as result_id,
        ee.id as entry_id,
        jr.total_points,
        row_number() over (order by jr.total_points desc, ee.start_number asc) as place
      from public.competition_jump_results jr
      join public.competition_event_entries ee on ee.id = jr.event_entry_id
      where jr.round_id = p_round_id
    )
    select total_points into v_cutoff_points
    from ranked
    where place = v_cutoff;

    if v_cutoff_points is null then
      raise exception 'Brak wyniku na granicy awansu.';
    end if;

    with ranked as (
      select
        jr.id as result_id,
        ee.id as entry_id,
        jr.total_points,
        row_number() over (order by jr.total_points desc, ee.start_number asc) as place
      from public.competition_jump_results jr
      join public.competition_event_entries ee on ee.id = jr.event_entry_id
      where jr.round_id = p_round_id
    )
    update public.competition_event_entries ee
    set qualification_place = ranked.place::smallint,
        entry_status = case
          when ranked.place <= v_cutoff or ranked.total_points >= v_cutoff_points then 'qualified'
          else 'eliminated'
        end,
        updated_at = now()
    from ranked
    where ee.id = ranked.entry_id;

    update public.competition_jump_results jr
    set place = ranked.place::smallint
    from (
      select jr2.id,
             row_number() over (order by jr2.total_points desc, ee.start_number asc) as place
      from public.competition_jump_results jr2
      join public.competition_event_entries ee on ee.id = jr2.event_entry_id
      where jr2.round_id = p_round_id
    ) ranked
    where jr.id = ranked.id;

    select count(*) into v_qualified
    from public.competition_event_entries ee
    where ee.event_id = v_event.id and ee.entry_status = 'qualified';

    update public.competition_rounds set status='completed', updated_at=now() where id=p_round_id;

    if v_event.event_type = 'qualification' then
      update public.competition_events set status='completed', updated_at=now() where id=v_event.id;
    else
      insert into public.competition_rounds (event_id, round_number)
      values (v_event.id, 2)
      on conflict (event_id, round_number) do nothing;
      update public.competition_events set status='live', updated_at=now() where id=v_event.id;
    end if;

    return jsonb_build_object(
      'status','round_completed',
      'event_type',v_event.event_type,
      'round_number',1,
      'participants',v_result_count,
      'qualified',v_qualified,
      'cutoff_points',v_cutoff_points
    );
  end if;

  with totals as (
    select
      jr.event_entry_id,
      sum(jr.total_points)::numeric(8,1) as event_total_points
    from public.competition_jump_results jr
    join public.competition_rounds rr on rr.id=jr.round_id
    where rr.event_id=v_event.id and rr.round_number in (1,2)
    group by jr.event_entry_id
  ),
  ranked as (
    select
      totals.event_entry_id,
      totals.event_total_points,
      row_number() over(order by totals.event_total_points desc,ee.start_number asc) as place
    from totals
    join public.competition_event_entries ee on ee.id=totals.event_entry_id
    where ee.entry_status='qualified'
  )
  update public.competition_jump_results jr
  set place=ranked.place::smallint,
      event_total_points=ranked.event_total_points,
      world_cup_points=case when ranked.place<=30 then public.get_placement_points(ranked.place::integer) else 0 end,
      prize=case when ranked.place<=30 then public.get_competition_prize(ranked.place::integer) else 0 end
  from ranked
  where jr.round_id=p_round_id and jr.event_entry_id=ranked.event_entry_id;

  update public.competition_roster r
  set season_points = r.season_points + awarded.points,
      updated_at = now()
  from (
    select ee.roster_entry_id, sum(jr.world_cup_points)::numeric as points
    from public.competition_jump_results jr
    join public.competition_event_entries ee on ee.id = jr.event_entry_id
    where jr.round_id = p_round_id and jr.world_cup_points > 0
    group by ee.roster_entry_id
  ) awarded
  where r.id = awarded.roster_entry_id;

  update public.competition_rounds set status='completed', updated_at=now() where id=p_round_id;
  update public.competition_events set status='completed', updated_at=now() where id=v_event.id;

  return jsonb_build_object(
    'status','event_completed',
    'event_type',v_event.event_type,
    'round_number',2,
    'participants',v_result_count,
    'scoring_places',least(v_result_count,30)
  );
end;
$function$
;

-- get_public_latest_competition_results
CREATE OR REPLACE FUNCTION public.get_public_latest_competition_results(p_season_number integer DEFAULT NULL::integer)
 RETURNS TABLE(season_number integer, city text, host_country text, hill_name text, k_point smallint, scheduled_at timestamp with time zone, event_type text, place bigint, start_number smallint, first_name text, last_name text, nationality text, distance_m numeric, wind_ms numeric, distance_points numeric, wind_points numeric, judge_a numeric, judge_b numeric, judge_c numeric, judge_d numeric, judge_e numeric, judge_total numeric, total_points numeric, fell boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with latest_event as (
    select e.id,e.city,e.host_country,e.hill_name,e.k_point,e.scheduled_at,e.event_type,s.season_number
    from public.competition_events e
    join public.competition_seasons s on s.id=e.season_id
    where e.status='completed'
      and e.event_type in ('saturday','sunday')
      and s.season_number=coalesce(
        p_season_number,(select max(season_number) from public.competition_seasons)
      )
    order by e.scheduled_at desc
    limit 1
  ),
  final_round as (
    select r.id,r.event_id from public.competition_rounds r
    join latest_event e on e.id=r.event_id
    where r.round_number=2 and r.status='completed'
  ),
  results as (
    select e.season_number,e.city,e.host_country,e.hill_name,e.k_point,e.scheduled_at,e.event_type,
      ee.start_number,coalesce(p.first_name,b.first_name,'—') as first_name,
      coalesce(p.last_name,b.last_name,'—') as last_name,
      coalesce(p.nationality,b.nationality,'—') as nationality,
      jr.distance_m,jr.wind_ms,jr.distance_points,jr.wind_points,
      jr.judge_a,jr.judge_b,jr.judge_c,jr.judge_d,jr.judge_e,
      jr.judge_total,jr.event_total_points as total_points,jr.place as final_place,jr.fell
    from final_round fr
    join latest_event e on e.id=fr.event_id
    join public.competition_jump_results jr on jr.round_id=fr.id
    join public.competition_event_entries ee on ee.id=jr.event_entry_id
    join public.competition_roster roster on roster.id=ee.roster_entry_id
    left join public.players p on p.id=roster.player_id
    left join public.competition_bots b on b.id=roster.bot_id
  )
  select r.season_number,r.city,r.host_country,r.hill_name,r.k_point,r.scheduled_at,r.event_type,
    r.final_place::bigint,
    r.start_number,r.first_name,r.last_name,r.nationality,r.distance_m,r.wind_ms,
    r.distance_points,r.wind_points,r.judge_a,r.judge_b,r.judge_c,r.judge_d,r.judge_e,
    r.judge_total,r.total_points,r.fell
  from results r
  order by r.final_place;
$function$
;

-- get_live_broadcast_state
CREATE OR REPLACE FUNCTION public.get_live_broadcast_state()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_round record;
  v_event record;
  v_current record;
  v_next record;
  v_next_json jsonb := null;
  v_participants integer := 0;
  v_elapsed integer := 0;
  v_jump_index integer := 0;
  v_seconds integer := 0;
  v_required integer := 0;
begin
  select
    r.id as round_id,r.round_number,r.broadcast_started_at,
    e.id as event_id,e.season_id,e.week_number,e.event_type,e.city,
    e.hill_name,e.k_point,e.host_country,e.scheduled_at,e.status as event_status
  into v_round
  from public.competition_rounds r
  join public.competition_events e on e.id=r.event_id
  where r.status='live' and r.broadcast_started_at is not null
  order by r.broadcast_started_at desc
  limit 1;

  if found then
    if v_round.round_number=1 then
      select count(*) into v_participants from public.competition_event_entries ee
      where ee.event_id=v_round.event_id and ee.entry_status in ('entered','qualified');
    else
      select count(*) into v_participants from public.competition_event_entries ee
      where ee.event_id=v_round.event_id and ee.entry_status='qualified';
    end if;

    v_required:=v_participants*60;
    v_elapsed:=greatest(0,floor(extract(epoch from (clock_timestamp()-v_round.broadcast_started_at)))::integer);
    v_jump_index:=floor(v_elapsed/60.0)::integer;
    v_seconds:=mod(v_elapsed,60);

    if v_jump_index>=v_participants then
      return jsonb_build_object(
        'state','ready_to_advance','server_now',clock_timestamp(),
        'event',jsonb_build_object('id',v_round.event_id,'week_number',v_round.week_number,
          'event_type',v_round.event_type,'city',v_round.city,'hill_name',v_round.hill_name,
          'k_point',v_round.k_point,'host_country',v_round.host_country,'scheduled_at',v_round.scheduled_at),
        'round',jsonb_build_object('id',v_round.round_id,'round_number',v_round.round_number,
          'participants',v_participants,'elapsed_seconds',v_elapsed,'duration_seconds',v_required,
          'broadcast_started_at',v_round.broadcast_started_at)
      );
    end if;

    select
      ee.id as entry_id,ee.start_number,
      coalesce(p.first_name,b.first_name,'Zawodnik') as first_name,
      coalesce(p.last_name,b.last_name,'') as last_name,
      coalesce(p.nationality,b.nationality,'') as nationality,
      coalesce(p.age,b.age)::integer as age,
      jr.distance_m,jr.wind_ms,jr.distance_points,jr.wind_points,
      jr.judge_a,jr.judge_b,jr.judge_c,jr.judge_d,jr.judge_e,
      jr.judge_total,jr.total_points,jr.fell,
      (select coalesce(sum(all_result.total_points),0)::numeric(8,1)
       from public.competition_jump_results all_result
       join public.competition_rounds all_round on all_round.id=all_result.round_id
       where all_round.event_id=v_round.event_id
         and all_round.round_number in (1,v_round.round_number)
         and all_result.event_entry_id=ee.id
      ) as event_total_points,
      (
        select count(*)+1
        from (
          select better_entry.id as entry_id,
                 sum(better.total_points)::numeric(8,1) as event_total
          from public.competition_jump_results better
          join public.competition_rounds better_round on better_round.id=better.round_id
          join public.competition_event_entries better_entry on better_entry.id=better.event_entry_id
          where better_round.event_id=v_round.event_id
            and better_round.round_number in (1,v_round.round_number)
            and better_entry.start_number<ee.start_number
            and (v_round.round_number=1 or better_entry.entry_status='qualified')
          group by better_entry.id
        ) better_totals
        where better_totals.event_total >= (
          select coalesce(sum(current_result.total_points),0)
          from public.competition_jump_results current_result
          join public.competition_rounds current_round on current_round.id=current_result.round_id
          where current_round.event_id=v_round.event_id
            and current_round.round_number in (1,v_round.round_number)
            and current_result.event_entry_id=ee.id
        )
      )::integer as place
    into v_current
    from public.competition_event_entries ee
    join public.competition_jump_results jr on jr.event_entry_id=ee.id and jr.round_id=v_round.round_id
    left join public.players p on p.id=ee.participant_player_id
    left join public.competition_bots b on b.id=ee.participant_bot_id
    where ee.event_id=v_round.event_id and ee.entry_status in ('entered','qualified')
    order by ee.start_number offset v_jump_index limit 1;

    if v_seconds>=50 then
      select ee.start_number,
        coalesce(p.first_name,b.first_name,'Zawodnik') as first_name,
        coalesce(p.last_name,b.last_name,'') as last_name,
        coalesce(p.nationality,b.nationality,'') as nationality
      into v_next
      from public.competition_event_entries ee
      left join public.players p on p.id=ee.participant_player_id
      left join public.competition_bots b on b.id=ee.participant_bot_id
      where ee.event_id=v_round.event_id and ee.entry_status in ('entered','qualified')
      order by ee.start_number offset (v_jump_index+1) limit 1;

      if found then
        v_next_json:=jsonb_build_object('start_number',v_next.start_number,
          'first_name',v_next.first_name,'last_name',v_next.last_name,
          'nationality',v_next.nationality);
      end if;
    end if;

    return jsonb_build_object(
      'state','live','server_now',clock_timestamp(),
      'event',jsonb_build_object('id',v_round.event_id,'week_number',v_round.week_number,
        'event_type',v_round.event_type,'city',v_round.city,'hill_name',v_round.hill_name,
        'k_point',v_round.k_point,'host_country',v_round.host_country,'scheduled_at',v_round.scheduled_at),
      'round',jsonb_build_object('id',v_round.round_id,'round_number',v_round.round_number,
        'participants',v_participants,'jump_number',v_jump_index+1,
        'elapsed_seconds',v_elapsed,'seconds_in_jump',v_seconds,
        'seconds_remaining',60-v_seconds,'duration_seconds',v_required,
        'broadcast_started_at',v_round.broadcast_started_at),
      'current',jsonb_build_object(
        'start_number',v_current.start_number,'first_name',v_current.first_name,
        'last_name',v_current.last_name,'nationality',v_current.nationality,'age',v_current.age,
        'wind_ms',case when v_seconds>=10 then v_current.wind_ms end,
        'wind_points',case when v_seconds>=15 then v_current.wind_points end,
        'distance_m',case when v_seconds>=20 then v_current.distance_m end,
        'distance_points',case when v_seconds>=25 then v_current.distance_points end,
        'judge_a',case when v_seconds>=32 then v_current.judge_a end,
        'judge_b',case when v_seconds>=34 then v_current.judge_b end,
        'judge_c',case when v_seconds>=36 then v_current.judge_c end,
        'judge_d',case when v_seconds>=38 then v_current.judge_d end,
        'judge_e',case when v_seconds>=40 then v_current.judge_e end,
        'judge_total',case when v_seconds>=45 then v_current.judge_total end,
        'total_points',case when v_seconds>=50 then v_current.total_points end,
        'event_total_points',case when v_seconds>=50 then v_current.event_total_points end,
        'place',case when v_seconds>=50 then v_current.place end,
        'fell',case when v_seconds>=50 then v_current.fell end
      ),
      'next',v_next_json
    );
  end if;

  select e.id,e.week_number,e.event_type,e.city,e.hill_name,e.k_point,
    e.host_country,e.scheduled_at,e.status,r.round_number as waiting_round
  into v_event
  from public.competition_events e
  left join public.competition_rounds r on r.event_id=e.id and r.status='scheduled'
  where e.status='live'
  order by e.scheduled_at limit 1;

  if found then
    return jsonb_build_object('state','between_rounds','server_now',clock_timestamp(),
      'event',jsonb_build_object('id',v_event.id,'week_number',v_event.week_number,
        'event_type',v_event.event_type,'city',v_event.city,'hill_name',v_event.hill_name,
        'k_point',v_event.k_point,'host_country',v_event.host_country,'scheduled_at',v_event.scheduled_at),
      'round',jsonb_build_object('round_number',v_event.waiting_round));
  end if;

  select e.id,e.week_number,e.event_type,e.city,e.hill_name,e.k_point,
    e.host_country,e.scheduled_at,e.status
  into v_event
  from public.competition_events e
  join public.competition_seasons s on s.id=e.season_id
  where s.status in ('setup','running') and e.status='scheduled'
  order by e.scheduled_at nulls last,e.week_number,
    case e.event_type when 'qualification' then 1 when 'saturday' then 2 else 3 end
  limit 1;

  if found then
    return jsonb_build_object('state','waiting','server_now',clock_timestamp(),
      'event',jsonb_build_object('id',v_event.id,'week_number',v_event.week_number,
        'event_type',v_event.event_type,'city',v_event.city,'hill_name',v_event.hill_name,
        'k_point',v_event.k_point,'host_country',v_event.host_country,'scheduled_at',v_event.scheduled_at));
  end if;

  return jsonb_build_object('state','idle','server_now',clock_timestamp());
end;
$function$
;

revoke all on function public.get_live_broadcast_state() from public;
grant execute on function public.get_live_broadcast_state() to anon,authenticated,service_role;

-- Keep the three named Polish prototype bots in the roster when players join.
do $backfill$
declare v_player record; v_season_id uuid; v_roster_id bigint;
begin
  select id into v_season_id from public.competition_seasons
  where season_number=1 and status='setup';
  if v_season_id is not null then
    for v_player in
      select p.id from public.players p
      where not exists(select 1 from public.competition_roster r
        where r.season_id=v_season_id and r.player_id=p.id)
      order by p.id
    loop
      select r.id into v_roster_id
      from public.competition_roster r
      join public.competition_bots b on b.id=r.bot_id
      where r.season_id=v_season_id and r.bot_id is not null and r.player_id is null
        and b.is_core_character=false and b.is_reserve=false
        and not exists(select 1 from public.competition_roster_substitutions sub
          where sub.roster_entry_id=r.id and sub.status='active')
      order by random() limit 1 for update of r skip locked;
      if v_roster_id is null then raise exception 'Brak wolnego slotu dla gracza %.',v_player.id; end if;
      update public.competition_roster
      set replaced_bot_id=bot_id,bot_id=null,player_id=v_player.id,updated_at=now()
      where id=v_roster_id;
    end loop;
  end if;
end;
$backfill$;

-- Generate the first 3-season injury/random-event schedules using the 15-week calendar.
select public.ensure_competition_injury_schedule(1,1::smallint);
select public.ensure_competition_random_event_schedule(1,1::smallint);
select public.ensure_player_sponsor_schedule(p.id,1,1::smallint) from public.players p;

-- Indexes supporting foreign-key lookups and event result joins.
create index if not exists competition_bots_replaced_by_user_id_idx on public.competition_bots(replaced_by_user_id);
create index if not exists competition_event_entries_participant_bot_id_idx on public.competition_event_entries(participant_bot_id);
create index if not exists competition_event_entries_participant_player_id_idx on public.competition_event_entries(participant_player_id);
create index if not exists competition_event_entries_roster_entry_id_idx on public.competition_event_entries(roster_entry_id);
create index if not exists competition_finance_transactions_event_id_idx on public.competition_finance_transactions(event_id);
create index if not exists competition_finance_transactions_player_id_idx on public.competition_finance_transactions(player_id);
create index if not exists competition_finance_transactions_season_id_idx on public.competition_finance_transactions(season_id);
create index if not exists competition_random_event_schedule_bot_id_idx on public.competition_random_event_schedule(bot_id);
create index if not exists competition_random_event_schedule_player_id_idx on public.competition_random_event_schedule(player_id);
create index if not exists competition_roster_bot_id_idx on public.competition_roster(bot_id);
create index if not exists competition_roster_player_id_idx on public.competition_roster(player_id);
create index if not exists competition_roster_replaced_bot_id_idx on public.competition_roster(replaced_bot_id);
create index if not exists competition_roster_substitutions_injured_bot_id_idx on public.competition_roster_substitutions(injured_bot_id);
create index if not exists competition_roster_substitutions_injured_player_id_idx on public.competition_roster_substitutions(injured_player_id);
create index if not exists competition_roster_substitutions_season_id_idx on public.competition_roster_substitutions(season_id);
create index if not exists competition_weekend_form_roster_entry_id_idx on public.competition_weekend_form(roster_entry_id);
create index if not exists competition_weekend_morale_roster_entry_id_idx on public.competition_weekend_morale(roster_entry_id);
create index if not exists player_sponsor_events_sponsor_id_idx on public.player_sponsor_events(sponsor_id);
create index if not exists players_active_sponsor_id_idx on public.players(active_sponsor_id);
create index if not exists competition_jump_results_event_entry_id_idx on public.competition_jump_results(event_entry_id);

drop policy if exists "Players can read their own sponsor history" on public.player_sponsor_events;
create policy "Players can read their own sponsor history"
  on public.player_sponsor_events for select to authenticated
  using (exists(select 1 from public.players p
    where p.id=player_sponsor_events.player_id and p.user_id=(select auth.uid())));

revoke all on function public.advance_competition_round(uuid) from public,anon,authenticated;
grant execute on function public.advance_competition_round(uuid) to service_role;
revoke all on function public.create_next_competition_season(uuid,timestamptz) from public,anon,authenticated;
grant execute on function public.create_next_competition_season(uuid,timestamptz) to service_role;
revoke all on function public.process_due_competition_offseasons(timestamptz) from public,anon,authenticated;
grant execute on function public.process_due_competition_offseasons(timestamptz) to service_role;
revoke all on function public.process_due_competition_events(timestamptz) from public,anon,authenticated;
grant execute on function public.process_due_competition_events(timestamptz) to service_role;
revoke all on function public.get_public_season_calendar(integer) from public;
revoke all on function public.get_public_world_cup_standings(integer) from public;
revoke all on function public.get_public_latest_competition_results(integer) from public;
grant execute on function public.get_public_season_calendar(integer) to anon,authenticated,service_role;
grant execute on function public.get_public_world_cup_standings(integer) to anon,authenticated,service_role;
grant execute on function public.get_public_latest_competition_results(integer) to anon,authenticated,service_role;

do $schedule$
begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.unschedule(jobid) from cron.job
      where jobname in ('pixel-ski-season-engine','pixel-ski-offseason-age-update','pixel-ski-weekly-injuries');
    perform cron.schedule('pixel-ski-season-engine','* * * * *',
      'select public.process_due_competition_events();');
    perform cron.schedule('pixel-ski-offseason-age-update','* * * * *',
      'select public.process_due_competition_offseasons();');
    perform cron.schedule('pixel-ski-weekly-injuries','* * * * *',
      'select public.process_weekly_injuries((now() at time zone ''Europe/Warsaw'')::date) where extract(isodow from now() at time zone ''Europe/Warsaw'')=1;');
  end if;
end;
$schedule$;

commit;
