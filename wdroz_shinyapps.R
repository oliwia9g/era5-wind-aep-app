# =============================================================================
# WDROŻENIE APLIKACJI NA SHINYAPPS.IO
# Uruchom z katalogu projektu Inz (otwarty Inz.Rproj), przyciskiem Source.
#
# Przed pierwszym uruchomieniem (jednorazowo):
#   1. Konto na shinyapps.io połączone z RStudio:
#      rsconnect::setAccountInfo(name = "...", token = "...", secret = "...")
#      (Account -> Tokens -> Show na stronie shinyapps.io)
#   2. terra w wersji 1.8-x - serwery shinyapps.io mają GDAL 3.4, a terra 1.9
#      wymaga GDAL 3.8 i nie kompiluje się na serwerze (opis w README).
#
# Skrypt kopiuje dane .rds do folderu aplikacji (shinyapps.io wysyła tylko
# zawartość folderu aplikacja/), wysyła aplikację i usuwa kopię danych.
# =============================================================================

NAZWA_APLIKACJI <- "ERA5-wind-aep-app"

if (packageVersion("terra") >= "1.9") {
  stop("Zainstalowana jest terra ", packageVersion("terra"), ", a shinyapps.io wymaga wersji 1.8-x.\n",
       "Zainstaluj ją poleceniem (potrzebne Rtools):\n",
       'install.packages("https://cran.r-project.org/src/contrib/Archive/terra/terra_1.8-93.tar.gz", repos = NULL, type = "source")')
}

zrodlo <- file.path("dane", "dane_rds_2025")
cel    <- file.path("aplikacja", "dane_rds_2025")
stopifnot("Nie znaleziono danych w dane/dane_rds_2025 - uruchom najpierw aplikacja/przygotuj_dane.R" =
            file.exists(file.path(zrodlo, "wezly.rds")))

# --- 1. Kopia danych do folderu aplikacji -------------------------------------------
pliki_danych <- list.files(zrodlo, pattern = "\\.rds$")
pliki_danych <- setdiff(pliki_danych, "era5_polska_2025_calosc.rds")   # niepotrzebny aplikacji
dir.create(cel, showWarnings = FALSE)
ok <- file.copy(file.path(zrodlo, pliki_danych), cel, overwrite = TRUE)
stopifnot(all(ok))
cat("Skopiowano", length(pliki_danych), "plików danych\n")

# --- 2. Lista plików wysyłanych na serwer --------------------------------------------
w_aplikacji <- function(...) list.files(file.path("aplikacja", ...), recursive = TRUE)
pliki <- c(
  "app.R",
  file.path("R", w_aplikacji("R")),
  file.path("www", w_aplikacji("www")),
  file.path("dane_turbin", w_aplikacji("dane_turbin")),
  file.path("dane_rds_2025", pliki_danych)
)
cat("Plików do wysłania:", length(pliki), "\n")

# --- 3. Wdrożenie ---------------------------------------------------------------------
tryCatch(
  rsconnect::deployApp(
    appDir      = "aplikacja",
    appFiles    = pliki,
    appName     = NAZWA_APLIKACJI,
    appTitle    = "ERA5 Wind AEP",
    forceUpdate = TRUE,
    launch.browser = TRUE
  ),
  finally = unlink(cel, recursive = TRUE)   # kopia danych znika po wdrożeniu (także po błędzie)
)
