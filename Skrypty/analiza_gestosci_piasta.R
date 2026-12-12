# Oszacowanie błędu wynikającego z liczenia gęstości powietrza z wartości przy
# powierzchni (2 m) zamiast na wysokości piasty

TURBINA <- "n131"; H <- 120; STRATY <- 10; Z_POW <- 2; G0 <- 9.80665
LOKALIZACJE <- data.frame(nazwa = c("Słupsk", "Poznań", "Siedlce", "Kraków"),
                          lat = c(54.464, 52.406, 52.168, 50.065),
                          lon = c(17.029, 16.925, 22.290, 19.945))
# dT/dz [K/m]; klasy pośrednie = średnia sąsiednich, G (> 4 K/100 m) przyjęto 5 K/100 m
GRAD <- c(A = -0.020, "A-B" = -0.019, B = -0.018, "B-C" = -0.017, C = -0.016,
          "C-D" = -0.013, D = -0.010, E = 0.005, F = 0.0275, G = 0.05)

projekt <- normalizePath(if (dir.exists("aplikacja")) "." else "..")
folder_wynikow <- file.path(projekt, "wyniki_rozdz4"); dir.create(folder_wynikow, showWarnings = FALSE)
stary_wd <- setwd(file.path(projekt, "aplikacja"))
for (f in c("R/konfiguracja.R", "R/dane.R", "R/silnik.R")) source(f, encoding = "UTF-8")
RHO_POW <- gestosc_powietrza                       # gęstość przy powierzchni (model w aplikacji)
W <- wczytaj_wezly()$wezly

rho_piasta <- function(d, grad) {
  T_K <- d$temp_celsius + 273.15
  e   <- 6.112 * exp(17.67 * d$dewpoint_celsius / (d$dewpoint_celsius + 243.5))
  q   <- 0.622 * e / (d$pressure_hpa - 0.378 * e)
  Tv  <- T_K * (1 + 0.608 * q)
  TvH <- Tv + grad * (H - Z_POW)
  pH  <- d$pressure_hpa * 100 * exp(-G0 * (H - Z_POW) / (RD * (Tv + TvH) / 2))   # r. hipsometryczne
  pH / (RD * TvH)
}
aep_z <- function(d, f_rho) {
  stara <- gestosc_powietrza; on.exit(gestosc_powietrza <<- stara)
  gestosc_powietrza <<- f_rho
  oblicz_aep(d, TURBINA, H, "era5", STRATY, FALSE)$aep_mwh
}
analiza <- function(d) {
  kl  <- as.character(parametry_profilu(d, "era5")$klasa)
  g   <- unname(GRAD[kl])
  zaw <- RHO_POW(d) / rho_piasta(d, g) - 1            # względne zawyżenie gęstości
  a0  <- aep_z(d, RHO_POW)
  c(zawyzenie_sr = mean(zaw) * 100, zawyzenie_p99 = unname(quantile(zaw, 0.99)) * 100,
    zawyzenie_max = max(zaw) * 100,
    zawyzenie_dzien_ABC = mean(zaw[kl %in% c("A", "A-B", "B", "B-C", "C")]) * 100,
    zawyzenie_noc_EFG = mean(zaw[kl %in% c("E", "F", "G")]) * 100,
    dAEP_korekta = (aep_z(d, function(x) rho_piasta(x, unname(GRAD[as.character(parametry_profilu(x, "era5")$klasa)]))) / a0 - 1) * 100,
    setNames(sapply(1:5, function(p) (aep_z(d, function(x) RHO_POW(x) * (1 - p / 100)) / a0 - 1) * 100),
             paste0("dAEP_rho_minus", 1:5, "proc")))
}

lok <- t(sapply(seq_len(nrow(LOKALIZACJE)), function(i)
  analiza(wczytaj_dane_punktu(lokalizacja(W, LOKALIZACJE$lat[i], LOKALIZACJE$lon[i])))))
lok <- data.frame(lokalizacja = LOKALIZACJE$nazwa, round(lok, 2))
K <- W[abs(W$lat - round(W$lat)) < 1e-9 & abs(W$lon - round(W$lon)) < 1e-9, ]   # siatka co 1°
kraj <- t(sapply(K$plik, function(p) analiza(readRDS(p))))
podsum <- data.frame(miara = colnames(kraj), min = apply(kraj, 2, min),
                     srednia = colMeans(kraj), max = apply(kraj, 2, max), row.names = NULL)
podsum[, -1] <- round(podsum[, -1], 2)
utils::write.csv2(lok, file.path(folder_wynikow, "tabela_gestosc_piasta_lokalizacje.csv"), row.names = FALSE, fileEncoding = "UTF-8")
utils::write.csv2(podsum, file.path(folder_wynikow, "tabela_gestosc_piasta_kraj.csv"), row.names = FALSE, fileEncoding = "UTF-8")
setwd(stary_wd)
cat("Węzłów w próbie krajowej:", nrow(K), "\n"); print(lok); print(podsum)
