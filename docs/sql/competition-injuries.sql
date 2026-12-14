-- Pixel Ski Jump Manager — injury scheduling and game integration
-- Frequency: 2 ankle sprains + 1 quadriceps strain per three-season cycle.
-- ACL: 1–2 lifetime occurrences; if target is 2, the second is scheduled in a later cycle.
-- Absence is measured in competition weekends, so the two-week off-season is skipped.

alter table public.players
  add column if not exists injury_type text,
  add column if not exists injury_return_season integer,
  add column if not exists injury_return_week smallint;
alter table public.competition_bots
  add column if not exists injury_type text,
  add column if not exists injury_return_season integer,
  add column if not exists injury_return_week smallint;

do $$
begin
  if not exists(select 1 from pg_constraint where conname='players_injury_type_check') then
    alter table public.players add constraint players_injury_type_check
      check(injury_type is null or injury_type in ('ankle_sprain','quadriceps_strain','acl_tear'));
  end if;
  if not exists(select 1 from pg_constraint where conname='competition_bots_injury_type_check') then
    alter table public.competition_bots add constraint competition_bots_injury_type_check
      check(injury_type is null or injury_type in ('ankle_sprain','quadriceps_strain','acl_tear'));
  end if;
end $$;

create table if not exists public.competition_injury_plans (
  id bigint generated always as identity primary key,
  player_id bigint references public.players(id) on delete cascade,
  bot_id bigint references public.competition_bots(id) on delete cascade,
  next_cycle_start_season integer not null check(next_cycle_start_season>=1),
  acl_target_occurrences smallint not null check(acl_target_occurrences between 1 and 2),
  acl_scheduled_occurrences smallint not null default 0 check(acl_scheduled_occurrences between 0 and 2),
  acl_completed_occurrences smallint not null default 0 check(acl_completed_occurrences between 0 and 2),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check((player_id is not null)::integer+(bot_id is not null)::integer=1)
);
create unique index if not exists competition_injury_plans_player_uidx
  on public.competition_injury_plans(player_id) where player_id is not null;
create unique index if not exists competition_injury_plans_bot_uidx
  on public.competition_injury_plans(bot_id) where bot_id is not null;

create table if not exists public.competition_injury_schedule (
  id bigint generated always as identity primary key,
  plan_id bigint not null references public.competition_injury_plans(id) on delete cascade,
  player_id bigint references public.players(id) on delete cascade,
  bot_id bigint references public.competition_bots(id) on delete cascade,
  injury_type text not null check(injury_type in ('ankle_sprain','quadriceps_strain','acl_tear')),
  cycle_start_season integer not null check(cycle_start_season>=1),
  occurrence_number smallint not null check(occurrence_number>=1),
  season_number integer not null check(season_number>=1),
  week_number smallint not null check(week_number between 1 and 20),
  absence_weekends smallint not null check(absence_weekends in (1,2,4)),
  morale_change numeric(4,2) not null,
  form_change numeric(4,2) not null,
  status text not null default 'scheduled' check(status in ('scheduled','active','recovered')),
  return_season_number integer,
  return_week_number smallint,
  morale_before numeric(3,2),
  morale_after numeric(3,2),
  form_before text,
  form_after text,
  scheduled_at timestamptz not null default now(),
  activated_at timestamptz,
  recovered_at timestamptz,
  check((player_id is not null)::integer+(bot_id is not null)::integer=1),
  check((status='scheduled' and return_season_number is null and return_week_number is null)
    or (status in ('active','recovered') and return_season_number is not null and return_week_number between 1 and 20))
);
create unique index if not exists competition_injury_schedule_player_week_uidx
  on public.competition_injury_schedule(player_id,season_number,week_number) where player_id is not null;
create unique index if not exists competition_injury_schedule_bot_week_uidx
  on public.competition_injury_schedule(bot_id,season_number,week_number) where bot_id is not null;
create unique index if not exists competition_injury_schedule_occurrence_uidx
  on public.competition_injury_schedule(plan_id,injury_type,cycle_start_season,occurrence_number);
create index if not exists competition_injury_schedule_due_idx
  on public.competition_injury_schedule(status,season_number,week_number);

alter table public.competition_injury_plans enable row level security;
alter table public.competition_injury_schedule enable row level security;
revoke all on public.competition_injury_plans from public,anon,authenticated;
revoke all on public.competition_injury_schedule from public,anon,authenticated;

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
  v_event_types text[];
  v_event_type text;
  v_occurrence smallint;
  v_absence smallint;
  v_candidate_abs integer;
  v_candidate_season integer;
  v_candidate_week smallint;
  v_attempt integer;
  v_event_index integer;
  v_acl_added integer;
  v_scheduled integer:=0;
  v_available boolean;
