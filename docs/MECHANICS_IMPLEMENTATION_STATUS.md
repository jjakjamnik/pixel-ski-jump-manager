# Status wdrożenia mechanik — 13.12.2026

Praca odbywa się na gałęzi `odbudowa-projektu`. Gałąź `main` pozostaje nietknięta.
Backup przed tym etapem: `backup/przed-wdrozeniem-pozostalych-mechanik-2026-12-13`.

## Stan wdrożenia

| Mechanika | Stan |
|---|---|
| 1. Czas gry | Częściowo: istnieje harmonogram tygodniowy treningu; kwalifikacje i konkursy nie są uruchamiane przez scheduler. |
| 2. Zawodnik | Częściowo: konto, profil, narodowość, wiek startowy i podstawowe dane działają przez Supabase. |
| 3. Potencjał | Uzgodnione wagi: umiejętności 60%, strój 20%, forma 15%, morale 5%; końcowa formuła przeliczenia na wspólną skalę wymaga doprecyzowania. |
| 4. Trening | Wdrożony backend tygodniowy, wybór jednej umiejętności i postęp do 70 treningów. |
| 5. Strój | Wdrożona baza poziomów i ważony bonus stroju. |
| 6. Forma | Dodano stałe bonusy poziomów do wspólnego modułu reguł; brak progów wyników i automatycznego naliczania. |
| 7. Morale | Dodano tabelę bonusów i zdarzeń do wspólnego modułu reguł; brak wartości początkowej i automatycznego naliczania. |
| 8. Weekend / Puchar Świata | Dodano stałe formatu 72 uczestników, 50 kwalifikujących się i 30 w II serii; brak backendu konkursowego i wspólnego zestawu botów/graczy. |
| 9. Punktacja | Dodano jawne reguły punktów za odległość, wiatr oraz punkty i nagrody za miejsca 1–30. Ocena sędziowska i pełna suma skoku wymagają doprecyzowania. |
| 10. LIVE | Dodano oś czasu ujawniania informacji w 60-sekundowym skoku; brak podpiętej transmisji do rzeczywistych skoków. |
| 11. Finanse | Dodano tabelę nagród za miejsca 1–30; brak rozliczania wypłat i systemu fan clubu. |
| 12. Sklep | Wdrożony zakup wyposażenia przez kontrolowaną funkcję bazodanową. |
| 13. Zdarzenia losowe | Dodano konfigurację częstotliwości i skutków; brak losowania, historii i obsługi kontuzji w zawodach/treningu. |
| 14. Kalendarz | Istnieje statyczny kalendarz referencyjny; nie jest podłączony do harmonogramu konkursów. |
| 15. Wiek / kariera | Nowi zawodnicy startują w wieku 16 lat; dodano stałe 20 tygodni sezonu, 2 tygodnie przerwy i +1 rok na sezon; brak automatycznego zwiększania wieku. |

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

