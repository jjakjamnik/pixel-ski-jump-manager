# Status wdrożenia mechanik — 14.12.2026

Praca odbywa się na gałęzi `odbudowa-projektu`. Gałąź `main` pozostaje nietknięta.
Backup przed tym etapem: `backup/przed-wdrozeniem-pozostalych-mechanik-2026-12-13`.

## Stan wdrożenia — aktualizacja 14.12.2026

| Mechanika | Stan |
|---|---|
| 1. Czas gry i harmonogram | Automatyczny scheduler konkursów działa co minutę; uruchamia sezon w dniu startu, przygotowuje wydarzenia, serie i transmisje. |
| 2. Zawodnik | Profil gracza działa. Istniejący profil jest przypisany do slotu rosteru sezonu 1. |
| 3. Potencjał | Wdrożono wspólną skalę 0–20: umiejętności 60%, strój 20%, forma 15%, morale 5%; wynik wpływa na dystans i noty w symulacji skoku. |
| 4. Trening | Trening gracza i botów działa tygodniowo; boty rozwijają losową umiejętność z ograniczeniem wieku. |
| 5. Strój | Zakupy i ważony bonus stroju działają; poziomy wyposażenia botów są przechowywane w bazie. |
| 6. Forma | Poziom high/medium/low jest wyliczany z ostatnich 5 konkursów; forma wpływa na potencjał. Kary zdarzeń do formy nadal wymagają końcowego potwierdzenia sposobu mapowania wartości ułamkowych. |
| 7. Morale | Morale 1–7 jest rozliczane po weekendzie, z historią i blokadą podwójnego naliczenia; wpływa na potencjał. |
| 8. Weekend / Puchar Świata | Roster ma 72 miejsca: aktualnie 1 gracz i 71 botów; 72 boty rezerwowe są poza podstawowym składem, a 12 aktualnie zastępuje kontuzjowanych. |
| 9. Punktacja i konkursy | Silnik automatycznie rozgrywa kwalifikacje oraz obie serie konkursowe; obsługuje remisy, wyniki, punkty PŚ i nagrody. |
| 10. LIVE | Transmisja serwerowa: 60 sekund na skok, etapowe ujawnianie wyniku i automatyczne przechodzenie między seriami. |
| 11. Finanse | Nagrody konkursowe i sponsorzy są rozliczani automatycznie. Fan Club: 0 osób na starcie, 1 nowy członek za każde 5 punktów PŚ, 150 zł jednorazowo za nowego fana; wypłata na koniec sezonu. |
| 12. Sklep | Zakup wyposażenia przez kontrolowaną funkcję bazodanową działa. |
| 13. Zdarzenia losowe | Działają kontuzje, zastępstwa rezerwowych, kłótnia z trenerem, zagubiony sprzęt i sponsor. Harmonogramy korzystają z 15-tygodniowego sezonu. |
| 14. Kalendarz | Sezon 1: 15 weekendów / 45 wydarzeń, 18.12.2026–28.03.2027, 15 lokalizacji; Hakuba K-90, Vikersund K-200 i Planica K-185. |
| 15. Wiek / kariera | Po 45 wydarzeniach sezon zostaje zamknięty; po 14 dniach wiek wszystkich graczy i botów rośnie o rok, a następny sezon i jego 72-osobowy roster tworzą się automatycznie. |

## Zmiany w tym etapie

- Naprawiono `assets/js/player.js`: wcześniejszy plik zawierał sklejone wersje kodu i niepoprawną składnię.
- Dodano `assets/js/competition-rules.mjs` z jawnymi regułami możliwymi do zakodowania bez zgadywania, harmonogramem tygodnia, formatem konkursu i długością sezonu.
- Dodano `tests/competition-rules.test.mjs` oraz workflow `.github/workflows/mechanics-tests.yml`.
- Testy lokalne: 5/5 zaliczonych.
- Nie wykonano migracji bazy danych dla mechanik 6–15, ponieważ brakuje kilku decyzji wpływających na model danych i sposób naliczania.
- Nie zmieniano grafik ani układu strony.

## Testy

Uruchomienie testów w środowisku Node.js:

```bash
node --test tests/competition-rules.test.mjs
```



## Potwierdzone decyzje projektowe — 14.12.2026

Poniższe decyzje pochodzą z rund pytań użytkownika i są nadrzędne wobec wcześniejszych propozycji roboczych.

### Mechanika 6 — forma
- Analizuje się 5 ostatnich konkursów.
- Nowy zawodnik zaczyna ze średnią formą.
- Poziom formy aktualizuje się raz w tygodniu, po całym weekendzie.
- Tendencja jest oparta na serii kolejnych wyników: liczy się konsekwentna poprawa albo pogorszenie.
- Szczegółowe progi nie były zapisane w pierwotnej specyfikacji, dlatego wdrożono jawne, robocze progi top/bottom jednej trzeciej stawki 50 zawodników; można je skorygować po teście.

### Mechanika 6 — forma (14.12.2026)
- Dodano funkcję `calculateFormLevel()` i stałe `FORM_RULES` do `assets/js/competition-rules.mjs`.
- Reguła robocza do testów: analizuje maksymalnie 5 ostatnich konkursów sobotnich/niedzielnych (miejsca 1–50); średnia 1–17 oznacza bazowo wysoką formę, 18–33 średnią, 34–50 niską.
- Seria czterech kolejnych poprawiających się miejsc podnosi poziom o jeden stopień; seria czterech kolejnych pogarszających obniża o jeden stopień. Poziom jest ograniczony do high/medium/low.
- Brak wyników oznacza średnią formę. Mniej niż 4 wyniki wystarcza do wyznaczenia poziomu z dostępnej średniej, ale nie do wykrycia serii.
- Progi i długość serii są jawnie wyodrębnione w `FORM_RULES`, aby można je było łatwo skorygować po teście sezonu.
- W Supabase dodano `players.form_level` (start medium), kontrolę wartości i tabelę `competition_weekend_form` z historią pięciu miejsc, średnią, trendem i zmianą poziomu.
- Boty zachowują istniejące `form_level`; wszystkie 72 startują z medium.
- Funkcja `process_weekend_form(uuid)` rozlicza formę raz po ukończeniu całego weekendu i zapisuje historię. Trigger próbuje ponownie, jeśli wydarzenia zakończą się w innej kolejności; unikalność sezon/tydzień/zawodnik blokuje podwójne naliczenie.
- Test transakcyjny całego weekendu: 72 wpisy historii, 50 uczestników z wynikami sobotnio-niedzielnymi, 33 zmiany poziomu; ponowne wywołanie zwróciło `already_processed`.
- Test zakończono `ROLLBACK`: 0 zapisanych wpisów historii, 0 wydarzeń testowych, sezon pozostał `setup`, żaden bot nie zachował zmienionej formy.
- Profil gracza wyświetla teraz opisową nazwę formy i morale.
- Forma jest zapisywana i aktualizowana, ale nie została jeszcze włączona do obliczania dystansu/potencjału skoku. Integracja wymaga wspólnej, zatwierdzonej skali potencjału dla umiejętności, stroju, formy i morale.

