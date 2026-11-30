
# DANE: lista węzłów siatki ERA5, wczytanie szeregu godzinowego dla punktu

# Gdy istnieje folder `dane_punkty_2025/` (wynik przetwarzanie.R), aplikacja
# pracuje na prawdziwych plikach CSV. Gdy go nie ma, przełącza się w tryb
# demonstracyjny: generuje syntetyczny rok o tej samej strukturze kolumn,
# dzięki czemu cały interfejs da się rozwijać i testować bez danych.

# Uproszczony kontur Polski (lon, lat) - używany tylko w trybie demo
KONTUR_POLSKI <- data.frame(
  lon = c(14.22, 15.00, 16.00, 16.90, 17.80, 18.40, 18.60, 19.60, 20.50, 21.50,
          22.79, 23.50, 23.60, 23.90, 23.60, 23.20, 23.60, 23.65, 24.10, 23.50,
          22.80, 22.88, 22.00, 21.00, 20.10, 19.40, 18.85, 18.60, 18.00, 17.60,
          16.90, 16.20, 15.40, 14.82, 14.98, 14.70, 14.60, 14.15, 14.40, 14.22),
  lat = c(53.93, 54.18, 54.27, 54.60, 54.82, 54.83, 54.43, 54.45, 54.38, 54.33,
          54.36, 54.20, 53.60, 53.15, 52.60, 52.30, 52.10, 51.60, 50.85, 50.40,
          49.80, 49.05, 49.20, 49.40, 49.20, 49.60, 49.50, 49.90, 50.00, 50.20,
          50.40, 50.60, 50.80, 50.87, 51.40, 52.10, 52.60, 52.85, 53.30, 53.93)
)

punkt_w_wielokacie <- function(x, y, px, py) {
  n <- length(px); wewn <- rep(FALSE, length(x)); j <- n
  for (i in seq_len(n)) {
    przec <- ((py[i] > y) != (py[j] > y)) &
      (x < (px[j] - px[i]) * (y - py[i]) / (py[j] - py[i]) + px[i])
    wewn <- xor(wewn, przec); j <- i
  }
  wewn
}

wczytaj_wezly <- function(folder = FOLDER_DANYCH, folder_rds = FOLDER_RDS) {
  # 1) najszybsza ścieżka: pliki .rds z indeksem (wynik przygotuj_dane.R)
  indeks <- file.path(folder_rds, "wezly.rds")
  if (file.exists(indeks)) {
    wezly <- readRDS(indeks)
    wezly$plik <- file.path(folder_rds, wezly$plik)
    wezly$id <- sprintf("w_%.2f_%.2f", wezly$lat, wezly$lon)
    return(list(wezly = wezly, zrodlo = "era5"))
  }

  # 2) pliki CSV prosto z przetwarzanie.R
  pliki <- if (dir.exists(folder)) list.files(folder, pattern = "^dane_lat_.*\\.csv$") else character(0)

  if (length(pliki) > 0) {
    m <- regmatches(pliki, regexec("dane_lat_(-?[0-9.]+)_lon_(-?[0-9.]+)\\.csv", pliki))
    wezly <- data.frame(
      lat  = as.numeric(vapply(m, `[`, "", 2)),
      lon  = as.numeric(vapply(m, `[`, "", 3)),
      plik = file.path(folder, pliki)
    )
    zrodlo <- "era5"
  } else {
    siatka <- expand.grid(lat = seq(49, 55, 0.25), lon = seq(14, 24.25, 0.25))
    w <- punkt_w_wielokacie(siatka$lon, siatka$lat, KONTUR_POLSKI$lon, KONTUR_POLSKI$lat)
    wezly <- siatka[w, ]
    wezly$plik <- NA_character_
    zrodlo <- "demo"
  }
  wezly$id <- sprintf("w_%.2f_%.2f", wezly$lat, wezly$lon)
  rownames(wezly) <- NULL
  list(wezly = wezly, zrodlo = zrodlo)
}

# Odległość po kole wielkim [km]
haversine_km <- function(lat1, lon1, lat2, lon2) {
  r <- pi / 180
  a <- sin((lat2 - lat1) * r / 2)^2 + cos(lat1 * r) * cos(lat2 * r) * sin((lon2 - lon1) * r / 2)^2
  6371 * 2 * asin(pmin(1, sqrt(a)))
}

najblizszy_wezel <- function(wezly, lat, lon) {
  d <- haversine_km(lat, lon, wezly$lat, wezly$lon)
  i <- which.min(d)
  c(as.list(wezly[i, ]), list(odleglosc_km = d[i]))
}


