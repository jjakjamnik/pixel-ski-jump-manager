-- Mechanika 7: morale po zakończeniu całego weekendu.
-- Zmiana morale jest naliczana tylko raz na weekend; wybierany jest najsilniejszy
-- pojedynczy bonus albo kara. Forma pozostaje osobnym etapem.

alter table public.players
  add column if not exists morale numeric(3,2) not null default 5.00;

alter table public.competition_bots
  alter column morale type numeric(3,2) using morale::numeric(3,2);

alter table public.competition_events
  add column if not exists host_country text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'players_morale_range_check'
      and conrelid = 'public.players'::regclass
  ) then
    alter table public.players
      add constraint players_morale_range_check check (morale between 1.00 and 7.00);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'competition_bots_morale_range_check'
      and conrelid = 'public.competition_bots'::regclass
  ) then
    alter table public.competition_bots
      add constraint competition_bots_morale_range_check check (morale between 1.00 and 7.00);
  end if;
end $$;

create table if not exists public.competition_weekend_morale (
  id bigint generated always as identity primary key,
  season_id uuid not null references public.competition_seasons(id) on delete cascade,
  week_number smallint not null,
  roster_entry_id bigint not null references public.competition_roster(id) on delete cascade,
  morale_before numeric(3,2) not null,
  morale_change numeric(4,2) not null,
  morale_after numeric(3,2) not null,
  reason text not null,
  processed_at timestamptz not null default now(),
  unique (season_id, week_number, roster_entry_id),
  check (morale_before between 1.00 and 7.00),
  check (morale_after between 1.00 and 7.00)
);

alter table public.competition_weekend_morale enable row level security;