### Mechanika 7 — morale
- Nowy zawodnik zaczyna z morale 5,00 (Dobre).
- Morale jest ograniczone do przedziału 1,00–7,00.
- Zdarzenia morale w jednym weekendzie nie sumują się; stosuje się wyłącznie najwyższy bonus/karę wynikającą z wydarzeń weekendu.

### Mechanika 8 — zawodnicy i Puchar Świata
- Każdy konkurs ma pulę 72 uczestników, uzupełnianą botami.
- Boty są generowane losowo, ale logicznie względem wieku; młody zawodnik nie może otrzymać maksymalnych umiejętności.
- Boty rozwijają się automatycznie i symulacyjnie; wzrost umiejętności jest losowy, z ograniczeniami wieku.
- Nowy gracz zastępuje losowego bota. Umiejętności gracza są generowane niezależnie od umiejętności zastępowanego bota.
- Jeżeli gracz dołącza w trakcie sezonu, przejmuje miejsce zastępowanego bota w klasyfikacji generalnej, ale nie jego umiejętności.
- Remisy na granicy awansu oznaczają awans wszystkich zawodników ex aequo. W konkursie po drugiej serii zawodnicy poza miejscem 30 nie otrzymują punktów PŚ.

### Mechanika 9 — punktacja
- Bazowa nota sędziowska wynosi 17,0.
- Punkty za odległość, wiatr i belkę są osobnymi składnikami wyniku; sędziowie oceniają technikę i lądowanie.
- W ocenie sędziowskiej technika i lądowanie mają równą wagę (50% / 50%).
- Upadek odejmuje 7,0 punktów od noty każdego z pięciu sędziów.
- Belka pozostaje początkowo stała; rekompensata belki jest planowana na późniejszy etap.
- Wiatr pozostaje w zakresie od -2,0 do +2,0 m/s, z krokiem 0,1 m/s. Między kolejnymi skoczkami może zmienić się maksymalnie o 0,4 m/s w dowolną stronę.

### Mechanika 10 — komentator LIVE
- Komentarz łączy gotowe wypowiedzi i dynamiczne szablony.
- Szablony mogą wykorzystywać imię, nazwisko, wiek, narodowość, wiatr, ostatni wynik oraz historyczne osiągnięcia zawodnika (np. wcześniejszy triumf w Pucharze Świata).
- Powstanie rozbudowana baza komentarzy.

### Mechanika 10 — baza komentarzy LIVE (14.12.2026)
- Dodano `assets/js/live-commentary.mjs` z 16 wariantami komentarza: 4 otwarcia oraz po 3 warianty dla podium, TOP 10, TOP 30 i miejsc poza TOP 30.
- Komentarz wykorzystuje imię, nazwisko, wiek, narodowość, wiatr, odległość, sumę punktów i miejsce po skoku.
- Opcjonalnie dodaje ostatnie miejsce zawodnika oraz liczbę wcześniejszych zwycięstw Pucharu Świata.
- Generator przyjmuje wstrzykiwany RNG, dzięki czemu jest testowalny i powtarzalny w testach. Brakujące dane otrzymują bezpieczne wartości zastępcze.
- Dodano testy danych dynamicznych, wartości zastępczych i polskiej odmiany liczby zwycięstw.
- Silnik komentarzy jest podłączony do strony transmisji LIVE; wypowiedź jest generowana po ujawnieniu noty i miejsca zawodnika.

### Mechanika 10 — synchronizacja transmisji LIVE (14.12.2026)
- Dodano `broadcast_started_at` do `competition_rounds`. Znacznik czasu zapisuje się automatycznie przy przejściu serii do statusu `live`.
- Dodano publiczne RPC `get_live_broadcast_state()`. Zwraca tylko aktualnego skoczka, a wartości wyniku są ujawniane etapami; dane kolejnych skoczków nie są przesyłane przed ich kolejką.
- Zegar jest oparty na czasie serwera Supabase, więc wszyscy widzowie widzą tego samego zawodnika i tę samą sekundę skoku. Strona odpytuje RPC co sekundę.
- Harmonogram ujawniania: wiatr 10 s, punkty za wiatr 15 s, odległość 20 s, punkty za odległość 25 s, oceny A–E w sekundach 32/34/36/38/40, suma sędziowska 45 s, nota i miejsce 50 s. W ostatnich 10 sekundach pokazywany jest następny zawodnik i komentarz.
- Dodano blokadę zakończenia serii przed upływem 60 sekund na każdego uczestnika. Obejmuje kwalifikacje oraz obie serie konkursowe.
- Strona `pages/transmisja.html` i skrypt `assets/js/live-broadcast.js` prezentują skok, zegar, wiatr, odległość, sędziów, wynik, upadek i komentarz. Link do transmisji jest dostępny na stronie głównej i w nagłówku nowej strony.
- Test transakcyjny Supabase potwierdził: automatyczny zapis czasu startu, ukrywanie wiatru przed 10 sekundą, blokadę przedwczesnego zakończenia i możliwość zakończenia po wymaganym czasie. Test zakończony `ROLLBACK`.
- Aktualny sezon pozostaje `setup`; transmisja czeka na pierwsze zawody 18.12.2026. Miasta, skocznie i punkty K nie zostały jeszcze przypisane.