begin
  if p_season_number is null or p_season_number<1 or p_week_number not between 1 and 20 then
    raise exception 'Nieprawidłowy sezon lub tydzień dla harmonogramu kontuzji.';
  end if;

  for v_participant in
    select distinct r.player_id,r.bot_id
    from public.competition_roster r
    join public.competition_seasons s on s.id=r.season_id
    where s.season_number=p_season_number
  loop
    insert into public.competition_injury_plans
      (player_id,bot_id,next_cycle_start_season,acl_target_occurrences)
    values
      (v_participant.player_id,v_participant.bot_id,p_season_number,
       (1+floor(random()*2))::smallint)
    on conflict do nothing;

    select * into v_plan
    from public.competition_injury_plans p
    where (v_participant.player_id is not null and p.player_id=v_participant.player_id)
       or (v_participant.bot_id is not null and p.bot_id=v_participant.bot_id)
    for update;

    if not found or v_plan.next_cycle_start_season>p_season_number then
      continue;
    end if;

    v_cycle_start:=v_plan.next_cycle_start_season;
    if exists (
      select 1 from public.competition_injury_schedule s
      where s.plan_id=v_plan.id and s.cycle_start_season=v_cycle_start
    ) then
      update public.competition_injury_plans
      set next_cycle_start_season=v_cycle_start+3,updated_at=now()
      where id=v_plan.id;
      continue;
    end if;

    v_start_abs:=greatest((p_season_number-1)*20+p_week_number,(v_cycle_start-1)*20+1);
    v_end_abs:=(v_cycle_start+2)*20;
    if v_start_abs>v_end_abs then
      update public.competition_injury_plans
      set next_cycle_start_season=v_cycle_start+3,updated_at=now()
      where id=v_plan.id;
      continue;
    end if;

    v_event_types:=array['ankle_sprain','ankle_sprain','quadriceps_strain'];
    v_acl_added:=0;
    if v_plan.acl_scheduled_occurrences<v_plan.acl_target_occurrences then
      v_event_types:=array_append(v_event_types,'acl_tear');
      v_acl_added:=1;
    end if;

    for v_event_index in 1..array_length(v_event_types,1) loop
      v_event_type:=v_event_types[v_event_index];
      v_absence:=case v_event_type
        when 'ankle_sprain' then 1
        when 'quadriceps_strain' then 2
        else 4
      end;
      v_occurrence:=case v_event_type
        when 'ankle_sprain' then
          (select count(*)::smallint+1 from public.competition_injury_schedule s
           where s.plan_id=v_plan.id and s.injury_type='ankle_sprain'
             and s.cycle_start_season=v_cycle_start)
        when 'quadriceps_strain' then 1
        else v_plan.acl_scheduled_occurrences+1
      end;

      v_available:=false;
      for v_attempt in 1..1000 loop
        v_candidate_abs:=v_start_abs+floor(random()*(v_end_abs-v_start_abs+1))::integer;

        select not exists (
          select 1
          from public.competition_injury_schedule s
          where s.status in ('scheduled','active')
            and ((v_plan.player_id is not null and s.player_id=v_plan.player_id)
              or (v_plan.bot_id is not null and s.bot_id=v_plan.bot_id))
            and not (
              v_candidate_abs >= ((s.season_number-1)*20+s.week_number+s.absence_weekends)
              or ((s.season_number-1)*20+s.week_number) >= v_candidate_abs+v_absence
            )
        ) into v_available;

        if v_available then exit; end if;
      end loop;

      if not v_available then
        raise exception 'Nie udało się rozmieścić kontuzji bez nakładania okresów absencji (plan %).',v_plan.id;
      end if;

      v_candidate_season:=((v_candidate_abs-1)/20)+1;
      v_candidate_week:=mod(v_candidate_abs-1,20)::smallint+1;

      insert into public.competition_injury_schedule
        (plan_id,player_id,bot_id,injury_type,cycle_start_season,occurrence_number,
         season_number,week_number,absence_weekends,morale_change,form_change)
      values
        (v_plan.id,v_plan.player_id,v_plan.bot_id,v_event_type,v_cycle_start,v_occurrence,
         v_candidate_season,v_candidate_week,v_absence,
         case v_event_type when 'ankle_sprain' then -1.00
           when 'quadriceps_strain' then -2.00 else -3.00 end,
         case v_event_type when 'ankle_sprain' then -1.00
           when 'quadriceps_strain' then -2.00 else -3.00 end);

      v_scheduled:=v_scheduled+1;
    end loop;

    update public.competition_injury_plans
    set next_cycle_start_season=v_cycle_start+3,
        acl_scheduled_occurrences=acl_scheduled_occurrences+v_acl_added,
        updated_at=now()
    where id=v_plan.id;
  end loop;

  return v_scheduled;
end;
$function$;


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

  v_current_abs:=(v_season_number-1)*20+v_week_number;

  for v_injury in
    select s.*
    from public.competition_injury_schedule s
    where s.status='active'
      and ((s.return_season_number-1)*20+s.return_week_number)<=v_current_abs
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
      and (s.season_number-1)*20+s.week_number<=v_current_abs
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
    v_return_season:=((v_return_abs-1)/20)+1;
    v_return_week:=mod(v_return_abs-1,20)::smallint+1;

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
$function$;


