alter table public.players
  add column if not exists form_level text not null default 'medium';

alter table public.competition_bots
  alter column form_level set default 'medium';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='players_form_level_check'
      and conrelid='public.players'::regclass
  ) then
    alter table public.players
      add constraint players_form_level_check
      check (form_level in ('high','medium','low'));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname='competition_bots_form_level_check'
      and conrelid='public.competition_bots'::regclass
  ) then
    alter table public.competition_bots
      add constraint competition_bots_form_level_check
      check (form_level in ('high','medium','low'));
  end if;
end $$;

create table if not exists public.competition_weekend_form (
  id bigint generated always as identity primary key,
  season_id uuid not null references public.competition_seasons(id) on delete cascade,
  week_number smallint not null,
  roster_entry_id bigint not null references public.competition_roster(id) on delete cascade,
  form_before text not null check (form_before in ('high','medium','low')),
  form_after text not null check (form_after in ('high','medium','low')),
  recent_places smallint[] not null default '{}',
  average_place numeric(5,2),
  trend text not null check (trend in ('up','down','stable')),
  results_used smallint not null default 0 check (results_used between 0 and 5),
  processed_at timestamptz not null default now(),
  unique (season_id, week_number, roster_entry_id)
);
alter table public.competition_weekend_form enable row level security;