### Mechanika 11 — ekonomia i Fan Club
- Fan Club zależy głównie od wyników, a także wieku i historycznych sukcesów zawodnika.
- Fan płaci stałą, jednorazową opłatę za dołączenie.
- Na koniec sezonu zawodnik otrzymuje dodatkową wypłatę zależną od liczby członków Fan Clubu.
- Nagrody konkursowe są wypłacane podczas cotygodniowego update'u.

### Mechanika 11 — wypłaty nagród konkursowych (14.12.2026)
- Podczas przygotowania listy startowej system zapisuje, czy dany slot reprezentuje bota, czy gracza. Snapshot jest osobny dla każdego wydarzenia, więc dołączenie gracza w połowie sezonu nie przekazuje mu nagród za konkursy rozegrane przez bota przed jego dołączeniem.
- Dodano tabelę `competition_finance_transactions` z unikalnym wpisem dla uczestnika danego konkursu.
- Funkcja `process_weekly_competition_finances(date)` sumuje nagrody z sobotnich i niedzielnych konkursów zakończonych przed poniedziałkiem i dopisuje je do salda gracza.
- Wypłata działa tylko w poniedziałek czasu polskiego. Cron sprawdza warunek co minutę w poniedziałki, a unikalny wpis `event_entry_id` uniemożliwia podwójną wypłatę.
- Boty nie otrzymują salda gracza; wypłaty trafiają wyłącznie do gracza zapisanego w snapshotcie listy startowej danego konkursu.
- Test transakcyjny: wymuszono pierwsze miejsce gracza w sobotę i niedzielę; poniedziałkowy update wypłacił łącznie 40 000zł, utworzył 2 transakcje i zwiększył saldo testowe z 15 000zł do 55 000zł. Drugie wywołanie wypłaciło 0zł i utworzyło 0 kolejnych transakcji.
- Test zakończono `ROLLBACK`: saldo gracza, wydarzenia i transakcje pozostały bez zmian.
- Fan Club: potwierdzona jest stała jednorazowa opłata wejściowa oraz dodatkowa wypłata na koniec sezonu zależna od liczby członków; dokładna kwota opłaty i algorytm przyrostu liczby członków nie są jeszcze zapisane jako wartości liczbowe.
- System sponsorów wdrożono osobno: fikcyjna baza, losowy termin raz na dwa sezony, wypłata 25 000 zł i +2 morale. Fan Club pozostaje do wdrożenia.

### Mechanika 13 — losowe zdarzenie sponsorskie (14.12.2026)
- Dodano 15 fikcyjnych sponsorów do tabeli `sponsors`.
- Dla każdego gracza harmonogram losuje jeden sponsorowany tydzień w każdym dwuletnim cyklu sezonów (sezony 1–2, 3–4 itd.). Termin i sponsor są zapisywane, a unikalny klucz gracza/cyklu zapobiega ponownemu losowaniu.
- W poniedziałkowym update sponsor wypłaca 25 000zł i podnosi morale o 2.00 (z ograniczeniem poziomu do 7.00). Aktywny sponsor jest wyświetlany w profilu zawodnika.
- Dodano historię zdarzeń sponsorskich z dostępem gracza wyłącznie do własnych wpisów. Cron działa w poniedziałki, a ponowne wywołanie nie dubluje wypłaty.
- Test transakcyjny: pierwsze wywołanie wypłaciło 25 000zł, podniosło morale z 5.00 do 7.00 i przypisało sponsora; drugie wywołanie wypłaciło 0zł. Test zakończony `ROLLBACK`.
- System kontuzji wdrożono w osobnej sekcji poniżej. Kłótnia z trenerem i zagubiony sprzęt pozostają do wdrożenia.

### Mechanika 13 — kontuzje (14.12.2026)
- Dodano plany losowych zdarzeń dla wszystkich uczestników rosteru: graczy i botów.
- W każdym trzysezonowym cyklu plan obejmuje 2 skręcenia stawu skokowego (1 weekend absencji, morale -1.00, forma -1.00) oraz 1 naciągnięcie mięśni czworogłowych uda (2 weekendy absencji, morale -2.00, forma -2.00).
- Dla każdego uczestnika losowany jest również cel 1–2 zerwań ACL w całej karierze. Pierwsze ACL jest planowane w pierwszym cyklu, a ewentualne drugie w następnym cyklu trzysezonowym (4 weekendy absencji, morale -3.00, forma -3.00).
- Daty kontuzji są losowane z dostępnych weekendów cyklu. Harmonogram nie nakłada okresów absencji jednego zawodnika; okres powrotu jest liczony w weekendach konkursowych, więc dwutygodniowa przerwa między sezonami nie skraca kontuzji.
- W poniedziałkowym update kontuzja zostaje aktywowana. Zawodnik nie może trenować (zabezpieczenie triggerem nie zużywa jednostki treningowej ani nie podnosi licznika), nie startuje w kwalifikacjach/konkursach i nie jest nadpisywany przez tygodniowe wyliczenie formy.
- Kara do formy jest odwzorowana na istniejącej skali kategorii: każdy punkt kary obniża formę o jeden poziom (wysoka → średnia → niska), bez zejścia poniżej niskiej. Morale jest obniżane z ograniczeniem do zakresu 1.00–7.00.
- Po zakończeniu absencji zawodnik automatycznie wraca do treningów i zawodów. Profil gracza pokazuje typ kontuzji i sezon/tydzień powrotu.
- Test transakcyjny: utworzono 72 plany i 288 terminów pierwszego cyklu; potwierdzono brak nakładających się kontuzji, blokadę treningu, oznaczenie startu jako `injured`, ochronę formy oraz automatyczny powrót. Test zakończony `ROLLBACK`.
- Pierwszy rzeczywisty poniedziałkowy update zapisał 72 plany i 288 terminów. Losowanie aktywowało w 1. tygodniu 3 zerwania ACL i 3 skręcenia kostki (wszyscy to boty); pozostałe 282 zdarzenia są zaplanowane. Konto gracza nie jest kontuzjowane ani nie zajmuje jeszcze slotu rosteru.
- Cron `pixel-ski-weekly-injuries` uruchamia aktualizację w poniedziałki czasu polskiego. Sezon 1 nadal ma status `setup`; test nie uruchomił zawodów ani nie pozostawił kontuzji w danych produkcyjnych.