create or replace function public.process_weekend_morale(p_sunday_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_sunday public.competition_events%rowtype;
  v_friday_id uuid;
  v_saturday_id uuid;
  v_host_country text;
  v_inserted integer := 0;
begin
  select * into v_sunday
  from public.competition_events
  where id = p_sunday_event_id
  for update;

  if not found then
    raise exception 'Nie znaleziono niedzielnego wydarzenia.';
  end if;

  if v_sunday.event_type <> 'sunday' then
    raise exception 'Morale można rozliczyć wyłącznie po niedzielnym konkursie.';
  end if;

  if v_sunday.status <> 'completed' then
    return jsonb_build_object('status', 'not_ready', 'reason', 'sunday_not_completed');
  end if;

  select id into v_friday_id
  from public.competition_events
  where season_id = v_sunday.season_id
    and week_number = v_sunday.week_number
    and event_type = 'qualification';

  select e.id, coalesce(e.host_country, v_sunday.host_country, q.host_country)
    into v_saturday_id, v_host_country
  from public.competition_events e
  left join public.competition_events q
    on q.season_id = e.season_id and q.week_number = e.week_number and q.event_type = 'qualification'
  where e.season_id = v_sunday.season_id
    and e.week_number = v_sunday.week_number
    and e.event_type = 'saturday';

  if v_friday_id is null or v_saturday_id is null then
    return jsonb_build_object('status', 'not_ready', 'reason', 'weekend_events_missing');
  end if;

  if exists (
    select 1
    from public.competition_events e
    where e.id in (v_friday_id, v_saturday_id, v_sunday.id)
      and e.status <> 'completed'
  ) then
    return jsonb_build_object('status', 'not_ready', 'reason', 'weekend_not_fully_completed');
  end if;

  with roster as (
    select
      r.id as roster_entry_id,
      r.player_id,
      r.bot_id,
      coalesce(p.nationality, b.nationality) as nationality,
      coalesce(p.morale, b.morale, 5.00)::numeric(3,2) as morale
    from public.competition_roster r
    left join public.players p on p.id = r.player_id
    left join public.competition_bots b on b.id = r.bot_id
    where r.season_id = v_sunday.season_id
  ),
  qualification as (
    select
      ee.roster_entry_id,
      jr.place,
      ee.entry_status
    from public.competition_event_entries ee
    left join public.competition_rounds cr
      on cr.event_id = ee.event_id and cr.round_number = 1
    left join public.competition_jump_results jr
      on jr.round_id = cr.id and jr.event_entry_id = ee.id
    where ee.event_id = v_friday_id
  ),
  weekend_events as (
    select v_saturday_id as event_id, 'saturday'::text as event_type
    union all
    select v_sunday.id, 'sunday'::text
  ),
  weekend_places as (
    select
      ee.roster_entry_id,
      we.event_type,
      ee.entry_status,
      coalesce(final_result.place, first_result.place) as place
    from weekend_events we
    join public.competition_event_entries ee on ee.event_id = we.event_id
    left join lateral (
      select jr.place
      from public.competition_rounds cr
      join public.competition_jump_results jr on jr.round_id = cr.id
      where cr.event_id = we.event_id
        and cr.round_number = 2
        and jr.event_entry_id = ee.id
      limit 1
    ) final_result on true
    left join lateral (
      select jr.place
      from public.competition_rounds cr
      join public.competition_jump_results jr on jr.round_id = cr.id
      where cr.event_id = we.event_id
        and cr.round_number = 1
        and jr.event_entry_id = ee.id
      limit 1
    ) first_result on true
  ),
  previous_places as (
    select
      wp.roster_entry_id,
      wp.event_type,
      wp.entry_status,
      wp.place,
      previous_result.place as previous_place
    from weekend_places wp
    left join lateral (
      select coalesce(final_result.place, first_result.place) as place
      from public.competition_events previous_event
      join public.competition_event_entries previous_entry
        on previous_entry.event_id = previous_event.id
       and previous_entry.roster_entry_id = wp.roster_entry_id
      left join lateral (
        select jr.place
        from public.competition_rounds cr
        join public.competition_jump_results jr on jr.round_id = cr.id
        where cr.event_id = previous_event.id
          and cr.round_number = 2
          and jr.event_entry_id = previous_entry.id
        limit 1
      ) final_result on true
      left join lateral (
        select jr.place
        from public.competition_rounds cr
        join public.competition_jump_results jr on jr.round_id = cr.id
        where cr.event_id = previous_event.id
          and cr.round_number = 1
          and jr.event_entry_id = previous_entry.id
        limit 1
      ) first_result on true
      where previous_event.season_id = v_sunday.season_id
        and previous_event.event_type = wp.event_type
        and previous_event.week_number < v_sunday.week_number
        and previous_event.status = 'completed'
      order by previous_event.week_number desc
      limit 1
    ) previous_result on true
  ),
  candidates as (
    select q.roster_entry_id, 0.50::numeric as change, 'qualification_win'::text as reason
    from qualification q
    where q.place = 1

    union all

    select q.roster_entry_id, (-0.75)::numeric, 'qualification_missed'
    from qualification q
    where q.entry_status = 'eliminated' and q.place > 50

    union all

    select wp.roster_entry_id, 1.00::numeric, 'competition_win'
    from weekend_places wp
    where wp.place = 1

    union all

    select wp.roster_entry_id, (-0.50)::numeric, 'competition_top_30_missed'
    from weekend_places wp
    where wp.entry_status = 'eliminated'

    union all

    select pp.roster_entry_id,
      (pp.previous_place - pp.place) * 0.25,
      case when pp.place < pp.previous_place then 'place_improved' else 'place_dropped' end
    from previous_places pp
    where pp.place is not null
      and pp.previous_place is not null
      and pp.place <> pp.previous_place

    union all

    select r.roster_entry_id, 0.25::numeric, 'home_country_start'
    from roster r
    where v_host_country is not null
      and lower(trim(r.nationality)) = lower(trim(v_host_country))
  ),
  selected as (
    select distinct on (c.roster_entry_id)
      c.roster_entry_id,
      c.change,
      c.reason
    from candidates c
    order by c.roster_entry_id, abs(c.change) desc, c.change desc, c.reason
  ),
  computed as (
    select
      r.roster_entry_id,
      r.player_id,
      r.bot_id,
      r.morale as morale_before,
      coalesce(s.change, 0.00)::numeric(4,2) as morale_change,
      greatest(1.00, least(7.00, r.morale + coalesce(s.change, 0.00)))::numeric(3,2) as morale_after,
      coalesce(s.reason, 'no_change') as reason
    from roster r
    left join selected s on s.roster_entry_id = r.roster_entry_id
  ),
  inserted as (
    insert into public.competition_weekend_morale
      (season_id, week_number, roster_entry_id, morale_before, morale_change, morale_after, reason)
    select
      v_sunday.season_id,
      v_sunday.week_number,
      c.roster_entry_id,
      c.morale_before,
      c.morale_change,
      c.morale_after,
      c.reason
    from computed c
    on conflict (season_id, week_number, roster_entry_id) do nothing
    returning roster_entry_id, morale_after
  ),
  updated_players as (
    update public.players p
    set morale = i.morale_after, updated_at = now()
    from inserted i
    join public.competition_roster r on r.id = i.roster_entry_id
    where r.player_id = p.id
    returning p.id
  ),
  updated_bots as (
    update public.competition_bots b
    set morale = i.morale_after, updated_at = now()
    from inserted i
    join public.competition_roster r on r.id = i.roster_entry_id
    where r.bot_id = b.id
    returning b.id
  )
  select count(*) into v_inserted from inserted;

  return jsonb_build_object(
    'status', case when v_inserted > 0 then 'processed' else 'already_processed' end,
    'season_id', v_sunday.season_id,
    'week_number', v_sunday.week_number,
    'participants_processed', v_inserted
  );
end;
$function$;

create or replace function public.on_sunday_competition_completed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_sunday_id uuid;
begin
  if new.status = 'completed' and old.status is distinct from new.status then
    if new.event_type = 'sunday' then
      v_sunday_id := new.id;
    else
      select e.id into v_sunday_id
      from public.competition_events e
      where e.season_id = new.season_id
        and e.week_number = new.week_number
        and e.event_type = 'sunday'
        and e.status = 'completed';
    end if;

    if v_sunday_id is not null then
      perform public.process_weekend_morale(v_sunday_id);
    end if;
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_process_weekend_morale on public.competition_events;
create trigger trg_process_weekend_morale
after update of status on public.competition_events
for each row
execute function public.on_sunday_competition_completed();

revoke all on function public.process_weekend_morale(uuid) from public, anon, authenticated;
revoke all on function public.on_sunday_competition_completed() from public, anon, authenticated;
grant execute on function public.process_weekend_morale(uuid) to service_role;