create or replace function public.process_weekend_form(p_sunday_event_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_sunday public.competition_events%rowtype;
  v_friday_id uuid;
  v_saturday_id uuid;
  v_inserted integer := 0;
begin
  select * into v_sunday from public.competition_events
  where id=p_sunday_event_id for update;
  if not found then raise exception 'Nie znaleziono niedzielnego wydarzenia.'; end if;
  if v_sunday.event_type<>'sunday' then raise exception 'Formę można rozliczyć wyłącznie po niedzielnym konkursie.'; end if;
  if v_sunday.status<>'completed' then return jsonb_build_object('status','not_ready','reason','sunday_not_completed'); end if;

  select id into v_friday_id from public.competition_events
  where season_id=v_sunday.season_id and week_number=v_sunday.week_number and event_type='qualification';
  select id into v_saturday_id from public.competition_events
  where season_id=v_sunday.season_id and week_number=v_sunday.week_number and event_type='saturday';
  if v_friday_id is null or v_saturday_id is null then
    return jsonb_build_object('status','not_ready','reason','weekend_events_missing');
  end if;
  if exists (select 1 from public.competition_events e
    where e.id in (v_friday_id,v_saturday_id,v_sunday.id) and e.status<>'completed') then
    return jsonb_build_object('status','not_ready','reason','weekend_not_fully_completed');
  end if;

  with roster as (
    select r.id roster_entry_id,r.player_id,r.bot_id,
      coalesce(p.form_level,b.form_level,'medium') form_before
    from public.competition_roster r
    left join public.players p on p.id=r.player_id
    left join public.competition_bots b on b.id=r.bot_id
    where r.season_id=v_sunday.season_id
  ),
  contest_results as (
    select ee.roster_entry_id,e.week_number,
      case when e.event_type='saturday' then 1 else 2 end day_order,
      coalesce(final_result.place,first_result.place)::smallint place
    from public.competition_events e
    join public.competition_event_entries ee on ee.event_id=e.id
    left join lateral (
      select jr.place from public.competition_rounds cr
      join public.competition_jump_results jr on jr.round_id=cr.id
      where cr.event_id=e.id and cr.round_number=2 and jr.event_entry_id=ee.id limit 1
    ) final_result on true
    left join lateral (
      select jr.place from public.competition_rounds cr
      join public.competition_jump_results jr on jr.round_id=cr.id
      where cr.event_id=e.id and cr.round_number=1 and jr.event_entry_id=ee.id limit 1
    ) first_result on true
    where e.season_id=v_sunday.season_id and e.week_number<=v_sunday.week_number
      and e.event_type in ('saturday','sunday') and e.status='completed'
      and coalesce(final_result.place,first_result.place) is not null
  ),
  recent_stats as (
    select r.roster_entry_id,r.player_id,r.bot_id,r.form_before,
      coalesce(recent.recent_places,'{}'::smallint[]) recent_places,recent.average_place
    from roster r
    left join lateral (
      select array_agg(last_results.place order by last_results.week_number,last_results.day_order)::smallint[] recent_places,
        avg(last_results.place)::numeric(5,2) average_place
      from (
        select cr.week_number,cr.day_order,cr.place from contest_results cr
        where cr.roster_entry_id=r.roster_entry_id
        order by cr.week_number desc,cr.day_order desc limit 5
      ) last_results
    ) recent on true
  ),
  trended as (
    select rs.*,
      case
        when cardinality(rs.recent_places)>=4
          and rs.recent_places[cardinality(rs.recent_places)-3]>rs.recent_places[cardinality(rs.recent_places)-2]
          and rs.recent_places[cardinality(rs.recent_places)-2]>rs.recent_places[cardinality(rs.recent_places)-1]
          and rs.recent_places[cardinality(rs.recent_places)-1]>rs.recent_places[cardinality(rs.recent_places)] then 'up'
        when cardinality(rs.recent_places)>=4
          and rs.recent_places[cardinality(rs.recent_places)-3]<rs.recent_places[cardinality(rs.recent_places)-2]
          and rs.recent_places[cardinality(rs.recent_places)-2]<rs.recent_places[cardinality(rs.recent_places)-1]
          and rs.recent_places[cardinality(rs.recent_places)-1]<rs.recent_places[cardinality(rs.recent_places)] then 'down'
        else 'stable'
      end trend,
      case when rs.average_place is null then 2 when rs.average_place<=17 then 3
        when rs.average_place>=34 then 1 else 2 end base_level
    from recent_stats rs
  ),
  computed as (
    select t.roster_entry_id,t.player_id,t.bot_id,t.form_before,t.recent_places,t.average_place,t.trend,
      case when t.trend='up' then least(3,t.base_level+1)
        when t.trend='down' then greatest(1,t.base_level-1) else t.base_level end final_level
    from trended t
  ),
  inserted as (
    insert into public.competition_weekend_form
      (season_id,week_number,roster_entry_id,form_before,form_after,recent_places,average_place,trend,results_used)
    select v_sunday.season_id,v_sunday.week_number,c.roster_entry_id,c.form_before,
      case c.final_level when 3 then 'high' when 2 then 'medium' else 'low' end,
      c.recent_places,c.average_place,c.trend,cardinality(c.recent_places)::smallint
    from computed c on conflict (season_id,week_number,roster_entry_id) do nothing
    returning roster_entry_id,form_after
  ),
  updated_players as (
    update public.players p set form_level=i.form_after,updated_at=now()
    from inserted i join public.competition_roster r on r.id=i.roster_entry_id
    where r.player_id=p.id returning p.id
  ),
  updated_bots as (
    update public.competition_bots b set form_level=i.form_after,updated_at=now()
    from inserted i join public.competition_roster r on r.id=i.roster_entry_id
    where r.bot_id=b.id returning b.id
  )
  select count(*) into v_inserted from inserted;

  return jsonb_build_object('status',case when v_inserted>0 then 'processed' else 'already_processed' end,
    'season_id',v_sunday.season_id,'week_number',v_sunday.week_number,'participants_processed',v_inserted);
end;
$function$;

create or replace function public.on_competition_event_form_update()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare v_sunday_id uuid;
begin
  if new.status='completed' and old.status is distinct from new.status then
    if new.event_type='sunday' then
      v_sunday_id:=new.id;
    else
      select e.id into v_sunday_id from public.competition_events e
      where e.season_id=new.season_id and e.week_number=new.week_number
        and e.event_type='sunday' and e.status='completed';
    end if;
    if v_sunday_id is not null then perform public.process_weekend_form(v_sunday_id); end if;
  end if;
  return new;
end;
$function$;

drop trigger if exists trg_process_weekend_form on public.competition_events;
create trigger trg_process_weekend_form after update of status on public.competition_events
for each row execute function public.on_competition_event_form_update();

revoke all on function public.process_weekend_form(uuid) from public,anon,authenticated;
revoke all on function public.on_competition_event_form_update() from public,anon,authenticated;
grant execute on function public.process_weekend_form(uuid) to service_role;