- Dodano 72 dodatkowe boty rezerwowe (sloty techniczne 73–144), z własnymi nazwami, narodowościami, wiekiem i umiejętnościami; nie zajmują miejsc w podstawowym rosterze 72 zawodników.
- Gdy kontuzja zostaje aktywowana, zdrowy rezerwowy zajmuje dokładnie ten sam slot rosteru co kontuzjowany. Oryginalny zawodnik i identyfikator zastępcy są zapisane w `competition_roster_substitutions`.
- Po zmianie statusu kontuzji na `recovered` trigger automatycznie przywraca oryginalnego zawodnika, a rezerwowy wraca do puli. Nowy gracz nie może zająć slotu, który jest aktualnie obsadzony przez zastępcę.
- Wyniki skoków zapisują faktycznego uczestnika (rezerwowego), natomiast punkty sezonowe pozostają przypisane do tego samego slotu rosteru. To zachowuje ciągłość miejsca w klasyfikacji podczas absencji.
- Test transakcyjny: potwierdzono podstawienie i powrót kontuzjowanego bota, podstawienie i powrót gracza, zachowanie `replaced_bot_id`, 72 wpisy kwalifikacji oraz brak startów kontuzjowanych botów. Test zakończony `ROLLBACK`.
- Po wdrożeniu podłączono 6 już aktywnych kontuzji z 1. tygodnia do rezerw: Tobias Keller → Yuma Nakamoto; Ethan Miller → Pavel Nakamoto; Gabriel Morel → Theo Petrov; Jonas Weber → Niklas Nakamoto; Yuto Kobayashi → Kasper Lindholm; Marco Rossi → Marek Nakamoto.
- Migracja: `docs/sql/injury-roster-substitutions.sql`.

### Mechanika 13 — kłótnia z trenerem i zagubiony sprzęt (14.12.2026)
- Dodano oddzielny harmonogram zdarzeń niepowodujących absencji, dla graczy i botów.
- Kłótnia z trenerem jest losowana raz na dwa sezony: morale -1.50, forma -1.50.
- Zagubiony sprzęt jest losowany raz na trzy sezony: forma -1.00, bez zmiany morale.
- Terminy są zapisywane z wyprzedzeniem w tabeli historii; poniedziałkowy update stosuje zdarzenie tylko raz. Powtórne wywołanie nie dubluje efektów.
- Nie usuwam elementu stroju po zdarzeniu zagubienia sprzętu, ponieważ specyfikacja podaje wyłącznie karę do formy, bez wskazania konkretnego elementu lub sposobu jego utraty.
- Kara do formy korzysta z istniejącej skali kategorii: każdy pełny punkt obniża formę o jeden poziom; wartość -1.50 z kłótni oznacza dwa poziomy (zaokrąglenie w górę), bez zejścia poniżej niskiej.
- Test transakcyjny: 144 terminy dla 72 botów, prawidłowe zmiany morale/formy dla obu zdarzeń oraz idempotencja. Test zakończony `ROLLBACK`.
- Pierwszy rzeczywisty poniedziałkowy update zastosował 2 kłótnie z trenerem i 4 zdarzenia zagubienia sprzętu; 138 terminów pozostaje zaplanowanych. Powtórne wywołanie zwróciło 0 nowych terminów i 0 zastosowanych zdarzeń.
- Cron `pixel-ski-weekly-random-events` uruchamia rozliczenie w poniedziałki czasu polskiego.

### Mechaniki 14–15 — kalendarz i wiek
- Powstaje nowy kalendarz 20-tygodniowego sezonu.
- Nowy kalendarz ruszy od nowego sezonu.
- W przerwie międzysezonowej wiek zwiększa się wszystkim zawodnikom jednocześnie o rok.

### Kolejność wdrażania
1. Wspólne modele danych i bezpieczne funkcje backendowe.
2. Boty i pula 72 zawodników.
3. Silnik konkursowy, remisy, awanse i klasyfikacja generalna.
4. Punktacja skoków i testy matematyczne.
5. Forma i morale po weekendzie.
6. LIVE i baza komentarzy.
7. Finanse, Fan Club i sponsorzy.
8. Kontuzje, kalendarz i przejście między sezonami.
9. Testy integracyjne całego cyklu sezonu.

Nie traktować samego dodania stałych/konfiguracji jako pełnego wdrożenia mechaniki. Status "wdrożono" nadawać dopiero po podłączeniu do przepływu gry i testach.


### Boty — pierwszy roster wygenerowany (14.12.2026)
- Utworzono tabelę `public.competition_bots` i wygenerowano dokładnie 72 rekordy startowej puli.
- Roster obejmuje 15 narodowości; wiek zawodników: 18–33 lata.
- Stałe postacie z Polski: Jan Chochołek (slot 1, oznaczony jako postać kluczowa/prototyp), Szymon Banan (slot 2) i Dawid Pyszny (slot 3).
- Umiejętności czterech kategorii wygenerowano losowo z limitem zależnym od wieku; najmłodsi nie otrzymują maksymalnych wartości. Weryfikacja: 72 rekordy, 3 postacie kluczowe, 15 narodowości, 0 naruszeń limitu dla 18-latków.
- Początkowa forma: średnia; morale: 5,00.
- Tabela ma włączone RLS. Zalogowani użytkownicy mogą odczytywać roster, ale nie mogą samodzielnie dodawać ani modyfikować botów.
- Ważne: jest to przygotowana pula danych. Nie jest jeszcze podłączona do silnika konkursowego, losowania 72 uczestników ani zastępowania botów przez graczy.


