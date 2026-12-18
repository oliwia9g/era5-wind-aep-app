# ERA5 Wind AEP

[🇵🇱 Polski](README.md) | 🇬🇧 English

A web application for estimating the **Annual Energy Production (AEP)** of onshore wind turbines anywhere in Poland, based on hourly **ERA5** reanalysis data. Built in R with **Shiny**.

The project was developed as part of an engineering thesis at the AGH University of Krakow (Faculty of Geo-Data Science, Geodesy, and Environmental Engineering; programme: Geospatial Informatics).

![Capacity factor of a Nordex N131/3000 turbine at 120 m hub height across Poland](wyniki_rozdz4/rys_4_7_mapa_cf.png)

## Features

- **Any location in Poland.** Pick a point on the map or search for a town or address (Nominatim). Hourly data are interpolated from the nearest ERA5 grid nodes (inverse distance weighting).
- **Physically based wind profile.** Hourly Pasquill-Gifford-Turner (PGT) stability classes, the Monin-Obukhov length from Golder's relations, and a Businger-Dyer stability correction (z/L ≤ 1). The ERA5 wind speed at 100 m is used as the reference speed of the profile.
- **Hourly air density correction** from pressure, temperature and dew point (virtual temperature). It follows IEC 61400-12-1 for pitch-regulated turbines: the power curve is read at the normalised wind speed v·(ρ/ρ₀)^(1/3).
- **Losses and icing.** Adjustable system losses and an optional blade icing model.
- **Key indicators:** AEP, capacity factor (CF) and avoided CO₂ emissions (KOBiZE emission factor).
- **Interactive results:**
  - wind rose and Weibull fit (MLE);
  - diurnal and monthly production, energy flow diagram;
  - turbine ranking, vertical wind profile check, profile verification;
  - export of the full hourly result to CSV.
- **Six turbine models** with manufacturer power curves from the open OEDB database (distributed with windpowerlib).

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

Code comments, file names and the user interface are in Polish. A Polish version of this README is available in [README.md](README.md).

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

Online version: https://oliwia9g.shinyapps.io/ERA5-wind-aep-app/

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
source("Skrypty/wyniki_rozdzial4.R")   # tables and figures -> wyniki_rozdz4/
source("Skrypty/wykres_goldera.R")     # Golder relation figure
source("Skrypty/analiza_gestosci_piasta.R")   # air density at hub height
```

The scripts use the application's calculation engine, so the numbers are identical to those shown in the app.

## Results (ERA5, 2025, 657 nodes)

Wind profile verification predicts the 100 m wind speed from 10 m and compares it with ERA5 at 100 m over 5,755,320 hours:

| Profile variant | MB [m/s] | MGE [m/s] | RMSE [m/s] | r |
|---|---|---|---|---|
| **P1: Businger-Dyer, z/L ≤ 1 (used in the app)** | **0.08** | **0.84** | **1.08** | **0.935** |
| P2: neutral profile | 0.17 | 0.92 | 1.11 | 0.923 |
| P3: Businger-Dyer without the z/L limit | 0.78 | 1.43 | 2.46 | 0.730 |
| P4: Beljaars-Holtslag | 0.38 | 1.04 | 1.42 | 0.889 |
| P5: ERA5 friction velocity used directly | −2.89 | 2.89 | 3.16 | 0.886 |

MB – mean bias, MGE – mean gross error, RMSE – root mean square error, r – correlation coefficient.

For a Nordex N131/3000 at 120 m hub height with 10% losses, the median capacity factor in Poland is **33.6%**. Values range from 6.8% in the south to 50.0% on the Baltic coast.

## Data sources and licences

- **ERA5 hourly data on single levels**: Copernicus Climate Change Service (C3S), [doi:10.24381/cds.adbb2d47](https://doi.org/10.24381/cds.adbb2d47), used under the Copernicus licence
- **Turbine power curves**: [OEDB via windpowerlib](https://github.com/wind-python/windpowerlib) (MIT licence, see `aplikacja/dane_turbin/LICENSE_windpowerlib.txt`)
- **Borders of Poland and voivodeships**: [Natural Earth](https://www.naturalearthdata.com/) (public domain)
- **Basemap and geocoding**: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL), Nominatim
- **Satellite imagery**: Esri World Imagery
- **Font**: Inter (SIL Open Font License, see `aplikacja/www/fonts/OFL.txt`)
- **CO₂ emission factor**: KOBiZE, factor for electricity generated in fuel-combustion plants, 2024 data

## Author

**Oliwia Grądzka**, AGH University of Krakow