CREATE OR REPLACE FUNCTION public.mark_injured_competition_entries()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.participant_player_id is not null and exists (
    select 1 from public.players p
    where p.id=new.participant_player_id and p.injury_type is not null
  ) then
    new.entry_status:='injured';
  elsif new.participant_bot_id is not null and exists (
    select 1 from public.competition_bots b
    where b.id=new.participant_bot_id and b.injury_type is not null
  ) then
    new.entry_status:='injured';
  end if;
  return new;
end;
$function$;


CREATE OR REPLACE FUNCTION public.skip_injured_weekend_form()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_player_id bigint;
  v_bot_id bigint;
begin
  select player_id,bot_id into v_player_id,v_bot_id
  from public.competition_roster
  where id=new.roster_entry_id;

  if v_player_id is not null and exists (
    select 1 from public.players p where p.id=v_player_id and p.injury_type is not null
  ) then
    return null;
  end if;
  if v_bot_id is not null and exists (
    select 1 from public.competition_bots b where b.id=v_bot_id and b.injury_type is not null
  ) then
    return null;
  end if;
  return new;
end;
$function$;


CREATE OR REPLACE FUNCTION public.protect_injured_player_training()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if old.injury_type is not null then
    new.skill_technique:=old.skill_technique;
    new.skill_takeoff:=old.skill_takeoff;
    new.skill_landing:=old.skill_landing;
    new.skill_condition:=old.skill_condition;
    new.training_technique_step:=old.training_technique_step;
    new.training_takeoff_step:=old.training_takeoff_step;
    new.training_landing_step:=old.training_landing_step;
    new.training_condition_step:=old.training_condition_step;
    new.training_last_date:=old.training_last_date;
    new.training_last_skill:=old.training_last_skill;
    new.training_last_at:=old.training_last_at;
    new.training_selected_skill:=old.training_selected_skill;
    new.training_selected_at:=old.training_selected_at;
  end if;
  return new;
end;
$function$;


CREATE OR REPLACE FUNCTION public.protect_injured_bot_training()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if old.injury_type is not null then
    new.skill_technique:=old.skill_technique;
    new.skill_takeoff:=old.skill_takeoff;
    new.skill_landing:=old.skill_landing;
    new.skill_condition:=old.skill_condition;
    new.training_technique_step:=old.training_technique_step;
    new.training_takeoff_step:=old.training_takeoff_step;
    new.training_landing_step:=old.training_landing_step;
    new.training_condition_step:=old.training_condition_step;
    new.training_last_date:=old.training_last_date;
    new.training_last_skill:=old.training_last_skill;
  end if;
  return new;
end;
$function$;


drop trigger if exists trg_mark_injured_competition_entries on public.competition_event_entries;
create trigger trg_mark_injured_competition_entries
before insert on public.competition_event_entries
for each row execute function public.mark_injured_competition_entries();

drop trigger if exists trg_skip_injured_weekend_form on public.competition_weekend_form;
create trigger trg_skip_injured_weekend_form
before insert on public.competition_weekend_form
for each row execute function public.skip_injured_weekend_form();

drop trigger if exists trg_protect_injured_player_training on public.players;
create trigger trg_protect_injured_player_training
before update of skill_technique,skill_takeoff,skill_landing,skill_condition,
  training_technique_step,training_takeoff_step,training_landing_step,training_condition_step,
  training_last_date,training_last_skill,training_last_at,training_selected_skill,training_selected_at
on public.players for each row execute function public.protect_injured_player_training();

drop trigger if exists trg_protect_injured_bot_training on public.competition_bots;
create trigger trg_protect_injured_bot_training
before update of skill_technique,skill_takeoff,skill_landing,skill_condition,
  training_technique_step,training_takeoff_step,training_landing_step,training_condition_step,
  training_last_date,training_last_skill
on public.competition_bots for each row execute function public.protect_injured_bot_training();

revoke all on function public.ensure_competition_injury_schedule(integer,smallint) from public,anon,authenticated,service_role;
revoke all on function public.process_weekly_injuries(date) from public,anon,authenticated;
grant execute on function public.process_weekly_injuries(date) to service_role;
revoke all on function public.mark_injured_competition_entries() from public,anon,authenticated,service_role;
revoke all on function public.skip_injured_weekend_form() from public,anon,authenticated,service_role;
revoke all on function public.protect_injured_player_training() from public,anon,authenticated,service_role;
revoke all on function public.protect_injured_bot_training() from public,anon,authenticated,service_role;

do $$
begin
  if not exists(select 1 from cron.job where jobname='pixel-ski-weekly-injuries') then
    perform cron.schedule('pixel-ski-weekly-injuries','* * * * *',$cron$
      select public.process_weekly_injuries((now() at time zone 'Europe/Warsaw')::date)
      where extract(isodow from now() at time zone 'Europe/Warsaw')=1;
    $cron$);
  end if;
end $$;