### Mechanika 8 — roster sezonu i zasady awansów (14.12.2026)
- Utworzono `public.competition_seasons`; sezon 1 ma status `setup` i nie uruchamia jeszcze automatycznie zawodów.
- Utworzono `public.competition_roster`; sezon 1 ma dokładnie 72 obsadzone sloty z botami.
- Trzy postacie specjalne (Jan Chochołek, Szymon Banan, Dawid Pyszny) są obecne w początkowej puli; zgodnie z zasadą losowego zastępowania każdy slot botów może zostać przejęty przez gracza, bez sztucznego limitu 69 graczy.
- Dodano trigger po utworzeniu profilu gracza: przydziela gracza do losowego wolnego slotu bota w aktywnym sezonie; punkty sezonowe slotu pozostają bez zmian, a ID zastąpionego bota jest zachowane.
- Dodano trigger przed usunięciem profilu: przywraca bota do slotu, jeżeli gracz zostanie usunięty.
- Tabele sezonu i rosteru mają RLS; bezpośredni odczyt i zapis przez role `anon` i `authenticated` są odebrane.
- Dodano `assets/js/competition-engine.mjs`: walidację pola 72 zawodników, ranking wyników, awans z remisem na granicy limitu 50/30 oraz naliczanie punktów i nagród wyłącznie pierwszej trzydziestce.
- Dodano 6 testów silnika konkursowego. Testy lokalne Node.js: 6/6 zaliczone.
- Workflow GitHub Actions zmieniono tak, aby uruchamiał wszystkie pliki `tests/*.test.mjs`. Uruchomienia dla ostatniego commita nie pojawiły się jeszcze w API; nie deklarować zaliczenia CI.
- Nie ma jeszcze symulatora skoków botów, zapisu wyników konkursów ani harmonogramu piątek/sobota/niedziela. Te elementy pozostają kolejnym etapem.

- Test transakcyjny triggerów (z użyciem istniejącego profilu wyłącznie w transakcji zakończonej ROLLBACK): przypisanie gracza zajęło dokładnie jeden slot, zachowało punkty sezonowe; trigger usuwania przywrócił bota i zwolnił slot. Po teście stan bazy wrócił do 72 botów i 0 graczy w rosterze.
- GitHub Actions dla commita `91c0c6a63ff7d3f656d2d795a08f8d41d6272785`: workflow testowy zakończył się `success`; obejmuje wszystkie pliki `tests/*.test.mjs`.


### Mechanika 8/9 — struktura wydarzeń i wyników (14.12.2026)
- Dodano tabele `competition_events`, `competition_event_entries`, `competition_rounds` i `competition_jump_results`.
- Model obsługuje wydarzenia tygodnia, listę startową z numerami, status awansu/eliminacji, dwie serie oraz odległość, wiatr, pięć not sędziowskich, sumę punktów, miejsce, punkty PŚ i nagrodę.
- Wszystkie nowe tabele mają RLS; role `anon` i `authenticated` nie mają bezpośredniego INSERT/UPDATE/SELECT.
- Na razie nie utworzono wydarzeń kalendarzowych ani wyników. Sezon 1 pozostaje w statusie `setup`; nie wystartował żaden konkurs.
- Weryfikacja schematu: 72 boty, 72 sloty rosteru, 0 wydarzeń, 0 startów, 0 serii i 0 wyników; wszystkie cztery nowe tabele mają RLS.


### Mechanika 8/9 — obsługa przebiegu konkursu po stronie bazy (14.12.2026)
- Dodano wewnętrzną funkcję `prepare_competition_event(uuid)`: kwalifikacje otrzymują 72 sloty, a konkurs sobotni/niedzielny kopiuje zawodników z zakończonych kwalifikacji.
- Dodano wewnętrzną funkcję `advance_competition_round(uuid)`: zapisuje miejsca, obsługuje awans wszystkich remisujących na granicy 50/30, tworzy II serię konkursu i kończy wydarzenie.
- W finale zapisuje punkty PŚ i nagrody wyłącznie dla miejsc 1–30; 31. miejsce otrzymuje 0 punktów i 0zł.
- Punkty i nagrody są liczone według tabeli z mechaniki; saldo gracza nie jest jeszcze wypłacane na bieżąco — rozliczenie ma nastąpić podczas tygodniowego update'u.
- Funkcje pomocnicze SQL przechowują tabelę punktów PŚ i nagród. Funkcje sterujące nie są dostępne bezpośrednio dla `anon` ani `authenticated`; będą uruchamiane przez zaufany scheduler/backend.
- Test transakcyjny całego fragmentu: 72 startujących w kwalifikacjach, remis na 50. miejscu dał 52 awanse; remis na 30. miejscu I serii dał 31 zawodników w II serii; w finale 30. miejsce dostało 1 pkt, 31. miejsce 0 pkt. Suma punktów PŚ w teście wyniosła 718.
- Test wykonano w transakcji zakończonej `ROLLBACK`: po teście 0 wydarzeń, 0 startów, 0 serii, 0 wyników i 0 punktów w sezonie — baza pozostała czysta.
- Advisor bezpieczeństwa nie wykazał nowych funkcji konkursowych dostępnych dla użytkowników. Zgłoszenia RLS bez polityk dotyczą nowych tabel celowo zamkniętych przez brak grantów; istniejący warning `purchase_gear` i ustawienie ochrony haseł nie były zmieniane.

- Dodano generator przebiegu wiatru dla serii: pierwszy pomiar losuje się w zakresie -2.0 do +2.0 m/s, a między kolejnymi skoczkami zmiana nie przekracza 0.4 m/s; wartości są zaokrąglane do 0.1 m/s.
- Testy silnika konkursowego po rozszerzeniu: 8/8 zaliczone lokalnie w GitHub Actions (commit `58b179efa89373ed786692fcbca29049417a4a8e`, workflow `success`).


### Mechanika 9 — symulacja skoków (14.12.2026)
- Dodano serwerową funkcję `public.simulate_competition_round(uuid, numeric)`, która generuje wyniki dla wszystkich zawodników listy startowej (botów i graczy) na podstawie ich czterech umiejętności.
- Dystans zależy od średniej czterech umiejętności oraz losowej zmienności; punkty za odległość i wiatr są osobnymi składnikami, a noty pięciu sędziów zaczynają się od 17,0 i zależą po równo od techniki oraz lądowania.
- Funkcja stosuje zakres not 0–20 co 0,5 pkt, odrzuca dwie skrajne noty, a przy upadku odejmuje 7,0 od każdego sędziego.
- Wiatru używa zgodnie z ustaleniami: -2.0 do +2.0 m/s, krok 0.1, maksymalna zmiana 0.4 m/s między skoczkami.
- Model dystansu ma na razie jawne parametry testowe: 1 metr różnicy na punkt średniej umiejętności i losowa zmienność ±6 metrów. Domyślna szansa upadku wynosi roboczo 2%. Te parametry są do kalibracji w testowym sezonie.
- Strój, forma i morale nie są jeszcze włączone do symulacji skoku; wymagają dopięcia wspólnej formuły potencjału.
- Test transakcyjny: wygenerowano 72 skoki, wiatr pozostał w zakresie, a maksymalna zmiana między zawodnikami wyniosła 0.4 m/s. Po ROLLBACK baza pozostała bez wydarzeń, wyników i punktów sezonowych.
- Funkcja symulacji jest zamknięta przed bezpośrednim wywołaniem przez `anon` i `authenticated`; nie jest jeszcze podpięta do automatycznego harmonogramu ani interfejsu LIVE.

