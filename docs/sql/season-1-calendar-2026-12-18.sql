-- Roboczy kalendarz sezonu 1: 15 weekendów, 18.12.2026–28.03.2027.
-- Wszystkie wydarzenia o 16:00 czasu Europe/Warsaw.

begin;

update public.competition_seasons
set starts_on = date '2026-12-18',
    ends_on = date '2027-03-28',
    updated_at = now()
where season_number = 1 and status = 'setup';

insert into public.competition_events
  (season_id, week_number, event_type, scheduled_at, start_time, status)
select s.id, w.week_number::smallint, e.event_type,
  ((date '2026-12-18' + ((w.week_number - 1) * 7) + e.day_offset)::timestamp + time '16:00')
    at time zone 'Europe/Warsaw',
  time '16:00', 'scheduled'
from public.competition_seasons s
cross join generate_series(1,15) as w(week_number)
cross join (values
  ('qualification'::text,0),('saturday'::text,1),('sunday'::text,2)
) as e(event_type,day_offset)
where s.season_number=1 and s.status='setup'
on conflict (season_id,week_number,event_type) do nothing;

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

commit;

-- 45 wydarzeń: 15 kwalifikacji + 30 konkursów.
-- Dwa weekendy lotów: Vikersund K-200 i Planica K-185.
-- Jeden weekend na K-90: Hakuba.
-- Pauza po sezonie: 14 dni; aktualizacja wieku dopiero po jej zakończeniu.
