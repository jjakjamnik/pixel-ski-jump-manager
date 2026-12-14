CREATE OR REPLACE FUNCTION public.process_weekly_bot_training(p_training_date date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_values numeric[] := array[
    0.50,1.00,1.50,2.00,2.50,3.00,3.50,4.00,4.50,5.00,
    5.33,5.66,6.00,6.33,6.66,7.00,7.33,7.66,8.00,8.33,
    8.66,9.00,9.33,9.66,10.00,10.25,10.50,10.75,11.00,11.25,
    11.50,11.75,12.00,12.25,12.50,12.75,13.00,13.25,13.50,13.75,
    14.00,14.25,14.50,14.75,15.00,15.20,15.40,15.60,15.80,16.00,
    16.20,16.40,16.60,16.80,17.00,17.20,17.40,17.60,17.80,18.00,
    18.20,18.40,18.60,18.80,19.00,19.20,19.40,19.60,19.80,20.00
  ];
  r record;
  v_cap numeric;
  v_efficiency numeric;
  v_skill_name text;
  v_step integer;
  v_current numeric;
  v_delta numeric;
  v_new_skill numeric;
  v_available text[];
  v_index integer;
  v_processed integer := 0;
begin
  if p_training_date is null then
    raise exception 'Data treningu botów jest wymagana.';
  end if;

  for r in
    select b.*
    from public.competition_bots b
    join public.competition_roster cr on cr.bot_id = b.id
    join public.competition_seasons s on s.id = cr.season_id
    where s.status = 'running'
      and b.is_active = true
      and b.injury_type is null
      and b.training_last_date is distinct from p_training_date
    for update of b
  loop
    v_cap := case
      when r.age <= 18 then 8
      when r.age = 19 then 9
      when r.age = 20 then 10
      when r.age = 21 then 11
      when r.age = 22 then 12
      when r.age = 23 then 14
      when r.age = 24 then 15
      when r.age = 25 then 16
      when r.age = 26 then 17
      when r.age <= 28 then 18
      when r.age = 29 then 17
      when r.age = 30 then 16
      when r.age = 31 then 15
      when r.age = 32 then 14
      else 13
    end;

    v_efficiency := case
      when r.age between 15 and 18 then 1.00
      when r.age between 19 and 22 then 0.90
      when r.age between 23 and 26 then 0.80
      when r.age between 27 and 30 then 0.70
      when r.age between 31 and 34 then 0.60
      when r.age between 35 and 38 then 0.50
      else 0.40
    end;

    v_available := array_remove(array[
      case when r.skill_technique < v_cap and r.training_technique_step < 70 then 'technique' end,
      case when r.skill_takeoff < v_cap and r.training_takeoff_step < 70 then 'takeoff' end,
      case when r.skill_landing < v_cap and r.training_landing_step < 70 then 'landing' end,
      case when r.skill_condition < v_cap and r.training_condition_step < 70 then 'condition' end
    ]::text[], null);

    if coalesce(array_length(v_available,1),0) = 0 then
      update public.competition_bots
      set training_last_date = p_training_date,
          training_last_skill = null,
          updated_at = now()
      where id = r.id;
      continue;
    end if;

    v_index := floor(random() * array_length(v_available,1))::integer + 1;
    v_skill_name := v_available[v_index];

    v_step := case v_skill_name
      when 'technique' then r.training_technique_step
      when 'takeoff' then r.training_takeoff_step
      when 'landing' then r.training_landing_step
      when 'condition' then r.training_condition_step
    end;

    v_current := case v_skill_name
      when 'technique' then r.skill_technique
      when 'takeoff' then r.skill_takeoff
      when 'landing' then r.skill_landing
      when 'condition' then r.skill_condition
    end;

    v_delta := v_values[v_step + 1] - case when v_step = 0 then 0 else v_values[v_step] end;
    v_new_skill := least(v_cap, v_current + v_delta * v_efficiency);

    update public.competition_bots
    set skill_technique = case when v_skill_name='technique' then v_new_skill else skill_technique end,
        skill_takeoff = case when v_skill_name='takeoff' then v_new_skill else skill_takeoff end,
        skill_landing = case when v_skill_name='landing' then v_new_skill else skill_landing end,
        skill_condition = case when v_skill_name='condition' then v_new_skill else skill_condition end,
        training_technique_step = training_technique_step + case when v_skill_name='technique' then 1 else 0 end,
        training_takeoff_step = training_takeoff_step + case when v_skill_name='takeoff' then 1 else 0 end,
        training_landing_step = training_landing_step + case when v_skill_name='landing' then 1 else 0 end,
        training_condition_step = training_condition_step + case when v_skill_name='condition' then 1 else 0 end,
        training_last_date = p_training_date,
        training_last_skill = v_skill_name,
        updated_at = now()
    where id = r.id;

    v_processed := v_processed + 1;
  end loop;

  return v_processed;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_weekly_player_training()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_local timestamp without time zone := now() at time zone 'Europe/Warsaw';
  v_due_at timestamptz;
  v_values numeric[] := array[
    0.50,1.00,1.50,2.00,2.50,3.00,3.50,4.00,4.50,5.00,
    5.33,5.66,6.00,6.33,6.66,7.00,7.33,7.66,8.00,8.33,
    8.66,9.00,9.33,9.66,10.00,10.25,10.50,10.75,11.00,11.25,
    11.50,11.75,12.00,12.25,12.50,12.75,13.00,13.25,13.50,13.75,
    14.00,14.25,14.50,14.75,15.00,15.20,15.40,15.60,15.80,16.00,
    16.20,16.40,16.60,16.80,17.00,17.20,17.40,17.60,17.80,18.00,
    18.20,18.40,18.60,18.80,19.00,19.20,19.40,19.60,19.80,20.00
  ];
  r record;
  v_step integer;
  v_delta numeric;
  v_efficiency numeric;
  v_new_skill numeric;
  v_processed integer := 0;
begin
  if extract(isodow from v_local) <> 3 or v_local::time < time '03:00' then
    return 0;
  end if;

  v_due_at := (v_local::date + time '03:00') at time zone 'Europe/Warsaw';

  for r in
    select *
    from public.players
    where training_selected_skill is not null
      and training_selected_at <= v_due_at
      and injury_type is null
      and training_last_date is distinct from v_local::date
    for update
  loop
    v_step := case r.training_selected_skill
      when 'technique' then r.training_technique_step
      when 'takeoff' then r.training_takeoff_step
      when 'landing' then r.training_landing_step
      when 'condition' then r.training_condition_step
    end;

    if v_step < 70 then
      v_delta := v_values[v_step + 1] - case when v_step = 0 then 0 else v_values[v_step] end;
      v_efficiency := case
        when r.age between 15 and 18 then 1.00
        when r.age between 19 and 22 then 0.90
        when r.age between 23 and 26 then 0.80
        when r.age between 27 and 30 then 0.70
        when r.age between 31 and 34 then 0.60
        when r.age between 35 and 38 then 0.50
        else 0.40
      end;
      v_new_skill := case r.training_selected_skill
        when 'technique' then r.skill_technique
        when 'takeoff' then r.skill_takeoff
        when 'landing' then r.skill_landing
        when 'condition' then r.skill_condition
      end + (v_delta * v_efficiency);

      update public.players
      set
        skill_technique = case when r.training_selected_skill = 'technique' then v_new_skill else skill_technique end,
        skill_takeoff = case when r.training_selected_skill = 'takeoff' then v_new_skill else skill_takeoff end,
        skill_landing = case when r.training_selected_skill = 'landing' then v_new_skill else skill_landing end,
        skill_condition = case when r.training_selected_skill = 'condition' then v_new_skill else skill_condition end,
        training_technique_step = training_technique_step + case when r.training_selected_skill = 'technique' then 1 else 0 end,
        training_takeoff_step = training_takeoff_step + case when r.training_selected_skill = 'takeoff' then 1 else 0 end,
        training_landing_step = training_landing_step + case when r.training_selected_skill = 'landing' then 1 else 0 end,
        training_condition_step = training_condition_step + case when r.training_selected_skill = 'condition' then 1 else 0 end,
        training_last_date = v_local::date,
        training_last_skill = r.training_selected_skill,
        training_last_at = now(),
        training_selected_skill = null
      where id = r.id;
      v_processed := v_processed + 1;
    else
      update public.players
      set training_last_date = v_local::date,
          training_last_skill = r.training_selected_skill,
          training_last_at = now(),
          training_selected_skill = null
      where id = r.id;
    end if;
  end loop;

  return v_processed;
end;
$function$;