- Dodatkowy test całego weekendu w transakcji: 72 skoki kwalifikacyjne, 50 sobotnich I serii, 30 sobotnich II serii, 50 niedzielnych I serii i 30 niedzielnych II serii — łącznie 232 skoki, 3 zakończone wydarzenia i 5 zakończonych serii. Rozliczenie przyznało testowo 1436 punktów PŚ. Po ROLLBACK baza wróciła do 0 wydarzeń/wyników i 0 punktów sezonowych.


### Boty — automatyczny rozwój (14.12.2026)
- Dodano cztery liczniki treningowe botów, odpowiadające technice, odbiciu, lądowaniu i kondycji. Liczniki startowe zostały dopasowane do najbliższego poziomu tabeli 70 treningów.
- Funkcja `process_weekly_bot_training(date)` wybiera losowo jedną z umiejętności, która może jeszcze wzrosnąć, i nalicza przyrost według tej samej tabeli treningowej oraz efektywności wieku co u graczy.
- Rozwój respektuje ograniczenie maksymalnej umiejętności zależne od wieku. Trenują wyłącznie boty nadal obecne w rosterze aktywnego sezonu.
- Dodano cron `pixel-ski-weekly-bot-training`, który uruchamia funkcję w środy od 03:00 czasu `Europe/Warsaw`; idempotencja po dacie zapobiega wielokrotnemu treningowi w tym samym tygodniu.
- Sezon 1 pozostaje w statusie `setup`, więc boty nie zaczęły jeszcze rozwijać się w realnych danych.
- Test transakcyjny: 72 boty otrzymały po jednym losowym treningu, drugi przebieg tego samego dnia zwrócił 0; żaden bot nie przekroczył limitu wieku. Test zakończono ROLLBACK — wszystkie wartości produkcyjne pozostały bez zmian.


### Mechanika 14 — kalendarz sezonu (14.12.2026)
- Ustawiono roboczy start sezonu 1 na piątek 18.12.2026.
- Sezon obejmuje 20 weekendów konkursowych; ostatni weekend przypada 30.04–02.05.2027.
- W bazie zapisano 60 wydarzeń: kwalifikacje w piątki oraz konkursy w soboty i niedziele, zawsze o 16:00 czasu Europe/Warsaw.
- Sezon pozostaje w statusie `setup`; żadne zawody nie zostały uruchomione. Miasta, skocznie i punkty K pozostają puste do czasu zatwierdzenia pełnej trasy sezonu.
- Po zakończeniu sezonu przewidziana jest 2-tygodniowa przerwa; dokładny moment rozpoczęcia kolejnego sezonu będzie wyliczany od końca pierwszego.
- Dodano `generateSeasonCalendar()` do `assets/js/competition-rules.mjs`, która generuje 60 terminów dla dowolnej daty startu przypadającej w piątek.
- Dodano test dat początku i końca sezonu oraz walidacji piątkowej daty startowej.
- GitHub Actions: 19/19 testów zakończonych sukcesem (run 28). Pierwszy przebieg wykrył błędne escapowanie regexu daty; poprawiono je i ponowiony test przeszedł.
- Tryb przyspieszonego czasu nie został jeszcze wdrożony. Decyzja robocza do kolejnego etapu: tryb testowy może skracać dzień gry do około 5 minut rzeczywistych, natomiast sam konkurs powinien móc być rozgrywany w czasie rzeczywistym z 60-sekundową transmisją skoku. Nie aktywować przyspieszenia przed zakończeniem pozostałych mechanik i testem całego sezonu.


### Mechanika 7 — automatyczne morale po weekendzie (14.12.2026)
- Dodano `players.morale` z wartością początkową 5,00 oraz zakresem 1,00–7,00.
- Typ morale botów zmieniono na `numeric(3,2)`, aby obsługiwać przyrosty co 0,25; dotychczasowe wartości zostały zachowane.
- Dodano `competition_events.host_country` na potrzeby bonusu za start w ojczyźnie. Kalendarz nie ma jeszcze przypisanych lokalizacji, więc ten bonus pozostaje nieaktywny, dopóki nie uzupełnimy kraju gospodarza.
- Dodano tabelę `competition_weekend_morale` z historią naliczeń i unikalnością sezon/tydzień/zawodnik.
- Funkcja `process_weekend_morale(uuid)` rozlicza morale po zakończeniu niedzielnego konkursu, dopiero gdy kwalifikacje, sobota i niedziela są zakończone.
- Naliczane sytuacje: zwycięstwo kwalifikacji (+0,50), zwycięstwo konkursu (+1,00), poprawa/pogorszenie miejsca względem poprzedniego konkursu tego samego dnia (+/-0,25 za pozycję), brak kwalifikacji (-0,75), brak awansu do top30 (-0,50), start w kraju ojczystym (+0,25).
- Zgodnie z ustaleniem użytkownika zdarzenia w jednym weekendzie nie sumują się: wybierana jest pojedyncza zmiana o największej wartości bezwzględnej. Przy remisie wybierana jest dodatnia zmiana. Morale jest ograniczane do zakresu 1,00–7,00.
- Trigger automatycznie uruchamia rozliczenie po ukończeniu niedzieli; jeśli wydarzenia weekendu kończą się w innej kolejności, próbuje ponownie po ukończeniu pozostałych wydarzeń. Unikalny zapis chroni przed podwójnym naliczeniem.
- RLS jest włączone dla historii; funkcje wykonawcze są niedostępne dla `anon` i `authenticated`, a RPC może wywołać `service_role`.
- Test całego weekendu w transakcji: 72 zawodników otrzymało wpis historii, 51 miało zmianę morale, wartości pozostały w przedziale 4,25–6,00; drugie wywołanie zwróciło `already_processed`.
- Test zakończono `ROLLBACK`: po teście 0 zapisanych wpisów historii, 0 wydarzeń poza statusem `scheduled`, sezon nadal `setup`, żaden bot ani gracz nie zachował zmienionego morale.
- Forma pozostaje osobnym, następnym etapem. Nie dodano progów ani reguł przejść, ponieważ użytkownik nie zatwierdził jeszcze szczegółowego algorytmu.


