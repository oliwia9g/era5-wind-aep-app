# ERA5 Wind AEP

🇵🇱 Polski | [🇬🇧 English](README.en.md)

Aplikacja webowa do estymacji **rocznej produkcji energii (AEP)** lądowych turbin wiatrowych w dowolnym miejscu w Polsce na podstawie godzinowych danych reanalizy **ERA5** z 2025 roku. Zbudowana w R z wykorzystaniem frameworka **Shiny**.

Projekt powstał w ramach pracy inżynierskiej na Akademii Górniczo-Hutniczej im. Stanisława Staszica w Krakowie (Wydział Geodezji Górniczej i Inżynierii Środowiska, kierunek Informatyka Geoprzestrzenna).

**Wersja online:** https://oliwia9g.shinyapps.io/ERA5-wind-aep-app/

![Współczynnik wykorzystania mocy turbiny Nordex N131/3000 na wysokości 120 m w Polsce](wyniki_rozdz4/rys_4_7_mapa_cf.png)

## Spis treści

- [Do czego służy aplikacja](#do-czego-służy-aplikacja)
- [Funkcje aplikacji](#funkcje-aplikacji)
- [Model obliczeniowy](#model-obliczeniowy)
- [Katalog turbin](#katalog-turbin)
- [Struktura repozytorium](#struktura-repozytorium)
- [Wymagania](#wymagania)
- [Uruchomienie](#uruchomienie)
- [Wyniki (ERA5, 2025, 657 węzłów)](#wyniki-era5-2025-657-węzłów)
- [Ograniczenia](#ograniczenia)
- [Źródła danych i licencje](#źródła-danych-i-licencje)
- [Jak cytować](#jak-cytować)
- [Autorka](#autorka)

## Do czego służy aplikacja

Aplikacja jest przeznaczona do **wstępnej oceny lokalizacji** turbiny wiatrowej, czyli do etapu, na którym porównuje się kilka miejsc i modeli turbin przed zleceniem kosztownych pomiarów wiatru. Pokazuje też krok po kroku, skąd bierze się wynik, dlatego może służyć celom dydaktycznym.

W odróżnieniu od narzędzi opartych na wartościach średnich wieloletnich aplikacja liczy produkcję **dla każdej z 8760 godzin roku**, z godzinową klasą stabilności atmosfery, godzinową gęstością powietrza i opcjonalnym oblodzeniem. Pozwala to analizować nie tylko roczny uzysk, ale też jego zmienność w ciągu doby i roku.

## Funkcje aplikacji

Interfejs składa się z panelu bocznego i pięciu zakładek, jest dostępny w motywie jasnym i ciemnym, a układ dostosowuje się do szerokości ekranu. Wszystkie godziny podawane są w czasie UTC, zgodnie z danymi ERA5.

**Panel konfiguracji (4 kroki)**
- **Lokalizacja:** kliknięcie na mapie albo wyszukiwarka nazw miejscowości, adresów i współrzędnych (Nominatim). Na mapie widać węzły ERA5 użyte w interpolacji; grubość linii odpowiada wadze IDW.
- **Turbina:** jeden z sześciu modeli i wysokość piasty 80–160 m.
- **Teren:** szorstkość podłoża z ERA5 (zmienna w ciągu roku) albo stała: 0,03 m (otwarte pole), 0,1 m (niskie uprawy), 0,5 m (las, zabudowa).
- **Straty:** straty systemowe 0–30% (domyślnie 10%) i przełącznik oblodzenia łopat.

Obliczenia uruchamia przycisk „Oblicz uzysk”. Po zmianie parametrów aplikacja sygnalizuje, że wyświetlane wyniki są nieaktualne.

**Przegląd**
- animowana mapa średniego miesięcznego pola wiatru na 100 m (podkład stonowany, OpenStreetMap lub zdjęcia satelitarne);
- dane ERA5 dla punktu: odległość do węzła, wysokość terenu, średnia prędkość na 100 m, temperatura, szorstkość;
- wskaźniki główne: AEP [MWh], średnia prędkość na piaście, CF [%], uniknięta emisja CO₂ [t/rok];
- diagram przepływu energii (Sankey): od energii wiatru, przez granicę Betza i charakterystykę turbiny, do AEP netto;
- czas pracy turbiny w roku: postój, praca częściowa, moc nominalna, wyłączenie przy silnym wietrze;
- symulator pracy turbiny odtwarzający rok 2025 godzina po godzinie.

**Wiatr**
- róża wiatrów na wysokości piasty (16 sektorów, 5 przedziałów prędkości);
- histogram prędkości z dopasowanym rozkładem Weibulla (metoda największej wiarygodności, pakiet `fitdistrplus`);
- stabilność atmosfery w ciągu doby (klasy PGT) i częstość klas w trzech grupach równowagi: chwiejna (A–C), obojętna (D), stała (E–G);
- statystyki wiatru na 10 m, 100 m i wysokości piasty (średnia, mediana, 90. percentyl, k i c Weibulla, maksymalny poryw);
- weryfikacja profilu wiatru dla wybranego punktu (MB, RMSE i r).

**Energia**
- średni profil dobowy mocy według pór roku;
- produkcja miesięczna z energią utraconą przez oblodzenie i straty;
- mapa ciepła średniej mocy: miesiąc × godzina;
- bilans energii (wykres kaskadowy): produkcja brutto → korekta gęstości → oblodzenie → straty → AEP netto.

**Turbina**
- krzywa mocy z rozkładem godzin pracy w przedziałach prędkości;
- kontrola profilu pionowego wiatru: profil od ERA5 na 100 m (używany do AEP) i profil kontrolny od ERA5 na 10 m;
- ranking wszystkich sześciu turbin według AEP i CF dla tych samych ustawień;
- karta parametrów turbiny z odnośnikami do karty technicznej i bazy OEDB.

**Dane i metoda**
- opis siedmiu kroków obliczeń, źródła danych i metod;
- eksport pełnego wyniku godzinowego do pliku CSV (m.in. prędkość na 10 m, 100 m i piaście, kierunek, gęstość, prędkość znormalizowana, klasa PGT, długość Monina-Obukhova, moc przed i po korekcie gęstości, moc netto).

## Model obliczeniowy

1. **Interpolacja przestrzenna.** Szereg godzinowy dla punktu jest średnią ważoną odwrotnością kwadratu odległości (IDW) z maksymalnie czterech najbliższych węzłów ERA5 w promieniu 40 km; odległość liczona jest wzorem haversine. Szorstkość jest uśredniana logarytmicznie. Punkt bliżej niż 1 km od węzła korzysta bezpośrednio z jego danych.
2. **Klasa stabilności PGT** dla każdej godziny z prędkości wiatru na 10 m, promieniowania słonecznego (w dzień, progi 300 i 600 W/m²) i zachmurzenia (w nocy). Tabela w aplikacji jest zmodyfikowaną wersją tabeli Pasquilla (1961): przedziały prędkości 2/3/4/6 m/s zamiast 2/3/5/6 m/s, klasa D zamiast E w pochmurną noc przy 2–3 m/s oraz klasy D/G w nocy przy prędkości poniżej 2 m/s. Porównanie z oryginalną tabelą jest w sekcji [Wyniki](#wyniki-era5-2025-657-węzłów).
3. **Długość Monina-Obukhova** z zależności Goldera aproksymowanych liniowo względem log z₀ (Seinfeld i Pandis); klasy pośrednie są średnią klas sąsiednich, klasa G jest traktowana jak F.
4. **Profil pionowy wiatru:** profil logarytmiczny z poprawką stabilności Busingera-Dyera (postać Paulsona w warunkach chwiejnych, postać liniowa ograniczona do z/L ≤ 1 w warunkach stałych). Prędkość tarcia jest dobierana tak, aby profil przechodził przez prędkość ERA5 na 100 m, dlatego prędkością odniesienia profilu jest wiatr ERA5 na 100 m.
5. **Gęstość powietrza i krzywa mocy.** Gęstość liczona co godzinę z ciśnienia, temperatury i punktu rosy (temperatura wirtualna, prężność pary wodnej ze wzoru Magnusa w postaci Boltona). Zgodnie z normą PN-EN IEC 61400-12-1:2023-06 (identyczną z IEC 61400-12-1:2022) dla turbin z regulacją kąta łopat moc odczytuje się z krzywej dla prędkości znormalizowanej v·(ρ/ρ₀)^(1/3), ρ₀ = 1,225 kg/m³. O wyłączeniu turbiny decyduje rzeczywista prędkość na wysokości piasty, a nie prędkość znormalizowana.
6. **Oblodzenie i straty.** Oblodzenie jest możliwe przy T ≤ 0 °C i T − T_d ≤ 1,5 °C (moc × 0,8). Straty systemowe 0–30% (domyślnie 10%, na podstawie przeglądu literatury).
7. **Wskaźniki:** AEP jako suma mocy netto z 8760 godzin, CF = AEP / (P_nom · 8760 h), uniknięta emisja CO₂ ze wskaźnikiem KOBiZE 0,717 t/MWh (energia elektryczna z jednostek spalania paliw, dane za 2024 rok).

Pełny opis modelu, wzory i źródła są w pracy inżynierskiej.

## Katalog turbin

| Turbina | Moc nominalna | Średnica wirnika | Moc jednostkowa |
|---|---|---|---|
| Vestas V90-2.0 | 2,0 MW | 90 m | 314 W/m² |
| GE 2.75-120 | 2,75 MW | 120 m | 243 W/m² |
| Nordex N131/3000 | 3,0 MW | 131 m | 223 W/m² |
| Vestas V126-3.45 | 3,45 MW | 126 m | 277 W/m² |
| Siemens SWT-3.6-130 | 3,6 MW | 130 m | 271 W/m² |
| Enercon E-141 EP4 | 4,2 MW | 141 m | 269 W/m² |

Wszystkie turbiny są regulowane kątem ustawienia łopat (pitch). Krzywe mocy pochodzą z otwartej bazy OEDB rozpowszechnianej z biblioteką windpowerlib. Katalog można rozszerzyć o kolejne modele z bazy OEDB, dopisując je w skrypcie `aplikacja/przygotuj_turbiny.R`.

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
source("Skrypty/wyniki_rozdzial4.R", encoding = "UTF-8")   # tabele i rysunki -> wyniki_rozdz4/
source("Skrypty/wykres_goldera.R")                        # rysunek zależności Goldera
source("Skrypty/analiza_gestosci_piasta.R")               # gęstość powietrza na wysokości piasty
```

Skrypty korzystają z silnika obliczeniowego aplikacji, więc wyniki są identyczne z wartościami wyświetlanymi w aplikacji. Podsumowanie liczbowe zapisywane jest w pliku `wyniki_rozdz4/podsumowanie_rozdz4.txt`.

## Wyniki (ERA5, 2025, 657 węzłów)

### Weryfikacja profilu wiatru

Prędkość na 100 m wyznaczono z prędkości ERA5 na 10 m i porównano z prędkością ERA5 na 100 m dla wszystkich 5 755 320 godzin:

| Wariant profilu | MB [m/s] | MGE [m/s] | RMSE [m/s] | r |
|---|---|---|---|---|
| **P1: Businger-Dyer, z/L ≤ 1 (model w aplikacji)** | **0,08** | **0,84** | **1,08** | **0,935** |
| P2: profil obojętny | 0,17 | 0,92 | 1,11 | 0,923 |
| P3: Businger-Dyer bez ograniczenia z/L | 0,78 | 1,43 | 2,46 | 0,730 |
| P4: Beljaars-Holtslag | 0,38 | 1,04 | 1,42 | 0,889 |
| P5: prędkość tarcia pobrana bezpośrednio z ERA5 | −2,89 | 2,89 | 3,16 | 0,886 |
| P6: prawo potęgowe, α = 1/7 | −1,07 | 1,17 | 1,45 | 0,926 |
| P7: prawo potęgowe, α zależne od z₀ (Counihan) | −0,28 | 0,88 | 1,04 | 0,926 |
| P1 z oryginalną tabelą PGT Pasquilla | 0,35 | 0,97 | 1,30 | 0,907 |

MB – błąd średni, MGE – średni błąd bezwzględny, RMSE – pierwiastek błędu średniokwadratowego, r – współczynnik korelacji.

- Model P1 ma najmniejszy błąd średni i średni błąd bezwzględny. Prawo potęgowe z wykładnikiem zależnym od szorstkości (P7) ma nieco mniejsze RMSE, ale większe MB i MGE; przewagą modelu jest to, że przyrost prędkości z wysokością zmienia się co godzinę zależnie od stabilności atmosfery.
- Największe błędy model ma przy równowadze stałej (klasy E–G, 12,7% godzin): MB 0,46 m/s, MGE 1,35 m/s. Przy równowadze chwiejnej MB wynosi −0,06 m/s, a przy obojętnej 0,09 m/s.
- Oryginalna tabela Pasquilla przypisuje równowadze stałej 27,5% godzin i daje wyraźnie gorsze dopasowanie niż tabela zmodyfikowana. Porównanie wykonano na tych samych danych, dlatego nie jest ono niezależnym potwierdzeniem modyfikacji.

### Wybrane lokalizacje (Nordex N131/3000, 120 m, straty 10%)

| Lokalizacja | Prędkość na piaście | AEP | CF |
|---|---|---|---|
| Słupsk | 7,36 m/s | 11 887 MWh | 45,2% |
| Poznań | 6,15 m/s | 8 747 MWh | 33,3% |
| Siedlce | 6,12 m/s | 8 739 MWh | 33,3% |
| Kraków | 4,98 m/s | 5 683 MWh | 21,6% |

### Potencjał wiatrowy Polski

Dla turbiny Nordex N131/3000 na wysokości 120 m przy stratach 10% mediana współczynnika wykorzystania mocy w Polsce wynosi **33,6%** (średnia 33,2%). Wartości mieszczą się w przedziale od 6,8% na południu kraju do 50,0% na wybrzeżu Bałtyku; CF powyżej 40% występuje w 38 węzłach, a poniżej 20% w 18 węzłach.

### Analiza wrażliwości (zmiana AEP względem ustawień domyślnych)

| Zmiana | Wpływ na AEP |
|---|---|
| profil obojętny zamiast P1 | od −0,2% do +1,3% |
| Businger-Dyer bez ograniczenia z/L | od +1,6% do +4,0% |
| pominięcie korekty gęstości | od −0,8% do +1,3% |
| gęstość przeliczona na wysokość piasty | od −0,8% do −0,5% |
| stała szorstkość zamiast ERA5 | od −3,8% do +0,8% |
| oblodzenie łopat | od −0,8% do −0,2% |
| straty 5% lub 15% zamiast 10% | ±5,6% |
| wysokość piasty 160 m zamiast 80 m | CF wyższy o 4,9–8,7 punktu procentowego |

Zakresy dotyczą czterech lokalizacji z tabeli powyżej. Osobna analiza dla 40 węzłów ERA5 rozmieszczonych co 1° (`Skrypty/analiza_gestosci_piasta.R`) pokazuje, że liczenie gęstości powietrza przy gruncie zamiast na wysokości piasty zawyża AEP średnio o 0,8% (od 0,5% do 0,9%).

### Cykl dobowy

Na wysokości 10 m wiatr jest najsilniejszy w dzień, a na wysokości 100 m i wyżej – w nocy. Na wysokości piasty turbiny wiatr jest więc średnio silniejszy w nocy niż w dzień. Gwałtowny spadek prędkości między 9 a 10 UTC nie jest zjawiskiem fizycznym, tylko cechą danych ERA5 związaną z granicą 12-godzinnych okien asymilacji danych.

## Ograniczenia

- Analiza obejmuje jeden rok (2025), więc nie uwzględnia zmienności międzyrocznej.
- Rozdzielczość ERA5 (ok. 31 km) nie odwzorowuje lokalnej rzeźby terenu i pokrycia, co ma największe znaczenie w górach.
- Krzywe mocy dotyczą średnich 10-minutowych, a dane ERA5 są godzinowe i uśrednione przestrzennie, więc wygładzają krótkotrwałe wahania prędkości.
- Obliczenia dotyczą pojedynczej turbiny i nie uwzględniają strat od wzajemnego zacieniania turbin w farmie.
- Teoria Monina-Obukhova obowiązuje w warstwie przyziemnej; przy równowadze stałej, gdy warstwa graniczna jest płytka, wysokość piasty może przekraczać jej zasięg.
- Weryfikacja obejmuje ekstrapolację z 10 na 100 m i ma charakter wewnętrzny (ERA5 wobec ERA5); odcinek od 100 m do wysokości piasty nie został bezpośrednio zweryfikowany.
- Klasa PGT nie uwzględnia reguły Pasquilla dla godzin wokół wschodu i zachodu słońca, co powoduje zaniżenie prędkości w godzinach wokół wschodu i zachodu słońca.
- Gęstość powietrza i warunek oblodzenia wyznaczane są dla poziomu gruntu, a nie dla wysokości piasty.

## Źródła danych i licencje

- **ERA5 hourly data on single levels**: Copernicus Climate Change Service (C3S), [doi:10.24381/cds.adbb2d47](https://doi.org/10.24381/cds.adbb2d47), na licencji Copernicus
- **Krzywe mocy turbin**: [OEDB przez windpowerlib](https://github.com/wind-python/windpowerlib) (licencja MIT, zob. `aplikacja/dane_turbin/LICENSE_windpowerlib.txt`)
- **Granice Polski i województw**: [Natural Earth](https://www.naturalearthdata.com/) (domena publiczna)
- **Mapa podkładowa i wyszukiwanie adresów**: © autorzy [OpenStreetMap](https://www.openstreetmap.org/copyright) (ODbL), Nominatim
- **Zdjęcia satelitarne**: Esri World Imagery
- **Czcionka**: Inter (SIL Open Font License, zob. `aplikacja/www/fonts/OFL.txt`)
- **Wskaźnik emisyjności CO₂**: KOBiZE, wskaźnik dla energii elektrycznej wytworzonej w jednostkach spalania paliw, dane za 2024 rok

## Jak cytować

Wersja kodu opisana w pracy inżynierskiej jest oznaczona tagiem `v1.0`.

> Grądzka O. (2026). *ERA5 Wind AEP* (wersja 1.0) [kod źródłowy]. https://github.com/oliwia9g/era5-wind-aep-app

## Autorka

**Oliwia Grądzka**, Akademia Górniczo-Hutnicza w Krakowie, 2026 r.
