alter table public.competition_event_entries
  add column if not exists participant_player_id bigint references public.players(id) on delete set null,
  add column if not exists participant_bot_id bigint references public.competition_bots(id) on delete set null;

create table if not exists public.competition_finance_transactions (
  id bigint generated always as identity primary key,
  season_id uuid not null references public.competition_seasons(id) on delete cascade,
  week_number smallint not null,
  event_id uuid not null references public.competition_events(id) on delete cascade,
  event_entry_id bigint not null unique references public.competition_event_entries(id) on delete cascade,
  player_id bigint not null references public.players(id) on delete cascade,
  transaction_type text not null check (transaction_type='competition_prize'),
  amount bigint not null check (amount>=0),
  description text not null,
  created_at timestamptz not null default now()
);
alter table public.competition_finance_transactions enable row level security;

create or replace function public.prepare_competition_event(p_event_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare
  v_event public.competition_events%rowtype;
  v_qualification_event_id uuid;
  v_inserted integer:=0;
  v_existing integer:=0;
begin
  select e.* into v_event from public.competition_events e where e.id=p_event_id for update;
  if not found then raise exception 'Nie znaleziono wydarzenia.'; end if;
  select count(*) into v_existing from public.competition_event_entries ee where ee.event_id=p_event_id;
  if v_existing>0 then return v_existing; end if;
  if v_event.status<>'scheduled' then raise exception 'Można przygotować wyłącznie zaplanowane wydarzenie bez listy startowej.'; end if;

  if v_event.event_type='qualification' then
    insert into public.competition_event_entries
      (event_id,roster_entry_id,start_number,participant_player_id,participant_bot_id)
    select p_event_id,r.id,row_number() over(order by r.slot_number)::smallint,r.player_id,r.bot_id
    from public.competition_roster r where r.season_id=v_event.season_id;
  else
    select e.id into v_qualification_event_id from public.competition_events e
    where e.season_id=v_event.season_id and e.week_number=v_event.week_number
      and e.event_type='qualification' and e.status='completed';
    if v_qualification_event_id is null then raise exception 'Najpierw muszą zostać zakończone kwalifikacje tego weekendu.'; end if;
    insert into public.competition_event_entries
      (event_id,roster_entry_id,start_number,participant_player_id,participant_bot_id)
    select p_event_id,q.roster_entry_id,
      row_number() over(order by q.qualification_place,q.start_number)::smallint,r.player_id,r.bot_id
    from public.competition_event_entries q
    join public.competition_roster r on r.id=q.roster_entry_id
    where q.event_id=v_qualification_event_id and q.entry_status='qualified';
  end if;

  get diagnostics v_inserted=row_count;
  if v_event.event_type='qualification' and v_inserted<>72 then
    raise exception 'Kwalifikacje wymagają dokładnie 72 slotów; znaleziono %.',v_inserted;
  end if;
  if v_event.event_type in ('saturday','sunday') and v_inserted<50 then
    raise exception 'Konkurs wymaga co najmniej 50 zakwalifikowanych zawodników; znaleziono %.',v_inserted;
  end if;
  insert into public.competition_rounds(event_id,round_number)
  values(p_event_id,1) on conflict(event_id,round_number) do nothing;
  return v_inserted;
end;
$function$;

create or replace function public.process_weekly_competition_finances(
  p_current_date date default (now() at time zone 'Europe/Warsaw')::date
)
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
  v_transactions integer:=0;
  v_total_paid bigint:=0;
  v_players_credited integer:=0;
begin
  if extract(isodow from p_current_date)<>1 then
    return jsonb_build_object('status','not_weekly_update','date',p_current_date);
  end if;

  with eligible_entries as (
    select ee.id event_entry_id,ee.participant_player_id player_id,
      e.season_id,e.week_number,e.id event_id,coalesce(sum(jr.prize),0)::bigint amount
    from public.competition_events e
    join public.competition_event_entries ee on ee.event_id=e.id
    left join public.competition_rounds cr on cr.event_id=e.id and cr.round_number=2
    left join public.competition_jump_results jr on jr.round_id=cr.id and jr.event_entry_id=ee.id
    where e.event_type in ('saturday','sunday') and e.status='completed'
      and (e.scheduled_at at time zone 'Europe/Warsaw')::date<p_current_date
      and ee.participant_player_id is not null
    group by ee.id,ee.participant_player_id,e.season_id,e.week_number,e.id
  ),
  inserted as (
    insert into public.competition_finance_transactions
      (season_id,week_number,event_id,event_entry_id,player_id,transaction_type,amount,description)
    select season_id,week_number,event_id,event_entry_id,player_id,'competition_prize',amount,
      case when amount>0 then 'Nagroda za konkurs Pucharu Świata' else 'Rozliczenie konkursu bez nagrody' end
    from eligible_entries
    on conflict(event_entry_id) do nothing
    returning player_id,amount
  ),
  credited as (
    update public.players p set balance=p.balance+paid.total_amount,updated_at=now()
    from (select player_id,sum(amount)::bigint total_amount from inserted group by player_id) paid
    where p.id=paid.player_id returning p.id
  )
  select (select count(*) from inserted),coalesce((select sum(amount) from inserted),0),
    (select count(*) from credited)
  into v_transactions,v_total_paid,v_players_credited;

  return jsonb_build_object('status','processed','date',p_current_date,
    'transactions_created',v_transactions,'total_paid',v_total_paid,'players_credited',v_players_credited);
end;
$function$;

revoke all on function public.process_weekly_competition_finances(date) from public,anon,authenticated;
grant execute on function public.process_weekly_competition_finances(date) to service_role;

do $$
begin
  if not exists(select 1 from cron.job where jobname='pixel-ski-weekly-finances') then
    perform cron.schedule('pixel-ski-weekly-finances','* * * * *',$cron$
      select public.process_weekly_competition_finances((now() at time zone 'Europe/Warsaw')::date)
      where extract(isodow from now() at time zone 'Europe/Warsaw')=1
        and (now() at time zone 'Europe/Warsaw')::time>=time '00:00';
    $cron$);
  end if;
end $$;