### Mechanika 15 — automatyczny wiek i przerwa między sezonami (14.12.2026)
- Dodano tabelę `competition_season_transitions` z unikalnym wpisem na sezon, datą ukończenia oraz końcem 14-dniowej przerwy.
- Funkcja `process_competition_season_end(uuid)` kończy sezon wyłącznie wtedy, gdy ma dokładnie 60 wydarzeń i wszystkie mają status `completed`, a sezon jest aktywny (`running`).
- Po spełnieniu warunków funkcja zwiększa wiek wszystkich graczy oraz wszystkich botów (w tym rezerwowych) dokładnie o rok i zmienia status sezonu na `completed`.
- Trigger na zmianę statusu wydarzenia automatycznie próbuje zamknąć sezon po zakończeniu każdego wydarzenia; unikalność `season_id` zapobiega podwójnemu zwiększeniu wieku.
- Usunięto górny limit wieku botów 45 lat, ponieważ specyfikacja nie definiuje wieku emerytalnego, a każdy sezon ma zwiększać wiek o rok.
- Dostęp do funkcji przyznano wyłącznie `service_role`; tabela przejść ma RLS i brak dostępu klienta.
- Test transakcyjny: symulowano ukończenie wszystkich 60 wydarzeń sezonu 1; wiek gracza i bota wzrósł dokładnie o rok, sezon otrzymał status `completed`, a liczby zaktualizowanych graczy i botów zgadzały się z liczebnością tabel.
- Test zakończono `ROLLBACK`: sezon 1 pozostał `setup`, 0 wpisów przejścia, 0 wydarzeń zmienionych, 6 aktywnych zastępstw kontuzjowanych botów pozostało bez zmian.
- Migracja: `docs/sql/season-age-transition.sql`.
- Kolejny sezon nie jest jeszcze tworzony automatycznie po 14 dniach; wymaga osobnego generatora kalendarza i przygotowania rosteru.


### Mechanika 14–15 — sezon 3,5 miesiąca i wiek po pauzie (14.12.2026)
- Długość sezonu zmieniono z 20 na 15 weekendów konkursowych (45 wydarzeń: kwalifikacje + sobota + niedziela).
- Sezon 1: 18.12.2026–28.03.2027. Po jego zakończeniu przewidziano 14 dni przerwy; następnie aktualizuje się wiek o +1 rok i dopiero potem rozpoczyna kolejny sezon.
- W kalendarzu sezonu 1 przypisano 15 lokalizacji. Hakuba jest jedynym weekendem K-90; Vikersund K-200 i Planica K-185 są dwoma weekendami lotów.
- Kolejność czterech skoczni zachowano: Oberstdorf, Garmisch-Partenkirchen, Innsbruck, Bischofshofen.
- Funkcja końca sezonu wymaga dokładnie 45 wydarzeń i ich statusu completed. Nie zmienia wieku; zapisuje tylko 14-dniową przerwę i zamyka sezon.
- Nowa funkcja `process_due_competition_offseasons` podnosi wiek wszystkich graczy i botów dopiero po upływie przerwy, w pierwszym przebiegu crona po upływie 14 dni. `age_updated_at` oraz blokada wiersza chronią przed podwójnym naliczeniem.
- Test transakcyjny: potwierdzono 45 wydarzeń, zamknięcie sezonu, brak zmiany wieku przed końcem pauzy, +1 rok po pauzie i brak drugiego naliczenia. Test zakończony ROLLBACK.
- Weryfikacja produkcyjna po migracji: sezon 1 nadal `setup`, 45 wydarzeń, 15 weekendów, 45 wydarzeń z kompletem lokalizacji; 3 wydarzenia K-90 (weekend Hakuba) i 6 wydarzeń lotów (weekendy Vikersund i Planica).
- Migracja: `docs/sql/season-length-and-age-after-offseason.sql`.
- Kalendarz startowy: `docs/sql/season-1-calendar-2026-12-18.sql`.
- Automatyczne utworzenie następnego sezonu i jego rosteru pozostaje osobnym zadaniem; pierwszy sezon nie został uruchomiony.


---

## Stan bieżący i test gotowości — 14.12.2026

Ta sekcja jest nadrzędna wobec starszych notatek historycznych w tym pliku. Opisuje aktualny stan gałęzi `odbudowa-projektu` i bazy Supabase.

### Sezon i kalendarz
- Sezon 1 ma 15 weekendów i 45 wydarzeń: kwalifikacje w piątek, konkursy w sobotę i niedzielę, wszystkie o 16:00 czasu Europe/Warsaw.
- Pierwsze kwalifikacje: 18.12.2026. Ostatni konkurs: 28.03.2027.
- Przypisano 15 lokalizacji. Hakuba to jedyny weekend K-90; Vikersund K-200 i Planica K-185 to dwa weekendy lotów. Zachowano wszystkie miasta z kalendarza wstępnego oraz cztery skocznie Turnieju Czterech Skoczni.
- Sezon 1 ma nadal status `setup`; żadne rzeczywiste wydarzenie konkursowe nie zostało uruchomione. Pierwsze zawody zostaną uruchomione automatycznie w terminie kalendarza.

### Automatyczny przebieg konkursów
- Cron `pixel-ski-season-engine` uruchamia funkcję `process_due_competition_events()` co minutę.
- Funkcja aktywuje sezon w dniu jego rozpoczęcia, przygotowuje listę startową, symuluje serię i przechodzi do następnej serii po 60 sekundach na każdego uczestnika.
- Wyniki skoków są obliczane z wyprzedzeniem dla serii, a transmisja ujawnia je stopniowo według wspólnego zegara serwera.
- Końcowa klasyfikacja konkursu sumuje punkty z pierwszej i drugiej serii; miejsce, punkty PŚ i nagroda są przypisywane dopiero po finale. Wyniki publiczne pokazują sumę obu serii.
- Test transakcyjny całego weekendu: 5 serii, co najmniej 232 skoki, 3 zakończone wydarzenia. Po teście wykonano `ROLLBACK`; sezon 1 pozostał `setup`, bez testowych wyników.