# Interpolacja przestrzenna (rozdz. 2.1): szereg godzinowy dla dowolnego punktu
# jako średnia ważona odwrotnością kwadratu odległości (IDW) z maks. 4
# najbliższych węzłów ERA5 w promieniu PROMIEN_IDW_KM. Gdy punkt leży przy
# węźle (< 1 km), używany jest tylko ten węzeł.

PROMIEN_IDW_KM <- 40

lokalizacja <- function(wezly, lat, lon) {
  d <- haversine_km(lat, lon, wezly$lat, wezly$lon)
  kol <- order(d)[1:4]
  kol <- kol[d[kol] <= PROMIEN_IDW_KM | seq_along(kol) == 1]
  if (d[kol[1]] < 1) kol <- kol[1]
  w <- 1 / pmax(d[kol], 0.01)^2
  uzyte <- wezly[kol, ]
  uzyte$odl_km <- d[kol]
  uzyte$waga <- w / sum(w)
  list(lat = lat, lon = lon, wezly = uzyte, odleglosc_km = d[kol[1]],
       id = paste(uzyte$id, collapse = "+"),
       metoda = if (nrow(uzyte) == 1) "najbliższy węzeł" else sprintf("IDW z %d węzłów", nrow(uzyte)))
}

# Pamięć podręczna wczytanych węzłów (kolejne kliknięcia w okolicy są szybsze)
.pamiec_wezlow <- new.env()

wczytaj_wezel <- function(wezel) {
  klucz <- wezel$id
  if (!is.null(.pamiec_wezlow[[klucz]])) return(.pamiec_wezlow[[klucz]])
  d <- if (!is.na(wezel$plik) && file.exists(wezel$plik)) {
    if (grepl("\\.rds$", wezel$plik)) readRDS(wezel$plik) else {
      x <- utils::read.csv(wezel$plik)
      # write.csv zapisuje północ bez godziny, dlatego data jest składana z kolumny hour
      x$date <- as.POSIXct(paste(substr(x$date, 1, 10), sprintf("%02d:00:00", x$hour)), tz = "UTC")
      x
    }
  } else generuj_dane_demo(wezel$lat, wezel$lon)
  if (length(ls(.pamiec_wezlow)) > 40) rm(list = ls(.pamiec_wezlow), envir = .pamiec_wezlow)
  assign(klucz, d, envir = .pamiec_wezlow)
  d
}

wczytaj_dane_punktu <- function(lok) {
  if (is.null(lok$wezly)) return(wczytaj_wezel(lok))          # pojedynczy węzeł
  lista <- lapply(seq_len(nrow(lok$wezly)), function(i) wczytaj_wezel(as.list(lok$wezly[i, ])))
  if (length(lista) == 1) return(lista[[1]])
  w <- lok$wezly$waga
  wynik <- lista[[1]]
  kolumny <- setdiff(names(wynik)[vapply(wynik, is.numeric, logical(1))],
                     c("day", "month", "hour", "surf_roughness"))
  for (k in kolumny) wynik[[k]] <- Reduce(`+`, Map(function(d, wi) d[[k]] * wi, lista, w))
  # szorstkość uśredniana logarytmicznie (z0 działa w profilu przez ln z0)
  wynik$surf_roughness <- exp(Reduce(`+`, Map(function(d, wi) log(pmax(d$surf_roughness, 1e-4)) * wi, lista, w)))
  wynik$latitude <- lok$lat; wynik$longitude <- lok$lon
  wynik
}


# Generator danych demonstracyjnych (struktura kolumn jak w przetwarzanie.R)

