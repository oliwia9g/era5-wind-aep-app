# JEDNORAZOWA KONWERSJA: pliki CSV z przetwarzanie.R -> pliki .rds + indeks

# Session > Set Working Directory > To Source File Location.
folder_csv <- "../dane/dane_punkty_2025_657"  # 657 plików dane_lat_XX.XX_lon_YY.YY.csv
folder_rds <- "../dane/dane_rds_2025"         # tu powstaną pliki .rds i wezly.rds
zapisz_calosc <- FALSE                        # TRUE = dodatkowo jeden plik z całą bazą (do analiz w pracy)

pliki <- list.files(folder_csv, pattern = "^dane_lat_.*\\.csv$", full.names = TRUE)
if (length(pliki) == 0) stop("Nie znaleziono plików CSV w folderze: ", normalizePath(folder_csv, mustWork = FALSE))
dir.create(folder_rds, showWarnings = FALSE, recursive = TRUE)
cat("Znaleziono", length(pliki), "plików CSV. Konwertuję...\n")

indeks <- vector("list", length(pliki))
atlas  <- vector("list", length(pliki))
calosc <- if (zapisz_calosc) vector("list", length(pliki)) else NULL
ostrzezenia <- character(0)
t0 <- Sys.time()

for (i in seq_along(pliki)) {
  d <- utils::read.csv(pliki[i])

  # Data odtwarzana z części dziennej + kolumny hour: write.csv zapisuje
  # północ jako "2025-01-01" bez godziny, więc parsowanie tekstu bywa zawodne.
  d$date <- as.POSIXct(paste(substr(d$date, 1, 10), sprintf("%02d:00:00", d$hour)), tz = "UTC")
  d <- d[order(d$date), ]

  # Kontrola 
  n_na <- sum(!stats::complete.cases(d))
  if (nrow(d) != 8760) ostrzezenia <- c(ostrzezenia, sprintf("%s: %d wierszy (oczekiwano 8760)", basename(pliki[i]), nrow(d)))
  if (n_na > 0)        ostrzezenia <- c(ostrzezenia, sprintf("%s: %d wierszy z brakami danych", basename(pliki[i]), n_na))
  if (anyDuplicated(d$date)) ostrzezenia <- c(ostrzezenia, sprintf("%s: zduplikowane znaczniki czasu", basename(pliki[i])))

  nazwa <- sub("\\.csv$", ".rds", basename(pliki[i]))
  saveRDS(d, file.path(folder_rds, nazwa))

  # Indeks węzłów ze statystykami rocznymi 
  indeks[[i]] <- data.frame(
    lat = d$latitude[1], lon = d$longitude[1], plik = nazwa,
    n_godz = nrow(d),
    v10_sr = mean(d$wind_speed_10m, na.rm = TRUE),
    v100_sr = mean(d$wind_speed_100m, na.rm = TRUE),
    temp_sr = mean(d$temp_celsius, na.rm = TRUE),
    wys_npm = mean(d$geopotential, na.rm = TRUE),
    z0_sr = mean(d$surf_roughness, na.rm = TRUE)
  )
  if (zapisz_calosc) calosc[[i]] <- d

  # Atlas miesięczny (100 m): średni wektor wiatru u, v i średnia prędkość.
  # Z tego aplikacja rysuje animowany przepływ wiatru nad Polską.
  mies <- as.integer(format(d$date, "%m"))
  atlas[[i]] <- data.frame(
    lat = d$latitude[1], lon = d$longitude[1], month = 1:12,
    u = as.numeric(tapply(d$u100, factor(mies, levels = 1:12), mean, na.rm = TRUE)),
    v = as.numeric(tapply(d$v100, factor(mies, levels = 1:12), mean, na.rm = TRUE)),
    s = as.numeric(tapply(d$wind_speed_100m, factor(mies, levels = 1:12), mean, na.rm = TRUE))
  )

  if (i %% 50 == 0 || i == length(pliki)) cat(sprintf("  %d / %d\n", i, length(pliki)))
}

wezly <- do.call(rbind, indeks)
saveRDS(wezly, file.path(folder_rds, "wezly.rds"))
saveRDS(do.call(rbind, atlas), file.path(folder_rds, "atlas.rds"))
if (zapisz_calosc) saveRDS(do.call(rbind, calosc), file.path(folder_rds, "era5_polska_2025_calosc.rds"))

cat("\nGotowe w", round(as.numeric(difftime(Sys.time(), t0, units = "secs"))), "s.\n")
cat("Węzłów w indeksie:", nrow(wezly), "\n")
cat("Rozmiar folderu .rds:", round(sum(file.size(list.files(folder_rds, full.names = TRUE))) / 1e6), "MB\n")
if (length(ostrzezenia)) {
  cat("\nUWAGI (", length(ostrzezenia), "):\n", paste0(" - ", head(ostrzezenia, 20), "\n"), sep = "")
} else {
  cat("Kontrola jakości: wszystkie pliki mają 8760 godzin, bez braków danych.\n")
}

