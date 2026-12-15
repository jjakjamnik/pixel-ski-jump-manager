# Pixel Ski Jump Manager

Przeglądarkowy menedżer skoków narciarskich inspirowany klasycznymi managerami skoków.

## Uruchomienie

Strona główna: [index.html](index.html)

Projekt jest publikowany jako statyczna strona przez GitHub Pages. Część funkcji korzysta z Supabase (uwierzytelnianie, dane zawodnika, wyposażenie i obsługa zawodów), więc do ich działania wymagane jest połączenie z backendem.

## Struktura

- `pages/` — podstrony gry.
- `assets/css/` — style i układ interfejsu.
- `assets/js/` — logika frontendu, sklepu, profilu, treningu, kalendarza i transmisji.
- `assets/images/` — grafiki wykorzystywane przez stronę.
- `assets/source/` — materiały źródłowe i grafiki wyposażenia.
- `docs/` — dokumentacja, status mechanik i materiały techniczne.
- `legacy/` — zachowane pliki wcześniejszej wersji.

## Aktualny stan

- Profil zawodnika, sklep z wyposażeniem, trening, kalendarz, Puchar Świata i widok transmisji mają przygotowane widoki oraz skrypty.
- Integracja sklepu obsługuje pięć kategorii wyposażenia. W repozytorium znajdują się obecnie grafiki wariantów 00–08 dla każdej kategorii (45 plików); dalsze poziomy i brakujące warianty wymagają odzyskania materiałów źródłowych.
- Sylwetka w profilu korzysta z osobnych warstw wyposażenia poziomu podstawowego.
- Szczegółowy opis wdrożonych mechanik, ograniczeń i decyzji projektowych znajduje się w `docs/MECHANICS_IMPLEMENTATION_STATUS.md`.
- Automatyczne kontrole GitHub Actions obejmują testy reguł mechanik oraz budowanie strony GitHub Pages.

Dokumentacja opisuje stan kodu i nie zastępuje testów całej gry z poziomu przeglądarki ani weryfikacji operacji na koncie Supabase.

## Zasady pracy

Zmiany wprowadzamy etapami i wykonujemy kopię zapasową przed większymi porządkami. Nie usuwamy plików tylko dlatego, że wyglądają na nieużywane — najpierw sprawdzamy odwołania. Nie zmieniamy zasad gry, cen, bonusów ani danych backendu bez uzgodnienia.
