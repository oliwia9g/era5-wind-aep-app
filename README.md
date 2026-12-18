# ERA5 Wind AEP

🇵🇱 Polski | [🇬🇧 English](README.en.md)

Aplikacja webowa do estymacji **rocznej produkcji energii (AEP)** lądowych turbin wiatrowych w dowolnym miejscu w Polsce na podstawie godzinowych danych reanalizy **ERA5**. Zbudowana w R z wykorzystaniem frameworka **Shiny**.

Projekt powstał w ramach pracy inżynierskiej na Akademii Górniczo-Hutniczej im. Stanisława Staszica w Krakowie (Wydział Geodezji Górniczej i Inżynierii Środowiska, kierunek Informatyka Geoprzestrzenna).

![Współczynnik wykorzystania mocy turbiny Nordex N131/3000 na wysokości 120 m w Polsce](wyniki_rozdz4/rys_4_7_mapa_cf.png)

## Funkcje

- **Dowolna lokalizacja w Polsce.** Punkt wybiera się na mapie albo wyszukuje po nazwie miejscowości lub adresie (Nominatim). Dane godzinowe są interpolowane z najbliższych węzłów siatki ERA5 metodą odwrotnych odległości (IDW).
- **Fizyczny model profilu wiatru:**
  - godzinowe klasy stabilności Pasquilla-Gifforda-Turnera (PGT);
  - długość Monina-Obukhova z zależności Goldera;
  - poprawka stabilności Busingera-Dyera z ograniczeniem z/L ≤ 1.

  Prędkością odniesienia profilu jest prędkość wiatru ERA5 na 100 m.
- **Godzinowa korekta gęstości powietrza** z ciśnienia, temperatury i punktu rosy (temperatura wirtualna). Zgodnie z IEC 61400-12-1 dla turbin z regulacją kąta łopat krzywa mocy jest odczytywana dla prędkości znormalizowanej v·(ρ/ρ₀)^(1/3).
- **Straty i oblodzenie.** Regulowane straty systemowe oraz opcjonalny model oblodzenia łopat.
- **Wskaźniki:** AEP, współczynnik wykorzystania mocy (CF) i uniknięta emisja CO₂ (wskaźnik KOBiZE).
- **Interaktywne wyniki:**
  - róża wiatrów i dopasowanie rozkładu Weibulla (MLE);
  - produkcja w cyklu dobowym i miesięcznym, diagram przepływu energii;
  - ranking turbin, kontrola profilu pionowego wiatru, weryfikacja profilu;
  - eksport pełnego wyniku godzinowego do pliku CSV.
- **Sześć modeli turbin** z krzywymi mocy producentów z otwartej bazy OEDB (rozpowszechnianej z biblioteką windpowerlib).

## Struktura repozytorium

```
.
├── Skrypty/
│   ├── pobieranie.R            # 1. pobranie danych ERA5 z API Copernicus CDS
│   ├── przetwarzanie.R         # 2. wyodrębnienie szeregów godzinowych dla 657 węzłów -> CSV
│   ├── wykres_goldera.R        # rysunek: 1/L w zależności od szorstkości (kod modelu z aplikacji)
│   ├── analiza_gestosci_piasta.R # wpływ przeliczenia gęstości powietrza na wysokość piasty
│   └── wyniki_rozdzial4.R      # rozdział 4 pracy: weryfikacja, lokalizacje, wrażliwość, mapy
├── aplikacja/                  # aplikacja Shiny
│   ├── app.R                   # interfejs i logika serwera
│   ├── R/
│   │   ├── konfiguracja.R      # stałe fizyczne, parametry modelu, katalog turbin
│   │   ├── dane.R              # indeks węzłów, interpolacja IDW, wczytywanie danych
│   │   ├── silnik.R            # silnik obliczeniowy (profil, gęstość, straty, AEP)
│   │   ├── wykresy.R           # wykresy plotly
│   │   └── ui_komponenty.R     # elementy interfejsu i teksty podpowiedzi
│   ├── www/                    # CSS, JavaScript (animacja wiatru, symulator turbiny, wyszukiwarka), czcionki, granice
│   ├── dane_turbin/            # parametry i krzywe mocy turbin (z bazy OEDB)
│   ├── przygotuj_dane.R        # 3. konwersja CSV -> pliki .rds używane przez aplikację
│   └── przygotuj_turbiny.R     # (opcjonalnie) odtworzenie katalogu turbin z bazy OEDB
├── dane/
│   └── dane_rds_2025/          # przetworzone dane ERA5 2025 dla aplikacji (657 węzłów, .rds)
├── wyniki_rozdz4/              # tabele (CSV) i rysunki wygenerowane skryptem wyniki_rozdzial4.R
├── wdroz_shinyapps.R           # wdrożenie aplikacji na shinyapps.io
├── .Renviron.example           # wzór pliku z danymi dostępowymi do API CDS
└── Inz.Rproj
```

