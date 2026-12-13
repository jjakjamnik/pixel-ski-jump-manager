# Inwentaryzacja — Pixel Ski Jump Manager

Audyt źródła wykonano na gałęzi `odbudowa-projektu`, commit `14eb2a963f84f0412336fbb40e807078dae9d1b7`. Oryginalna gałąź `main` nie była modyfikowana.

## Stan źródłowy

- 205 plików w 13 katalogach; 14 HTML, 1 CSS, 2 Markdown, 1 TXT, 177 PNG i 9 PSD.
- Łączny rozmiar: ok. 16,8 MB.
- `grafika/`: 103 pliki gotowych zasobów; `gra/`: 84 pliki robocze i źródłowe.
- Brakowało plików JavaScript, JSON, logiki gry i backendu.

## Strony

| Plik | Co zawiera | Decyzja |
|---|---|---|
| `index.html` | Powitanie i formularz rejestracji mailto | Nowa strona główna; stary plik w legacy |
| `dane.html` | Profil, umiejętności i wyposażenie | Zachować dane makiety, przebudować widok |
| `kariera.html` | Tabela sezonu i wyników | Zachować jako referencję |
| `kalendarz.html` | Terminarz i lokalizacje zawodów | Zachować; daty weryfikować osobno |
| `pucharswiata.html` | Duża makieta kwalifikacji, serii i klasyfikacji | Kluczowy materiał referencyjny |
| `skocznie.html` | Lista skoczni, K, HS i rekordy | Zachować jako bazę obiektów |
| `gogle.html`, `kask.html`, `kombinezon.html`, `narty.html`, `spodnie.html` | Pięć stron sklepu i poziomów wyposażenia | Docelowo wspólny moduł sklepu |
| `mailbox.html` | Makieta wiadomości; treść wspomina wybór treningu | Zachować jako referencję, uporządkować później |
| `news.html` | Testowe aktualności i komentarze | Zachować jako makietę |
| `podrecznik.html` | Tabele tygodnia, poziomów umiejętności i nagród | Zachować jako materiał referencyjny |
| `index.html.txt` | Instrukcja z szablonu HTML, nie kod gry | Archiwum |

## Wykryte problemy

1. Wszystkie 14 stron powielały ten sam nagłówek, menu, stopkę i skrypt zegara.
2. Wszystkie 14 stron linkowały do nieistniejącego `trening.html`.
3. Powtarzały się identyfikatory HTML (`MENU_NAGLOWEK`, `TRESC`); występowały też zagnieżdżone elementy o tym samym ID.
4. Layout opierał się na stałej szerokości 770 px i float.
5. Zegar był powielony inline na każdej stronie.
6. Dane profilu, kalendarza, wyników, sklepu i skoczni były statyczne.
7. Rejestracja używała `mailto:`, a więc nie była systemem kont.
8. Pięć stron wyposażenia miało powielony układ.
9. README zawierał wyłącznie tytuł i krótki opis.

Nie wykryto brakujących lokalnych obrazków używanych w starym HTML. Wspólny uszkodzony odnośnik dotyczył strony treningu.

## Grafika

- `grafika/` zawiera gotowe bannery, flagi, medal, elementy wyposażenia i podglądy.
- `gra/` zawiera materiały robocze, PSD, podglądy i zestawy elementów zawodnika.
- PSD zachowano bez konwersji; pozostają źródłami do późniejszej edycji.

## Nowa struktura

```
/
├── index.html
├── README.md
├── .nojekyll
├── pages/                 # podstrony gry
├── assets/
│   ├── css/style.css
│   ├── js/app.js
│   ├── images/            # dawne grafika/
│   └── source/            # dawne gra/
├── docs/INVENTORY.md
└── legacy/
    ├── pages/             # niezmienione oryginały HTML
    ├── style.css
    ├── README-original.md
    └── index.html.txt
```

## Wykonane porządki

- Gotowe obrazy przeniesiono do `assets/images/`; materiały robocze do `assets/source/`.
- Oryginalne HTML i CSS zachowano w `legacy/` do porównań.
- Wspólny szablon przepisano do HTML5; CSS i JS są współdzielone.
- Dodano responsywny układ, mobilne menu i wspólny zegar.
- Dodano brakującą stronę treningu jako makietę. Nie udaje ona działającego zapisu ani naliczania treningu.
- Zachowano tabele i treści źródłowe; nie poprawiano po cichu sprzeczności z dokumentacją mechanik.

## Poza zakresem

Logowanie, backend, zapis kariery, symulacja skoków, rozliczanie treningu i zawodów pozostają do wdrożenia w kolejnych etapach.