### Potencjał i symulacja skoków
- Wspólny potencjał ma skalę 0–20 i wagi: umiejętności 60%, strój 20%, forma 15%, morale 5%.
- Bonus stroju jest wyliczany z pięciu elementów i ich wag; boty mają własne poziomy wyposażenia.
- Forma high/medium/low i morale 1–7 są uwzględnione w potencjale.
- Potencjał wpływa na odległość oraz bazę not sędziowskich w symulacji SQL i w module JavaScript. Testy JS potwierdzają zgodność wag i zakres 0–20.

### Skład i kontuzje
- W sezonie 1 jest dokładnie 72 slotów: 1 profil gracza i 71 botów. Trzy polskie postacie kluczowe (Jan Chochołek, Szymon Banan, Dawid Pyszny) pozostają w składzie i nie są losowane do zastąpienia przez nowego gracza.
- Pula rezerwowa liczy 72 boty. Aktualnie 12 zdrowych rezerwowych zastępuje 12 kontuzjowanych uczestników.
- Harmonogram kontuzji wyklucza boty rezerwowe z własnego planowania urazów, aby nie tworzyć podwójnych zastępstw w jednym slocie.
- Poprawiono błąd cronów, który wcześniej powodował konflikt unikalności przy próbie kontuzjowania bota rezerwowego. Job `pixel-ski-weekly-injuries` został przywrócony; ostatnie uruchomienie zakończyło się sukcesem.

### Zdarzenia i finanse
- Harmonogramy kontuzji, zdarzeń losowych i sponsorów przeliczono na 15 tygodni sezonu.
- Pierwszy tydzień ma zapisane zdarzenia losowe; sponsor gracza jest zaplanowany w sezonie 2, tygodniu 9.
- Nagrody konkursowe są wypłacane w poniedziałek, z ochroną przed powtórną wypłatą. Sponsor zapewnia 25 000zł i +2 morale.
- Fan Club: start 0 osób; co 5 punktów Pucharu Świata zdobytych w weekend dochodzi 1 nowy członek (niewykorzystane punkty przechodzą na kolejny weekend). Nowi członkowie są naliczani w poniedziałkowym update. Jednorazowa opłata wynosi 150 zł od nowego fana; zawodnik otrzymuje 150 zł za każdego fana pozyskanego w danym sezonie na koniec sezonu. Profil pokazuje liczbę członków i oczekującą premię. Fan Club nie wpływa na morale, formę, potencjał ani wyniki sportowe. Cała waluta widoczna w profilu i sklepie jest prezentowana jako zł.

### Testy Fan Clubu
- Test transakcyjny: weekend z 25 punktami PŚ dodał 5 fanów; ponowne uruchomienie poniedziałkowego update nie dodało ich drugi raz.
- Test wypłaty: 5 nowych fanów dało 750 zł; ponowne wywołanie nie powtórzyło wypłaty.
- Test zamknięcia sezonu: końcowy weekend został rozliczony, 2 oczekujących fanów dało 300 zł, sezon otrzymał status `completed`, a przejście międzysezonowe zostało zapisane. Wszystkie testy zakończono `ROLLBACK`.

### Przejście między sezonami
- Po ukończeniu dokładnie 45 wydarzeń sezon otrzymuje status `completed`; ostatni weekend jest jeszcze rozliczany w Fan Clubie i następuje jednorazowa wypłata 150 zł za każdego nowego członka pozyskanego w sezonie. Następnie zapisuje się koniec 14-dniowej pauzy.
- Funkcja `process_due_competition_offseasons()` po pauzie zwiększa wiek graczy i wszystkich botów dokładnie o rok, zapisuje liczbę aktualizacji i tworzy kolejny sezon.
- Nowy sezon zaczyna się dokładnie w dniu zakończenia pauzy; pierwszy weekend konkursowy zaczyna się w najbliższy piątek. Tworzonych jest 45 wydarzeń i 72 sloty rosteru; aktywne zastępstwa kontuzjowanych są przenoszone do odpowiednich slotów.
- Test transakcyjny potwierdził utworzenie sezonu 2, 45 wydarzeń, 72 slotów, przeniesienie 12 aktywnych zastępstw, aktualizację wieku o +1 oraz brak podwójnego naliczenia. Test zakończony `ROLLBACK`.

### Publiczne strony
- `pages/kalendarz.html` pobiera kalendarz bezpośrednio przez publiczne, tylko-odczytowe RPC Supabase.
- `pages/pucharswiata.html` pokazuje klasyfikację sezonu i wyniki ostatniego konkursu przez publiczne RPC. Nie pokazuje już statycznych, nieaktualnych tabel.

### Pozostałe decyzje przed pełnym testem
- Fan Club: wdrożony i gotowy do testu. Kurs wzrostu: 1 nowy fan za każde 5 punktów PŚ z weekendu; opłata jednorazowa 150 zł; saldo fanów startuje od zera.
- Forma po zdarzeniach: obecny kod mapuje ujemne delty na spadek kategorii; wartości ułamkowe, np. -1,5, wymagają potwierdzenia.
- Parametry losowego dystansu i upadków pozostają testowe i będą kalibrowane podczas próbnego sezonu.

### Testy i kopie
- Test weekendu konkursowego i test przejścia sezonu wykonano w transakcjach zakończonych `ROLLBACK`.
- Testy GitHub Actions dla reguł mechanik przeszły; publikacja GitHub Pages jest osobnym workflow i musi zakończyć się sukcesem.
- Zmiany są na `odbudowa-projektu`. `main` pozostaje na pierwotnym commicie i nie jest gałęzią roboczą.
- Migracje i aktualny stan mechanik są opisane w `docs/sql/season-engine-automation-and-potential.sql`, `docs/sql/season-1-calendar-2026-12-18.sql` oraz tym pliku.
