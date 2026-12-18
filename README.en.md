# ERA5 Wind AEP

[🇵🇱 Polski](README.md) | 🇬🇧 English

A web application for estimating the **Annual Energy Production (AEP)** of onshore wind turbines anywhere in Poland, based on hourly **ERA5** reanalysis data for 2025. Built in R with **Shiny**.

The project was developed as part of an engineering thesis at the AGH University of Krakow (Faculty of Geo-Data Science, Geodesy, and Environmental Engineering; programme: Geospatial Informatics).

**Online version:** https://oliwia9g.shinyapps.io/ERA5-wind-aep-app/

![Capacity factor of a Nordex N131/3000 turbine at 120 m hub height across Poland](wyniki_rozdz4/rys_4_7_mapa_cf.png)

Code comments, file names and the user interface are in Polish.

## Contents

- [What the application is for](#what-the-application-is-for)
- [Features](#features)
- [Calculation model](#calculation-model)
- [Turbine catalogue](#turbine-catalogue)
- [Repository structure](#repository-structure)
- [Requirements](#requirements)
- [Getting started](#getting-started)
- [Results (ERA5, 2025, 657 nodes)](#results-era5-2025-657-nodes)
- [Limitations](#limitations)
- [Data sources and licences](#data-sources-and-licences)
- [How to cite](#how-to-cite)
- [Author](#author)

## What the application is for

The application is meant for **preliminary site assessment** of a wind turbine: the stage at which several sites and turbine models are compared before commissioning costly wind measurements. It also shows step by step where the result comes from, so it can be used for teaching.

Unlike tools based on long-term mean values, the application computes production **for each of the 8,760 hours of the year**, with an hourly atmospheric stability class, hourly air density and optional blade icing. This makes it possible to look not only at the annual yield but also at how it varies over the day and the year.

## Features

The interface consists of a sidebar and five tabs, has a light and a dark theme, and adapts to the screen width. All times are in UTC, as in ERA5.

**Configuration sidebar (4 steps)**
- **Location:** click on the map or search for a town, address or coordinates (Nominatim). The map shows the ERA5 nodes used for interpolation; line width reflects the IDW weight.
- **Turbine:** one of six models and a hub height of 80–160 m.
- **Terrain:** surface roughness from ERA5 (varying over the year) or a fixed value: 0.03 m (open field), 0.1 m (low crops), 0.5 m (forest, built-up area).
- **Losses:** system losses of 0–30% (default 10%) and a blade icing switch.

The "Oblicz uzysk" (Calculate yield) button starts the calculation. When parameters change, the application marks the displayed results as out of date.

**Overview (Przegląd)**
- animated map of the mean monthly wind field at 100 m (muted basemap, OpenStreetMap or satellite imagery);
- ERA5 data for the point: distance to the node, terrain elevation, mean 100 m wind speed, temperature, roughness;
- key indicators: AEP [MWh], mean hub-height wind speed, CF [%], avoided CO₂ emissions [t/year];
- energy flow (Sankey) diagram: from wind energy, through the Betz limit and the turbine characteristic, to net AEP;
- turbine operating time over the year: standstill, partial load, rated power, high-wind cut-out;
- turbine simulator replaying 2025 hour by hour.

**Wind (Wiatr)**
- wind rose at hub height (16 sectors, 5 speed bins);
- speed histogram with a fitted Weibull distribution (maximum likelihood, `fitdistrplus` package);
- atmospheric stability over the day (PGT classes) and class frequencies in three stability groups: unstable (A–C), neutral (D), stable (E–G);
- wind statistics at 10 m, 100 m and hub height (mean, median, 90th percentile, Weibull k and c, maximum gust);
- wind profile verification for the selected point (MB, RMSE and r).

**Energy (Energia)**
- mean diurnal power profile by season;
- monthly production with energy lost to icing and losses;
- heatmap of mean power: month × hour;
- energy balance (waterfall chart): gross production → density correction → icing → losses → net AEP.

**Turbine (Turbina)**
- power curve with the distribution of operating hours across speed bins;
- vertical wind profile check: profile from ERA5 at 100 m (used for AEP) and a control profile from ERA5 at 10 m;
- ranking of all six turbines by AEP and CF for the same settings;
- turbine data card with links to the datasheet and the OEDB database.

**Data and method (Dane i metoda)**
- description of the seven calculation steps, data sources and methods;
- export of the full hourly result to CSV (including wind speed at 10 m, 100 m and hub height, direction, density, normalised speed, PGT class, Monin-Obukhov length, power before and after the density correction, net power).

## Calculation model

1. **Spatial interpolation.** The hourly series for a point is an inverse-distance-squared weighted mean (IDW) of up to four nearest ERA5 nodes within 40 km; distances use the haversine formula. Roughness is averaged logarithmically. A point closer than 1 km to a node uses that node's data directly.
2. **PGT stability class** for each hour from the 10 m wind speed, solar radiation (daytime, thresholds 300 and 600 W/m²) and cloud cover (night). The table in the application is a modified version of Pasquill's (1961) table: wind speed bins of 2/3/4/6 m/s instead of 2/3/5/6 m/s, class D instead of E on cloudy nights at 2–3 m/s, and classes D/G at night below 2 m/s. A comparison with the original table is given under [Results](#results-era5-2025-657-nodes).
3. **Monin-Obukhov length** from Golder's relations, approximated as linear in log z₀ (Seinfeld and Pandis); intermediate classes are the mean of the neighbouring classes, class G is treated as F.
4. **Vertical wind profile:** logarithmic profile with the Businger-Dyer stability correction (Paulson form in unstable conditions, linear form capped at z/L ≤ 1 in stable conditions). The friction velocity is chosen so that the profile passes through the ERA5 wind speed at 100 m, so the ERA5 100 m wind is the reference speed of the profile.
5. **Air density and power curve.** Density is computed every hour from pressure, temperature and dew point (virtual temperature, vapour pressure from the Magnus formula in Bolton's form). Following PN-EN IEC 61400-12-1:2023-06 (identical to IEC 61400-12-1:2022), for pitch-regulated turbines power is read from the curve at the normalised speed v·(ρ/ρ₀)^(1/3), ρ₀ = 1.225 kg/m³. Cut-out is decided by the actual hub-height wind speed, not the normalised speed.
6. **Icing and losses.** Icing is possible when T ≤ 0 °C and T − T_d ≤ 1.5 °C (power × 0.8). System losses of 0–30% (default 10%, based on a literature review).
7. **Indicators:** AEP as the sum of net power over 8,760 hours, CF = AEP / (P_rated · 8,760 h), avoided CO₂ emissions with the KOBiZE factor of 0.717 t/MWh (electricity from fuel-combustion plants, 2024 data).

The full description of the model, with equations and references, is in the thesis.

## Turbine catalogue

| Turbine | Rated power | Rotor diameter | Specific power |
|---|---|---|---|
| Vestas V90-2.0 | 2.0 MW | 90 m | 314 W/m² |
| GE 2.75-120 | 2.75 MW | 120 m | 243 W/m² |
| Nordex N131/3000 | 3.0 MW | 131 m | 223 W/m² |
| Vestas V126-3.45 | 3.45 MW | 126 m | 277 W/m² |
| Siemens SWT-3.6-130 | 3.6 MW | 130 m | 271 W/m² |
| Enercon E-141 EP4 | 4.2 MW | 141 m | 269 W/m² |

All turbines are pitch-regulated. Power curves come from the open OEDB database distributed with windpowerlib. The catalogue can be extended with further OEDB models by adding them in `aplikacja/przygotuj_turbiny.R`.

## Repository structure

```
.
├── Skrypty/
│   ├── pobieranie.R            # 1. download ERA5 data from the Copernicus CDS API
│   ├── przetwarzanie.R         # 2. extract hourly series for 657 land nodes -> CSV
│   ├── wykres_goldera.R        # figure: 1/L vs. roughness (uses the app's model code)
│   ├── analiza_gestosci_piasta.R # effect of converting air density to hub height
│   └── wyniki_rozdzial4.R      # thesis chapter 4: verification, case studies, sensitivity, maps
├── aplikacja/                  # Shiny application
│   ├── app.R                   # UI and server
│   ├── R/
│   │   ├── konfiguracja.R      # physical constants, model parameters, turbine catalogue
│   │   ├── dane.R              # node index, IDW interpolation, data loading
│   │   ├── silnik.R            # calculation engine (profile, density, losses, AEP)
│   │   ├── wykresy.R           # plotly charts
│   │   └── ui_komponenty.R     # UI components and help texts
│   ├── www/                    # CSS, JavaScript (wind animation, turbine simulator, search), fonts, borders
│   ├── dane_turbin/            # turbine parameters and power curves (from OEDB)
│   ├── przygotuj_dane.R        # 3. convert CSV -> .rds files used by the app
│   └── przygotuj_turbiny.R     # (optional) rebuild the turbine catalogue from OEDB
├── dane/
│   └── dane_rds_2025/          # processed ERA5 2025 data for the app (657 nodes, .rds)
├── wyniki_rozdz4/              # result tables (CSV) and figures produced by wyniki_rozdzial4.R
├── wdroz_shinyapps.R           # deployment to shinyapps.io
├── .Renviron.example           # template for CDS API credentials
└── Inz.Rproj
```

## Requirements

- R ≥ 4.1 (tested with R 4.6.1) and RStudio (recommended)
- Packages for the application:

  ```r
  install.packages(c("shiny", "bslib", "leaflet", "plotly", "DT",
                     "fitdistrplus", "dplyr", "htmltools", "htmlwidgets"))
  ```

- Additional packages for data download, processing and analysis scripts:

  ```r
  install.packages(c("ecmwfr", "tidync", "lubridate", "sf",
                     "rnaturalearth", "keyring", "ggplot2"))
  ```

- A free account in the [Copernicus Climate Data Store](https://cds.climate.copernicus.eu/) with an API key (only for rebuilding the data from scratch).

## Getting started

### Locally (full version with ERA5 data)

The repository includes the processed ERA5 2025 data (`dane/dane_rds_2025`, about 355 MB), so the application runs with real data right after download:

1. Clone the repository or download it as a ZIP (**Code → Download ZIP**) and open `Inz.Rproj` in RStudio.
2. Install the packages listed under "Requirements".
3. Run the application:

   ```r
   shiny::runApp("aplikacja")
   ```

The top-right corner of the application should read "ERA5 2025, 657 węzłów" (657 nodes). If the data folder is missing, the application starts in **demo mode** with a synthetic year of data that has the same structure.

### Rebuilding the data from scratch (optional)

The raw ERA5 files (NetCDF) are not stored in the repository. To prepare the data yourself:

1. **API credentials.** Copy `.Renviron.example` to `.Renviron` in the project root, fill in your CDS e-mail and API key, and restart R. `.Renviron` is excluded from Git.
2. **Download the data.** Run `Skrypty/pobieranie.R` from the project root. It requests 12 monthly ERA5 files for 2025 covering Poland.
3. **Process the data.** Run `Skrypty/przetwarzanie.R`. It extracts hourly series for the land nodes and writes one CSV file per node. Move the output to `dane/dane_punkty_2025_657/`.
4. **Prepare the app data.** Run `aplikacja/przygotuj_dane.R` with the working directory set to `aplikacja/`. It writes `.rds` files, the node index and the monthly wind atlas to `dane/dane_rds_2025/`.

Data folder paths can be changed in `aplikacja/R/konfiguracja.R` (`FOLDER_RDS`, `FOLDER_DANYCH`).

### Deploying to shinyapps.io

```r
source("wdroz_shinyapps.R")
```

The script copies the data into the application folder, deploys the application and removes the copy. shinyapps.io servers need the `terra` package in version 1.8-x (see the script header).

### Reproducing the thesis results

With the data prepared, run from the project root:

```r
source("Skrypty/wyniki_rozdzial4.R", encoding = "UTF-8")   # tables and figures -> wyniki_rozdz4/
source("Skrypty/wykres_goldera.R")                        # Golder relation figure
source("Skrypty/analiza_gestosci_piasta.R")               # air density at hub height
```

The scripts use the application's calculation engine, so the numbers are identical to those shown in the app. A numerical summary is written to `wyniki_rozdz4/podsumowanie_rozdz4.txt`.

## Results (ERA5, 2025, 657 nodes)

### Wind profile verification

The 100 m wind speed was predicted from the ERA5 10 m wind speed and compared with ERA5 at 100 m over all 5,755,320 hours:

| Profile variant | MB [m/s] | MGE [m/s] | RMSE [m/s] | r |
|---|---|---|---|---|
| **P1: Businger-Dyer, z/L ≤ 1 (used in the app)** | **0.08** | **0.84** | **1.08** | **0.935** |
| P2: neutral profile | 0.17 | 0.92 | 1.11 | 0.923 |
| P3: Businger-Dyer without the z/L limit | 0.78 | 1.43 | 2.46 | 0.730 |
| P4: Beljaars-Holtslag | 0.38 | 1.04 | 1.42 | 0.889 |
| P5: ERA5 friction velocity used directly | −2.89 | 2.89 | 3.16 | 0.886 |
| P6: power law, α = 1/7 | −1.07 | 1.17 | 1.45 | 0.926 |
| P7: power law, α from z₀ (Counihan) | −0.28 | 0.88 | 1.04 | 0.926 |
| P1 with Pasquill's original PGT table | 0.35 | 0.97 | 1.30 | 0.907 |

MB – mean bias, MGE – mean gross error, RMSE – root mean square error, r – correlation coefficient.

- P1 has the smallest mean bias and mean gross error. The power law with a roughness-dependent exponent (P7) has a slightly lower RMSE but a larger MB and MGE; the advantage of the model is that the increase of wind speed with height changes every hour with atmospheric stability.
- The model's errors are largest in stable conditions (classes E–G, 12.7% of hours): MB 0.46 m/s, MGE 1.35 m/s. In unstable conditions MB is −0.06 m/s and in neutral conditions 0.09 m/s.
- Pasquill's original table assigns 27.5% of hours to stable conditions and gives a clearly worse fit than the modified table. The comparison uses the same data, so it is not an independent confirmation of the modification.

### Selected locations (Nordex N131/3000, 120 m, 10% losses)

| Location | Hub-height wind speed | AEP | CF |
|---|---|---|---|
| Słupsk | 7.36 m/s | 11,887 MWh | 45.2% |
| Poznań | 6.15 m/s | 8,747 MWh | 33.3% |
| Siedlce | 6.12 m/s | 8,739 MWh | 33.3% |
| Kraków | 4.98 m/s | 5,683 MWh | 21.6% |

### Wind potential of Poland

For a Nordex N131/3000 at 120 m hub height with 10% losses, the median capacity factor in Poland is **33.6%** (mean 33.2%). Values range from 6.8% in the south to 50.0% on the Baltic coast; CF exceeds 40% at 38 nodes and is below 20% at 18 nodes.

### Sensitivity analysis (change in AEP relative to the default settings)

| Change | Effect on AEP |
|---|---|
| neutral profile instead of P1 | −0.2% to +1.3% |
| Businger-Dyer without the z/L limit | +1.6% to +4.0% |
| no density correction | −0.8% to +1.3% |
| density converted to hub height | −0.8% to −0.5% |
| fixed roughness instead of ERA5 | −3.8% to +0.8% |
| blade icing | −0.8% to −0.2% |
| 5% or 15% losses instead of 10% | ±5.6% |
| 160 m instead of 80 m hub height | CF higher by 4.9–8.7 percentage points |

The ranges refer to the four locations in the table above. A separate analysis for 40 ERA5 nodes spaced 1° apart (`Skrypty/analiza_gestosci_piasta.R`) shows that using ground-level instead of hub-height air density overestimates AEP by 0.8% on average (0.5% to 0.9%).

### Diurnal cycle

At 10 m the wind is strongest during the day, while at 100 m and above it is strongest at night. At turbine hub height the wind is therefore on average stronger at night than during the day. The sharp drop in wind speed between 09 and 10 UTC is not a physical effect but a feature of the ERA5 data, linked to the boundary between the 12-hour data assimilation windows.

## Limitations

- The analysis covers one year (2025), so it does not account for year-to-year variability.
- The ERA5 resolution (about 31 km) does not capture local terrain and land cover, which matters most in the mountains.
- Power curves refer to 10-minute means, while ERA5 data are hourly and spatially averaged, so short-term wind speed fluctuations are smoothed out.
- The calculation is for a single turbine and does not include wake losses within a wind farm.
- Monin-Obukhov similarity theory applies to the surface layer; in stable conditions, when the boundary layer is shallow, the hub height may lie above it.
- The verification covers extrapolation from 10 to 100 m and is internal (ERA5 against ERA5); the segment from 100 m to hub height has not been verified directly.
- The PGT class does not include Pasquill's rule for the hours around sunrise and sunset, which leads to underestimated wind speeds in the hours around sunrise and sunset.
- Air density and the icing condition are computed at ground level, not at hub height.

## Data sources and licences

- **ERA5 hourly data on single levels**: Copernicus Climate Change Service (C3S), [doi:10.24381/cds.adbb2d47](https://doi.org/10.24381/cds.adbb2d47), used under the Copernicus licence
- **Turbine power curves**: [OEDB via windpowerlib](https://github.com/wind-python/windpowerlib) (MIT licence, see `aplikacja/dane_turbin/LICENSE_windpowerlib.txt`)
- **Borders of Poland and voivodeships**: [Natural Earth](https://www.naturalearthdata.com/) (public domain)
- **Basemap and geocoding**: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL), Nominatim
- **Satellite imagery**: Esri World Imagery
- **Font**: Inter (SIL Open Font License, see `aplikacja/www/fonts/OFL.txt`)
- **CO₂ emission factor**: KOBiZE, factor for electricity generated in fuel-combustion plants, 2024 data

## How to cite

The version of the code described in the thesis is tagged `v1.0`.

> Grądzka O. (2026). *ERA5 Wind AEP* (version 1.0) [source code]. https://github.com/oliwia9g/era5-wind-aep-app

## Author

**Oliwia Grądzka**, AGH University of Krakow, 2026