generuj_dane_demo <- function(lat, lon, rok = 2025) {
  set.seed(round(lat * 1000 + lon * 7))
  n <- 8760
  date  <- seq(as.POSIXct(paste0(rok, "-01-01 00:00"), tz = "UTC"), by = "hour", length.out = n)
  month <- as.integer(format(date, "%m"))
  hour  <- as.integer(format(date, "%H"))
  doy   <- as.integer(format(date, "%j"))
  ar1   <- function(phi, sd = 1) {
    z <- as.numeric(stats::filter(rnorm(n), phi, method = "recursive")); z / stats::sd(z) * sd
  }

  # prędkość na 100 m: rozkład Weibulla z autokorelacją, silniej na północy i zimą
  c100  <- 6.4 + 0.42 * (lat - 49) + 0.6 * exp(-((lat - 54.6)^2) / 0.3)
  sezon <- 1 + 0.18 * cos(2 * pi * (doy - 15) / 365)
  lato  <- pmax(0, sin(2 * pi * (doy - 80) / 365))
  faza  <- cos(2 * pi * (hour - 13) / 24)                 # +1 około 13 UTC
  amp   <- 0.08 + 0.10 * lato
  v100  <- qweibull(pnorm(ar1(0.97)), shape = 2.1, scale = c100) * sezon * (1 - 0.5 * amp * faza)
  v10   <- v100 * (0.60 + 1.2 * amp * faza)

  # kierunek: reżimy ~30 h, przewaga W-SW, rzadziej E-SE
  blok  <- ceiling(seq_len(n) / 30)
  rezim <- sample(c(245, 290, 115, 180, 20), max(blok), replace = TRUE, prob = c(.42, .2, .18, .1, .1))
  kier  <- (rezim[blok] + as.numeric(stats::filter(rnorm(n, 0, 6), 0.9, method = "recursive"))) %% 360
  u100 <- -v100 * sin(kier * pi / 180); v100c <- -v100 * cos(kier * pi / 180)
  u10  <- -v10  * sin(kier * pi / 180); v10c  <- -v10  * cos(kier * pi / 180)

  # termika, ciśnienie, teren
  wys   <- 80 + 600 * plogis((50.6 - lat) / 0.35)
  temp  <- 8.5 - 0.6 * (lat - 52) - 0.0065 * wys - 10.5 * cos(2 * pi * (doy - 20) / 365) +
    3.5 * faza + ar1(0.95, 3)
  dew   <- temp - abs(rnorm(n, 0.8, 0.8)) - 2.5 * pmax(0, faza)
  pres  <- 1013 * exp(-wys / 8400) + ar1(0.99, 6)
  z0b   <- runif(1, 0.03, 0.35)
  z0    <- z0b * (0.8 + 0.4 * lato)
  ustar <- KAPPA * v10 / log(10 / z0)
  chm   <- plogis(ar1(0.9, 1.6) + 0.6 * cos(2 * pi * (doy - 15) / 365))

  # promieniowanie: prosta geometria Słońca
  dekl  <- 23.44 * sin(2 * pi * (284 + doy) / 365) * pi / 180
  kat_h <- (15 * (hour + lon / 15 - 12)) * pi / 180
  sin_e <- sin(lat * pi / 180) * sin(dekl) + cos(lat * pi / 180) * cos(dekl) * cos(kat_h)
  rad   <- 1000 * pmax(0, sin_e) * (1 - 0.7 * chm)

  data.frame(
    longitude = lon, latitude = lat, date = date,
    day = as.integer(format(date, "%d")), month = month, hour = hour,
    u100 = u100, v100 = v100c, u10 = u10, v10 = v10c,
    wind_speed_100m = v100, wind_speed_10m = v10,
    wind_gust_10m = v10 * (1.4 + abs(rnorm(n, 0, 0.15))),
    friction_velocity = ustar,
    temp_celsius = temp, dewpoint_celsius = dew, pressure_hpa = pres,
    geopotential = wys, surf_roughness = z0, cloud_cover = chm,
    solar_radiation_wm2 = rad
  )
}


# Atlas miesięczny wiatru na 100 m (do animacji przepływu na mapie)
# Kolumny: lat, lon, month, u, v (średni wektor), s (średnia prędkość)

wczytaj_atlas <- function(baza, folder_rds = FOLDER_RDS) {
  plik <- file.path(folder_rds, "atlas.rds")
  if (file.exists(plik)) return(readRDS(plik))
  if (identical(baza$zrodlo, "demo")) return(atlas_demo(baza$wezly))
  NULL   # tryb CSV bez atlasu: animacja przepływu niedostępna
}

# Szybki, analityczny atlas dla trybu demonstracyjnego
atlas_demo <- function(wezly) {
  set.seed(42)
  a <- merge(wezly[, c("lat", "lon")], data.frame(month = 1:12))
  c100 <- 6.4 + 0.42 * (a$lat - 49) + 0.6 * exp(-((a$lat - 54.6)^2) / 0.3)
  a$s <- c100 * 0.886 * (1 + 0.18 * cos(2 * pi * (a$month - 1) / 12)) + rnorm(nrow(a), 0, 0.15)
  kier <- 250 + 30 * sin(2 * pi * (a$month - 3) / 12) + 6 * (a$lat - 52) - 4 * (a$lon - 19) +
    10 * sin(a$lon * 1.7) * cos(a$lat * 2.1)
  wypadkowa <- a$s * (0.45 + 0.15 * cos(2 * pi * (a$month - 1) / 12))  # wektor średni < prędkość średnia
  a$u <- -wypadkowa * sin(kier * pi / 180)
  a$v <- -wypadkowa * cos(kier * pi / 180)
  a[order(a$month, a$lat, a$lon), c("lat", "lon", "month", "u", "v", "s")]
}
