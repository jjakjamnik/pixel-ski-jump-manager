-- Roboczy kalendarz sezonu 1: start 18.12.2026.
-- Idempotentny seed: nie nadpisuje ręcznie ustawionych terminów ani istniejących wydarzeń.
-- Wszystkie terminy to 16:00 czasu Europe/Warsaw.

begin;

update public.competition_seasons
set starts_on = date '2026-12-18',
    ends_on = date '2027-05-02',
    updated_at = now()
where season_number = 1
  and status = 'setup';

insert into public.competition_events
  (season_id, week_number, event_type, scheduled_at, start_time, status)
select
  s.id,
  w.week_number::smallint,
  e.event_type,
  ((date '2026-12-18'
      + ((w.week_number - 1) * 7)
      + e.day_offset)::timestamp + time '16:00')
      at time zone 'Europe/Warsaw',
  time '16:00',
  'scheduled'
from public.competition_seasons s
cross join generate_series(1, 20) as w(week_number)
cross join (values
  ('qualification'::text, 0),
  ('saturday'::text, 1),
  ('sunday'::text, 2)
) as e(event_type, day_offset)
where s.season_number = 1
  and s.status = 'setup'
on conflict (season_id, week_number, event_type) do nothing;

commit;

-- Oczekiwany wynik: 60 wydarzeń, tydzień 1: 18–20.12.2026,
-- tydzień 20: 30.04–02.05.2027. Miasta, skocznie i punkty K pozostają NULL.