## Wymagania

- R w wersji ≥ 4.1 (testowano na R 4.6.1) i RStudio (zalecane)
- Pakiety potrzebne do działania aplikacji:

  ```r
  install.packages(c("shiny", "bslib", "leaflet", "plotly", "DT",
                     "fitdistrplus", "dplyr", "htmltools", "htmlwidgets"))
  ```

- Dodatkowe pakiety dla skryptów pobierania, przetwarzania i analizy danych:

  ```r
  install.packages(c("ecmwfr", "tidync", "lubridate", "sf",
                     "rnaturalearth", "keyring", "ggplot2"))
  ```

- Bezpłatne konto w [Copernicus Climate Data Store](https://cds.climate.copernicus.eu/) z kluczem API (tylko do odtworzenia danych od zera).

## Uruchomienie

Wersja online: https://oliwia9g.shinyapps.io/ERA5-wind-aep-app/

### Lokalnie (pełna wersja z danymi ERA5)

Repozytorium zawiera przetworzone dane ERA5 z 2025 roku (folder `dane/dane_rds_2025`, ok. 355 MB), więc aplikacja działa od razu po pobraniu:

1. Sklonuj repozytorium albo pobierz je jako ZIP (**Code → Download ZIP**) i otwórz `Inz.Rproj` w RStudio.
2. Zainstaluj pakiety z sekcji „Wymagania”.
3. Uruchom aplikację:

   ```r
   shiny::runApp("aplikacja")
   ```

W prawym górnym rogu aplikacji powinien być widoczny napis „ERA5 2025, 657 węzłów”. Jeśli folderu z danymi brakuje, aplikacja uruchamia się w **trybie demonstracyjnym** z syntetycznym rokiem danych o tej samej strukturze.

### Odtworzenie danych od zera (opcjonalnie)

Surowych plików ERA5 (NetCDF) nie ma w repozytorium. Aby przygotować dane samodzielnie:

1. **Dane dostępowe do API.** Skopiuj `.Renviron.example` jako `.Renviron` w głównym folderze projektu, wpisz swój e-mail i klucz API z CDS, a następnie zrestartuj R. Plik `.Renviron` jest wykluczony z Gita.
2. **Pobranie danych.** Uruchom `Skrypty/pobieranie.R` z głównego folderu projektu. Skrypt zamawia 12 miesięcznych plików ERA5 z 2025 roku dla obszaru Polski.
3. **Przetworzenie danych.** Uruchom `Skrypty/przetwarzanie.R`. Skrypt wyodrębnia szeregi godzinowe dla węzłów lądowych i zapisuje osobny plik CSV dla każdego węzła. Wynik przenieś do folderu `dane/dane_punkty_2025_657/`.
4. **Przygotowanie danych dla aplikacji.** Uruchom `aplikacja/przygotuj_dane.R` z katalogiem roboczym ustawionym na `aplikacja/`. Skrypt zapisuje pliki `.rds`, indeks węzłów i miesięczny atlas wiatru do folderu `dane/dane_rds_2025/`.

Ścieżki do folderów z danymi można zmienić w pliku `aplikacja/R/konfiguracja.R` (`FOLDER_RDS`, `FOLDER_DANYCH`).

### Wdrożenie na shinyapps.io

```r
source("wdroz_shinyapps.R")
```

Skrypt kopiuje dane do folderu aplikacji, wysyła aplikację i usuwa kopię. Serwery shinyapps.io wymagają pakietu `terra` w wersji 1.8-x (szczegóły w nagłówku skryptu).

### Odtworzenie wyników z pracy

Po przygotowaniu danych uruchom z głównego folderu projektu:

```r
source("Skrypty/wyniki_rozdzial4.R")   # tabele i rysunki -> wyniki_rozdz4/
source("Skrypty/wykres_goldera.R")     # rysunek zależności Goldera
source("Skrypty/analiza_gestosci_piasta.R")   # gęstość powietrza na wysokości piasty
```

Skrypty korzystają z silnika obliczeniowego aplikacji, więc wyniki są identyczne z wartościami wyświetlanymi w aplikacji.

## Wyniki (ERA5, 2025, 657 węzłów)

Weryfikacja profilu wiatru polega na wyznaczeniu prędkości na 100 m z prędkości na 10 m i porównaniu jej z ERA5 na 100 m dla 5 755 320 godzin:

| Wariant profilu | MB [m/s] | MGE [m/s] | RMSE [m/s] | r |
|---|---|---|---|---|
| **P1: Businger-Dyer, z/L ≤ 1 (model w aplikacji)** | **0,08** | **0,84** | **1,08** | **0,935** |
| P2: profil obojętny | 0,17 | 0,92 | 1,11 | 0,923 |
| P3: Businger-Dyer bez ograniczenia z/L | 0,78 | 1,43 | 2,46 | 0,730 |
| P4: Beljaars-Holtslag | 0,38 | 1,04 | 1,42 | 0,889 |
| P5: prędkość tarcia pobrana bezpośrednio z ERA5 | −2,89 | 2,89 | 3,16 | 0,886 |

MB – błąd średni, MGE – średni błąd bezwzględny, RMSE – pierwiastek błędu średniokwadratowego, r – współczynnik korelacji.

Dla turbiny Nordex N131/3000 na wysokości 120 m przy stratach 10% mediana współczynnika wykorzystania mocy w Polsce wynosi **33,6%**. Wartości mieszczą się w przedziale od 6,8% na południu kraju do 50,0% na wybrzeżu Bałtyku.

## Źródła danych i licencje

- **ERA5 hourly data on single levels**: Copernicus Climate Change Service (C3S), [doi:10.24381/cds.adbb2d47](https://doi.org/10.24381/cds.adbb2d47), na licencji Copernicus
- **Krzywe mocy turbin**: [OEDB przez windpowerlib](https://github.com/wind-python/windpowerlib) (licencja MIT, zob. `aplikacja/dane_turbin/LICENSE_windpowerlib.txt`)
- **Granice Polski i województw**: [Natural Earth](https://www.naturalearthdata.com/) (domena publiczna)
- **Mapa podkładowa i wyszukiwanie adresów**: © autorzy [OpenStreetMap](https://www.openstreetmap.org/copyright) (ODbL), Nominatim
- **Zdjęcia satelitarne**: Esri World Imagery
- **Czcionka**: Inter (SIL Open Font License, zob. `aplikacja/www/fonts/OFL.txt`)
- **Wskaźnik emisyjności CO₂**: KOBiZE, wskaźnik dla energii elektrycznej wytworzonej w jednostkach spalania paliw, dane za 2024 rok

## Autorka

**Oliwia Grądzka**, Akademia Górniczo-Hutnicza w Krakowie
