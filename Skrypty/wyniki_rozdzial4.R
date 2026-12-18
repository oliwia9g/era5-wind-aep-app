library(ggplot2)

# --- Ustawienia analizy ----------------------------------------------------------
TURBINA <- "n131"          # id turbiny z aplikacja/dane_turbin/turbiny.csv
H_PIASTY <- 120            # wysokość piasty [m]
STRATY <- 10               # straty systemowe [%]
WYSOKOSCI <- seq(80, 160, by = 10)
LOKALIZACJE <- data.frame( # studium przypadku (4.4-4.6); można zmienić
  nazwa = c("Słupsk", "Poznań", "Siedlce", "Kraków"),
  region = c("Pomorze", "Wielkopolska", "Mazowsze", "Małopolska"),
  lat = c(54.464, 52.406, 52.168, 50.065),
  lon = c(17.029, 16.925, 22.290, 19.945)
)
set.seed(2025)

# --- Wczytanie silnika aplikacji ---------------------------------------------------
projekt <- normalizePath(if (dir.exists("aplikacja")) "." else "..")
folder_wynikow <- file.path(projekt, "wyniki_rozdz4")
dir.create(folder_wynikow, showWarnings = FALSE)
stary_wd <- setwd(file.path(projekt, "aplikacja"))   # ścieżki w konfiguracji są względne
# (powrót do folderu projektu na końcu skryptu; on.exit() nie działa w source())
for (f in c("R/konfiguracja.R", "R/dane.R", "R/silnik.R")) source(f, encoding = "UTF-8")
# kolory klas PGT z aplikacji (tylko ten obiekt z pliku wykresów)
wyr <- Filter(function(e) is.call(e) && identical(e[[1]], as.name("<-")) &&
                identical(e[[2]], as.name("KOLORY_PGT")), as.list(parse("R/wykresy.R", encoding = "UTF-8")))
eval(wyr[[1]])

BAZA <- wczytaj_wezly()
if (BAZA$zrodlo == "demo") stop("Nie znaleziono danych ERA5 - sprawdź FOLDER_RDS w aplikacja/R/konfiguracja.R")
WEZLY <- BAZA$wezly
cat("Węzłów:", nrow(WEZLY), "| turbina:", turbina_info(TURBINA)$nazwa, "| H =", H_PIASTY, "m\n")

zapisz_tab <- function(df, nazwa) {
  utils::write.csv2(df, file.path(folder_wynikow, nazwa), row.names = FALSE, fileEncoding = "UTF-8")
}
zapisz_rys <- function(wykres, nazwa, szer = 9, wys = 5.2) {
  ggsave(file.path(folder_wynikow, nazwa), wykres, width = szer, height = wys, dpi = 300, bg = "white")
}
przecinek <- function(d = 0) function(x) formatC(x, format = "f", digits = d, decimal.mark = ",", big.mark = " ")
motyw <- theme_minimal(base_size = 13) +
  theme(plot.title = element_text(face = "bold"), axis.title = element_text(face = "bold"),
        panel.border = element_rect(colour = "black", fill = NA), legend.position = "bottom")

# Tymczasowa podmiana funkcji lub stałej silnika (warianty analizy wrażliwości)
z_wariantem <- function(nadpisania, wyrazenie) {
  stare <- mget(names(nadpisania), envir = globalenv())
  on.exit(list2env(stare, envir = globalenv()))
  list2env(nadpisania, envir = globalenv())
  eval.parent(substitute(wyrazenie))
}
NEUTRALNY <- list(odwrotnosc_L = function(klasa, z0) rep(0, length(klasa)))
BEZ_OGRANICZENIA <- list(ZETA_MAX = Inf)
STALA_GESTOSC <- list(gestosc_powietrza = function(dane) rep(RHO0, nrow(dane)))

# Funkcja stabilna Beljaarsa-Holtslaga (wariant porównawczy w weryfikacji)
psi_bh <- function(zeta) {
  out <- psi_m(pmin(zeta, 0))                                   # część chwiejna jak w modelu
  st <- zeta > 0; z <- zeta[st]
  out[st] <- -(z + 2 / 3 * (z - 5 / 0.35) * exp(-0.35 * z) + 2 / 3 * 5 / 0.35)
  out
}
czlon_bh <- function(z, z0, odwL) log(z / z0) - psi_bh(z * odwL) + psi_bh(z0 * odwL)

# 1. Pętla po wszystkich węzłach: weryfikacja profilu (4.3) i mapa CF (4.7)

WARIANTY <- c(model = "P1 - Businger-Dyer, z/L ≤ 1 (model w aplikacji)",
              neutralny = "P2 - Profil obojętny",
              bd_bez_ogr = "P3 - Businger-Dyer bez ograniczenia z/L",
              bh = "P4 - Beljaars-Holtslag",
              ustar_era5 = "P5 - Prędkość tarcia z ERA5")
# n, suma błędów, suma kwadratów, suma wartości bezwzględnych błędów, suma obserwacji
sumy <- matrix(0, length(WARIANTY), 5, dimnames = list(names(WARIANTY), c("n", "s", "s2", "sa", "so")))
# --- Siatka heksagonalna do wykresu rozrzutu (wszystkie godziny, bez próbkowania) -------
# Heksagony o promieniu HEX_R [m/s]; każda godzina trafia do heksagonu o najbliższym środku.
HEX_MAX <- 30                           # zakres osi [m/s]
HEX_R   <- 0.25                         # promień heksagonu [m/s]
HEX_DX  <- sqrt(3) * HEX_R; HEX_DY <- 1.5 * HEX_R
HEX_NI  <- ceiling(HEX_MAX / HEX_DX) + 4; HEX_NJ <- ceiling(HEX_MAX / HEX_DY) + 4
hex_klucz <- function(x, y) {
  # siatka heksagonalna = dwie przesunięte siatki prostokątne; wybierany jest bliższy środek
  jA <- round(y / (2 * HEX_DY)); iA <- round(x / HEX_DX)
  jB <- round((y - HEX_DY) / (2 * HEX_DY)); iB <- round(x / HEX_DX - 0.5)
  dA <- (x - iA * HEX_DX)^2 + (y - 2 * jA * HEX_DY)^2
  dB <- (x - (iB + 0.5) * HEX_DX)^2 + (y - (2 * jB + 1) * HEX_DY)^2
  b <- dB < dA
  pi <- ifelse(b, iB, iA); pj <- ifelse(b, 2 * jB + 1, 2 * jA)
  (pj + 1) * HEX_NI + (pi + 2) + 1                # klucz całkowity >= 1
}
hex_srodek <- function(k) {
  k <- k - 1; pj <- k %/% HEX_NI - 1; pi <- k %% HEX_NI - 2
  data.frame(x = (pi + (pj %% 2) / 2) * HEX_DX, y = pj * HEX_DY)
}
HEX_NB <- (HEX_NJ + 2) * HEX_NI + 1
liczniki_hex <- matrix(0, length(WARIANTY), HEX_NB, dimnames = list(names(WARIANTY), NULL))
# Cykl dobowy wg pór roku (wszystkie węzły): sumy w komórkach pora roku x godzina UTC
PORY <- c("Zima (XII-II)", "Wiosna (III-V)", "Lato (VI-VIII)", "Jesień (IX-XI)")
PORA_MIES <- c(1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 1)
sumy_dob <- matrix(0, 4 * 24, 7,
                   dimnames = list(NULL, c("e10", "e100", "p1_100", "p2_100", "v_piasta", "slonce", "n")))
poza_zakresem <- setNames(numeric(length(WARIANTY)), names(WARIANTY))
# sumy do współczynnika korelacji r dla każdego wariantu
sumy_r <- matrix(0, length(WARIANTY), 6, dimnames = list(names(WARIANTY), c("n", "x", "y", "xx", "yy", "xy")))
# sumy błędów w podziale na grupy równowagi atmosfery (klasy pośrednie A-B, B-C, C-D -> chwiejna)
GRUPY_ROWN <- c("Chwiejna (A-C)", "Obojętna (D)", "Stała (E-G)")
grupa_rown <- function(k) factor(ifelse(k %in% c("E", "F", "G"), GRUPY_ROWN[3],
                                        ifelse(k == "D", GRUPY_ROWN[2], GRUPY_ROWN[1])), levels = GRUPY_ROWN)
sumy_gr <- array(0, c(length(WARIANTY), 3, 5),
                 dimnames = list(names(WARIANTY), GRUPY_ROWN, c("n", "s", "s2", "sa", "so")))
# Warianty dodatkowe (tylko tabela i tekst, bez wykresów):
# model P1 z oryginalną tabelą Pasquilla (1961) oraz prawo potęgowe u(100) = u(10) * 10^alfa
# (Manwell i in. 2009, wzór 2.36; alfa = 1/7 albo alfa zależne od szorstkości wg korelacji Counihana)
TABELA_PASQUILL <- matrix(c(
  #  silne  umiark.  słabe   noc_zachm  noc_pogodna
  "A",   "A-B",  "B",    "E",       "F",    # v < 2 m/s (w oryginale brak klasy nocnej - jak dla 2-3 m/s)
  "A-B", "B",    "C",    "E",       "F",    # 2-3
  "B",   "B-C",  "C",    "D",       "E",    # 3-5
  "C",   "C-D",  "D",    "D",       "D",    # 5-6
  "C",   "D",    "D",    "D",       "D"     # > 6
), nrow = 5, byrow = TRUE)
klasa_pasquill <- function(v10, rad, zachm) {
  kol <- ifelse(rad > 0, ifelse(rad > PGT_PROG_SILNE, 1L, ifelse(rad > PGT_PROG_UMIARK, 2L, 3L)),
                ifelse(zachm > PGT_PROG_ZACHM, 4L, 5L))
  TABELA_PASQUILL[cbind(findInterval(v10, c(2, 3, 5, 6)) + 1L, kol)]
}
WARIANTY_DOD <- c(pasquill = "P1 z oryginalną tabelą Pasquilla (1961)",
                  potega_17 = "P6 - Prawo potęgowe, alfa = 1/7",
                  potega_z0 = "P7 - Prawo potęgowe, alfa zależne od z0 (Counihan)")
sumy_dod <- matrix(0, length(WARIANTY_DOD), 5, dimnames = list(names(WARIANTY_DOD), c("n", "s", "s2", "sa", "so")))
sumy_dod_r <- matrix(0, length(WARIANTY_DOD), 6, dimnames = list(names(WARIANTY_DOD), c("n", "x", "y", "xx", "yy", "xy")))
godz_grup_pasquill <- setNames(numeric(3), GRUPY_ROWN)

# wykładnik prawa potęgowego zależny od szorstkości (Counihan; zakres stosowalności 0,001 < z0 < 10 m)
alfa_z0 <- function(z0) { lz <- log10(pmin(pmax(z0, 0.001), 10)); 0.096 * lz + 0.016 * lz^2 + 0.24 }

wyniki_wezlow <- vector("list", nrow(WEZLY))
t0 <- Sys.time()
for (i in seq_len(nrow(WEZLY))) {
  w <- as.list(WEZLY[i, ])
  d <- if (grepl("\\.rds$", w$plik)) readRDS(w$plik) else wczytaj_wezel(w)
  pp <- parametry_profilu(d, "era5")
  v10 <- d$wind_speed_10m; obs <- d$wind_speed_100m
  pred <- list(
    model = v10 * czlon_profilu(100, pp$z0, pp$odwL) / czlon_profilu(10, pp$z0, pp$odwL),
    neutralny = v10 * log(100 / pp$z0) / log(10 / pp$z0),
    bd_bez_ogr = z_wariantem(BEZ_OGRANICZENIA,
                             v10 * czlon_profilu(100, pp$z0, pp$odwL) / czlon_profilu(10, pp$z0, pp$odwL)),
    bh = v10 * czlon_bh(100, pp$z0, pp$odwL) / czlon_bh(10, pp$z0, pp$odwL),
    ustar_era5 = d$friction_velocity / KAPPA * czlon_profilu(100, pp$z0, pp$odwL)
  )
  for (k in names(pred)) {
    x <- pred[[k]]
    e <- x - obs
    sumy[k, ] <- sumy[k, ] + c(length(e), sum(e), sum(e^2), sum(abs(e)), sum(obs))
    sumy_r[k, ] <- sumy_r[k, ] + c(length(x), sum(x), sum(obs), sum(x^2), sum(obs^2), sum(x * obs))
    sumy_gr[k, , ] <- sumy_gr[k, , ] + rowsum(cbind(1, e, e^2, abs(e), obs), grupa_rown(pp$klasa), reorder = TRUE)
    w_zakr <- is.finite(x) & x >= 0 & x <= HEX_MAX & obs >= 0 & obs <= HEX_MAX
    poza_zakresem[k] <- poza_zakresem[k] + sum(!w_zakr)
    liczniki_hex[k, ] <- liczniki_hex[k, ] + tabulate(hex_klucz(obs[w_zakr], x[w_zakr]), HEX_NB)
  }
  kl_p <- klasa_pasquill(v10, d$solar_radiation_wm2, d$cloud_cover)
  odwL_p <- odwrotnosc_L(kl_p, pp$z0)
  pred_dod <- list(pasquill = v10 * czlon_profilu(100, pp$z0, odwL_p) / czlon_profilu(10, pp$z0, odwL_p),
                   potega_17 = v10 * 10^(1 / 7), potega_z0 = v10 * 10^alfa_z0(pp$z0))
  for (k in names(pred_dod)) {
    x <- pred_dod[[k]]; e <- x - obs
    sumy_dod[k, ] <- sumy_dod[k, ] + c(length(e), sum(e), sum(e^2), sum(abs(e)), sum(obs))
    sumy_dod_r[k, ] <- sumy_dod_r[k, ] + c(length(x), sum(x), sum(obs), sum(x^2), sum(obs^2), sum(x * obs))
  }
  godz_grup_pasquill <- godz_grup_pasquill + as.numeric(table(grupa_rown(kl_p)))

  wynik <- oblicz_aep(d, TURBINA, H_PIASTY, "era5", STRATY, FALSE)
  kom <- (PORA_MIES[d$month] - 1) * 24 + d$hour + 1
  sumy_dob <- sumy_dob + rowsum(cbind(v10, obs, pred$model, pred$neutralny, wynik$godzinowe$v_hub,
                                      d$solar_radiation_wm2 > 0, 1), factor(kom, levels = 1:96), reorder = TRUE)
  wyniki_wezlow[[i]] <- data.frame(
    lat = w$lat, lon = w$lon, v100 = mean(obs), v_hub = wynik$v_hub_sr,
    aep_mwh = wynik$aep_mwh, cf_proc = wynik$cf, z0_med = median(d$surf_roughness),
    bias_model = mean(pred$model - obs), rmse_model = sqrt(mean((pred$model - obs)^2)),
    as.list(setNames(vapply(pred, function(x) mean(x - obs), numeric(1)), paste0("mb_", names(pred)))))
  if (i %% 50 == 0 || i == nrow(WEZLY))
    cat(sprintf("  węzły: %d/%d (%.0f s)\n", i, nrow(WEZLY), as.numeric(difftime(Sys.time(), t0, units = "secs"))))
}
wezly_wyn <- do.call(rbind, wyniki_wezlow)

# --- Cykl dobowy prędkości wg pór roku (ERA5 10 m i 100 m, profil z 10 m na 100 m) -------
dob_pl <- data.frame(pora = factor(rep(PORY, each = 24), levels = PORY), godzina = rep(0:23, 4),
                     sumy_dob[, 1:6] / sumy_dob[, "n"])
zapisz_tab(transform(dob_pl, e10 = round(e10, 3), e100 = round(e100, 3), p1_100 = round(p1_100, 3),
                     p2_100 = round(p2_100, 3), v_piasta = round(v_piasta, 3), slonce = round(slonce, 2)),
           "tabela_4_4_cykl_dobowy_pory_roku.csv")
SERIE_DOB <- c(e100 = "ERA5, 100 m", p1_100 = "P1: profil z 10 m na 100 m (model)",
               p2_100 = "P2: profil obojętny z 10 m na 100 m", e10 = "ERA5, 10 m")
dob_dl <- do.call(rbind, lapply(names(SERIE_DOB), function(k)
  data.frame(pora = dob_pl$pora, godzina = dob_pl$godzina, v = dob_pl[[k]], seria = SERIE_DOB[[k]])))
dob_dl$seria <- factor(dob_dl$seria, levels = SERIE_DOB)
noc <- dob_pl[dob_pl$slonce < 0.5, c("pora", "godzina")]
rys <- ggplot(dob_dl, aes(godzina, v)) +
  geom_rect(data = noc, aes(xmin = godzina - 0.5, xmax = godzina + 0.5, ymin = -Inf, ymax = Inf),
            inherit.aes = FALSE, fill = "grey92") +
  geom_vline(xintercept = c(9.5, 21.5), linetype = "dotted", colour = "grey35") +
  geom_line(aes(colour = seria, linetype = seria), linewidth = 0.9) +
  scale_colour_manual(values = c("black", "#2166AC", "#D6604D", "grey45"), name = NULL) +
  scale_linetype_manual(values = c("solid", "solid", "dashed", "dotdash"), name = NULL) +
  scale_x_continuous(breaks = seq(0, 21, 3), expand = c(0, 0)) +
  scale_y_continuous(labels = przecinek(1)) +
  facet_wrap(~ pora, ncol = 2) +
  labs(x = "Godzina [UTC]", y = "Średnia prędkość wiatru [m/s]") +
  motyw + guides(colour = guide_legend(nrow = 2), linetype = guide_legend(nrow = 2)) +
  theme(strip.text = element_text(face = "bold"), panel.grid.minor = element_blank(),
        legend.key.width = unit(1.4, "cm"))
zapisz_rys(rys, "rys_4_4_cykl_dobowy_pory_roku.png", szer = 10, wys = 7.4)
for (pr in PORY) {
  x <- dob_pl[dob_pl$pora == pr, ]
  cat(sprintf("%-15s max (godz. UTC): 10 m %d, 100 m %d, P1 %d, P2 %d | min: 100 m %d, P1 %d | skok 9->10: 10 m %+.2f, 100 m %+.2f | skok 21->22: 100 m %+.2f | P1-ERA5 na 100 m: 12 UTC %+.2f, 0 UTC %+.2f | piasta-100 m: 0 UTC %+.2f, 12 UTC %+.2f\n",
              pr, which.max(x$e10) - 1, which.max(x$e100) - 1, which.max(x$p1_100) - 1, which.max(x$p2_100) - 1,
              which.min(x$e100) - 1, which.min(x$p1_100) - 1, x$e10[11] - x$e10[10], x$e100[11] - x$e100[10],
              x$e100[23] - x$e100[22], x$p1_100[13] - x$e100[13], x$p1_100[1] - x$e100[1],
              x$v_piasta[1] - x$e100[1], x$v_piasta[13] - x$e100[13]))
}

# --- 4.3 Tabela weryfikacji ---------------------------------------------------------
# miary jak w openair::modStats: MB, MGE [m/s]; NMB, NMGE [-]; RMSE [m/s]; r [-]
r_war <- apply(sumy_r, 1, function(s) with(as.list(s), (n * xy - x * y) / sqrt((n * xx - x^2) * (n * yy - y^2))))
r_model <- r_war[["model"]]
wer <- data.frame(
  wariant = unname(WARIANTY),
  mb_ms   = sumy[, "s"]  / sumy[, "n"],
  mge_ms  = sumy[, "sa"] / sumy[, "n"],
  nmb     = sumy[, "s"]  / sumy[, "so"],
  nmge    = sumy[, "sa"] / sumy[, "so"],
  rmse_ms = sqrt(sumy[, "s2"] / sumy[, "n"]),
  r = r_war,
  liczba_godzin = sumy[, "n"])
wer[c("mb_ms", "mge_ms", "rmse_ms")] <- round(wer[c("mb_ms", "mge_ms", "rmse_ms")], 2)
wer[c("nmb", "nmge", "r")] <- round(wer[c("nmb", "nmge", "r")], 3)
zapisz_tab(wer, "tabela_4_3_weryfikacja_profilu.csv")

# Warianty dodatkowe: oryginalna tabela Pasquilla i prawo potęgowe (te same miary)
r_dod <- apply(sumy_dod_r, 1, function(s) with(as.list(s), (n * xy - x * y) / sqrt((n * xx - x^2) * (n * yy - y^2))))
wer_dod <- data.frame(
  wariant = unname(WARIANTY_DOD),
  mb_ms   = round(sumy_dod[, "s"]  / sumy_dod[, "n"], 2),
  mge_ms  = round(sumy_dod[, "sa"] / sumy_dod[, "n"], 2),
  nmb     = round(sumy_dod[, "s"]  / sumy_dod[, "so"], 3),
  nmge    = round(sumy_dod[, "sa"] / sumy_dod[, "so"], 3),
  rmse_ms = round(sqrt(sumy_dod[, "s2"] / sumy_dod[, "n"]), 2),
  r       = round(r_dod, 3))
zapisz_tab(wer_dod, "tabela_4_3_warianty_dodatkowe.csv")
udzial_grup_pasquill <- round(100 * godz_grup_pasquill / sum(godz_grup_pasquill), 1)
udzial_grup_model <- round(100 * sumy_gr["model", , "n"] / sum(sumy_gr["model", , "n"]), 1)

# Weryfikacja w podziale na grupy równowagi atmosfery (te same miary co wyżej)
wer_gr <- do.call(rbind, lapply(names(WARIANTY), function(k) {
  g <- sumy_gr[k, , ]
  data.frame(wariant = WARIANTY[[k]], rownowaga = GRUPY_ROWN,
             udzial_godzin_proc = round(100 * g[, "n"] / sum(g[, "n"]), 1),
             mb_ms = round(g[, "s"] / g[, "n"], 2), mge_ms = round(g[, "sa"] / g[, "n"], 2),
             nmb = round(g[, "s"] / g[, "so"], 3), nmge = round(g[, "sa"] / g[, "so"], 3),
             rmse_ms = round(sqrt(g[, "s2"] / g[, "n"]), 2), sr_predkosc_era5_ms = round(g[, "so"] / g[, "n"], 2),
             row.names = NULL)
}))
zapisz_tab(wer_gr, "tabela_4_3_weryfikacja_rownowaga.csv")
cat("\nWeryfikacja wg równowagi atmosfery (MB / MGE / RMSE [m/s], NMGE):\n")
for (j in seq_len(nrow(wer_gr))) with(wer_gr[j, ], cat(sprintf("  %-45s %-15s %5.1f%% godz.  MB %+5.2f  MGE %4.2f  RMSE %4.2f  NMGE %.3f\n",
                                                            wariant, rownowaga, udzial_godzin_proc, mb_ms, mge_ms, rmse_ms, nmge)))

# Wykres rozrzutu: wszystkie godziny i węzły, osobny panel dla każdego wariantu (P1-P5)
f2 <- function(x, d) sub("^-", "\u2212", formatC(x, format = "f", digits = d, decimal.mark = ","))
cat(sprintf("Godziny poza zakresem 0-%d m/s (pominięte na wykresie): %s\n", HEX_MAX,
            paste(sprintf("%s %.3f%%", names(poza_zakresem), 100 * poza_zakresem / sumy[, "n"]), collapse = ", ")))

# wielokąty heksagonów z niezerową liczbą godzin, osobno dla każdego wariantu
nazwy_paneli <- c(model = "P1 - Businger-Dyer, z/L ≤ 1\n(model w aplikacji)",
                  neutralny = "P2 - Profil obojętny", bd_bez_ogr = "P3 - Businger-Dyer\nbez ograniczenia z/L",
                  bh = "P4 - Beljaars-Holtslag", ustar_era5 = "P5 - Prędkość tarcia z ERA5")
kat <- (30 + 60 * 0:5) * pi / 180
heks <- do.call(rbind, lapply(names(WARIANTY), function(k) {
  kl <- which(liczniki_hex[k, ] > 0)
  s <- hex_srodek(kl)
  data.frame(wariant = k, id = rep(kl, each = 6),
             x = rep(s$x, each = 6) + HEX_R * cos(kat), y = rep(s$y, each = 6) + HEX_R * sin(kat),
             n = rep(liczniki_hex[k, kl], each = 6))
}))
heks$wariant <- factor(nazwy_paneli[heks$wariant], levels = nazwy_paneli)
opisy <- data.frame(
  wariant = factor(nazwy_paneli, levels = nazwy_paneli), x = 0.8, y = HEX_MAX - 0.8,
  tekst = sprintf("MB = %s m/s\nRMSE = %s m/s\nr = %s", f2(wer$mb_ms, 2), f2(wer$rmse_ms, 2), f2(r_war, 3)))
rys <- ggplot(heks, aes(x, y)) +
  geom_polygon(aes(group = interaction(wariant, id), fill = n), colour = NA) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed", linewidth = 0.4, colour = "grey30") +
  geom_text(data = opisy, aes(label = tekst), hjust = 0, vjust = 1, size = 3.1, lineheight = 0.95) +
  scale_fill_viridis_c(option = "viridis", direction = -1, end = 0.92, trans = "log10",
                       breaks = 10^(0:6), labels = function(x) formatC(x, format = "d", big.mark = " "),
                       name = "Liczba godzin") +
  guides(fill = guide_colourbar(title.position = "top")) +
  facet_wrap(~ wariant, ncol = 3) +
  coord_equal(xlim = c(0, HEX_MAX), ylim = c(0, HEX_MAX), expand = FALSE) +
  labs(x = "Prędkość ERA5 na 100 m [m/s]", y = "Prędkość z profilu (z 10 m) [m/s]") +
  motyw + theme(legend.position = c(0.835, 0.24), legend.direction = "horizontal",
                legend.key.width = unit(1.3, "cm"), panel.spacing = unit(1.2, "lines"),
                strip.text = element_text(face = "bold", size = 10.5),
                panel.grid.minor = element_blank())
zapisz_rys(rys, "rys_4_3_weryfikacja_rozrzut.png", szer = 10, wys = 7.4)

# --- 4.7 Mapa współczynnika wykorzystania mocy -------------------------------------------
zapisz_tab(transform(wezly_wyn, v100 = round(v100, 2), v_hub = round(v_hub, 2),
                     aep_mwh = round(aep_mwh), cf_proc = round(cf_proc, 1),
                     bias_model = round(bias_model, 2), rmse_model = round(rmse_model, 2),
                     mb_model = round(mb_model, 2), mb_neutralny = round(mb_neutralny, 2),
                     mb_bd_bez_ogr = round(mb_bd_bez_ogr, 2), mb_bh = round(mb_bh, 2),
                     mb_ustar_era5 = round(mb_ustar_era5, 2)),
           "tabela_4_7_wezly.csv")
granice <- function() {
  if (!requireNamespace("sf", quietly = TRUE)) return(NULL)
  g <- file.path("www", "granice")
  list(woj = sf::st_read(file.path(g, "wojewodztwa.geojson"), quiet = TRUE),
       pl = sf::st_read(file.path(g, "polska.geojson"), quiet = TRUE))
}
gr <- granice()
mapa <- function(kolumna, tytul, legenda, skala) {
  p <- ggplot() +
    geom_tile(data = wezly_wyn, aes(lon, lat, fill = .data[[kolumna]]), width = 0.25, height = 0.25)
  if (!is.null(gr)) p <- p + geom_sf(data = gr$woj, colour = "white", linewidth = 0.3) +
      geom_sf(data = gr$pl, colour = "black", linewidth = 0.6)
  p + skala + labs(fill = legenda) +
    labs(title = tytul, x = NULL, y = NULL) +
    coord_sf(xlim = c(14, 24.3), ylim = c(49, 55), expand = FALSE) +
    motyw + theme(legend.position = "right", legend.key.height = unit(1.2, "cm"))
}
zapisz_rys(mapa("cf_proc", sprintf("Współczynnik wykorzystania mocy CF, %s, %d m",
                                   turbina_info(TURBINA)$nazwa, H_PIASTY),
                "CF [%]", scale_fill_gradientn(colours = c("#F7FBFF", "#C6DBEF", "#6BAED6", "#2171B5", "#08306B"),
                                               labels = przecinek(0))),
           "rys_4_7_mapa_cf.png", szer = 8, wys = 7)
# Mapa błędu średniego MB modelu z aplikacji (P1), skala dopasowana do zakresu P1
zapisz_rys(mapa("mb_model", "Błąd średni MB na 100 m - wariant P1 (model w aplikacji)",
                "MB [m/s]",
                scale_fill_gradient2(low = "#2166AC", mid = "#F2F2F2", high = "#B2182B", midpoint = 0,
                                     labels = function(x) sub("^-", "\u2212", formatC(x, format = "f", digits = 1, decimal.mark = ",")))),
           "rys_4_7_mapa_bias.png", szer = 8, wys = 7)

# Mapa błędu średniego MB w węzłach dla wszystkich wariantów profilu (P1-P5), wspólna skala
MB_ZAKRES <- 3                           # [m/s]; wartości poza zakresem w kolorze skrajnym
mb_dl <- do.call(rbind, lapply(names(WARIANTY), function(k)
  data.frame(lon = wezly_wyn$lon, lat = wezly_wyn$lat, mb = wezly_wyn[[paste0("mb_", k)]],
             wariant = nazwy_paneli[[k]])))
mb_dl$wariant <- factor(mb_dl$wariant, levels = nazwy_paneli)
rys <- ggplot() +
  geom_tile(data = mb_dl, aes(lon, lat, fill = mb), width = 0.25, height = 0.25)
if (!is.null(gr)) rys <- rys + geom_sf(data = gr$woj, colour = "white", linewidth = 0.25, fill = NA) +
  geom_sf(data = gr$pl, colour = "black", linewidth = 0.5, fill = NA)
rys <- rys +
  scale_fill_gradient2(low = "#2166AC", mid = "#F2F2F2", high = "#B2182B", midpoint = 0,
                       limits = c(-MB_ZAKRES, MB_ZAKRES), oob = scales::squish,
                       breaks = seq(-MB_ZAKRES, MB_ZAKRES, 1),
                       labels = function(x) {
                         e <- sub("^-", "\u2212", formatC(x, format = "f", digits = 0))
                         e[x <= -MB_ZAKRES] <- paste0("\u2264 ", e[x <= -MB_ZAKRES])
                         e[x >= MB_ZAKRES] <- paste0("\u2265 ", e[x >= MB_ZAKRES]); e
                       },
                       name = "MB [m/s]") +
  guides(fill = guide_colourbar(title.position = "top")) +
  facet_wrap(~ wariant, ncol = 3) +
  coord_sf(xlim = c(14, 24.3), ylim = c(49, 55), expand = FALSE) +
  labs(x = NULL, y = NULL) +
  motyw + theme(legend.position = c(0.835, 0.24), legend.direction = "horizontal",
                legend.key.width = unit(1.3, "cm"),
                strip.text = element_text(face = "bold", size = 10.5),
                axis.text = element_blank(), panel.grid = element_blank(),
                panel.spacing = unit(0.8, "lines"))
zapisz_rys(rys, "rys_4_7_mapa_bias_warianty.png", szer = 10, wys = 7.4)
for (k in names(WARIANTY)) {
  x <- wezly_wyn[[paste0("mb_", k)]]
  cat(sprintf("MB w węzłach %-11s min %6.2f  max %6.2f m/s, poza zakresem ±%d: %d węzłów\n",
              k, min(x), max(x), MB_ZAKRES, sum(abs(x) > MB_ZAKRES)))
}


# 2. Studium przypadku (4.4), analiza wrażliwości (4.5), turbiny (4.6), czas (4.8)

dane_lok <- list(); wyn_lok <- list(); czasy <- c()
for (i in seq_len(nrow(LOKALIZACJE))) {
  L <- LOKALIZACJE[i, ]
  rm(list = ls(.pamiec_wezlow), envir = .pamiec_wezlow)           # pomiar bez pamięci podręcznej
  czasy[L$nazwa] <- system.time({
    lok <- lokalizacja(WEZLY, L$lat, L$lon)
    d <- wczytaj_dane_punktu(lok)
    w <- oblicz_aep(d, TURBINA, H_PIASTY, "era5", STRATY, FALSE)
  })[["elapsed"]]
  dane_lok[[L$nazwa]] <- d; wyn_lok[[L$nazwa]] <- list(w = w, lok = lok)
}

# --- 4.4 Tabela lokalizacji ----------------------------------------------------------------
# grupy równowagi jak w weryfikacji (4.3) i w aplikacji: klasy pośrednie A-B, B-C, C-D -> chwiejna
tab44 <- do.call(rbind, lapply(names(wyn_lok), function(n) {
  w <- wyn_lok[[n]]$w; lok <- wyn_lok[[n]]$lok; g <- w$godzinowe
  wb <- dopasuj_weibull(g$v_hub)
  kl <- table(factor(g$klasa_pgt, levels = KLASY_PGT))
  data.frame(
    lokalizacja = n, region = LOKALIZACJE$region[LOKALIZACJE$nazwa == n],
    interpolacja = lok$metoda, odl_najblizszy_wezel_km = round(lok$odleglosc_km, 1),
    v10_ms = round(mean(g$v10), 2), v100_ms = round(mean(g$v100), 2), v_piasta_ms = round(w$v_hub_sr, 2),
    weibull_k = round(wb[["k"]], 2), weibull_c_ms = round(wb[["c"]], 2),
    z0_mediana_m = round(median(g$z0), 3), gestosc_srednia = round(mean(g$rho), 3),
    klasa_dominujaca = names(which.max(kl)),
    udzial_chwiejnych_proc = round(100 * mean(grupa_rown(g$klasa_pgt) == GRUPY_ROWN[1]), 1),
    udzial_obojetnych_proc = round(100 * mean(grupa_rown(g$klasa_pgt) == GRUPY_ROWN[2]), 1),
    udzial_stalych_proc = round(100 * mean(grupa_rown(g$klasa_pgt) == GRUPY_ROWN[3]), 1),
    udzial_cd_proc = round(100 * mean(g$klasa_pgt == "C-D"), 1),
    godz_postoju = w$stany[[1]], godz_moc_nominalna = w$stany[[3]], godz_powyzej_v_stop = w$stany[[4]],
    aep_mwh = round(w$aep_mwh), cf_proc = round(w$cf, 1), co2_t = round(w$co2_t))
}))
zapisz_tab(tab44, "tabela_4_4_lokalizacje.csv")

# Produkcja miesięczna
mies <- do.call(rbind, lapply(names(wyn_lok), function(n) {
  g <- wyn_lok[[n]]$w$godzinowe
  data.frame(lokalizacja = n, miesiac = 1:12,
             mwh = as.numeric(tapply(g$P_netto_kw, factor(g$month, levels = 1:12), sum)) / 1000)
}))
mies$lokalizacja <- factor(mies$lokalizacja, levels = LOKALIZACJE$nazwa)
zapisz_tab(transform(mies, mwh = round(mwh, 1)), "tabela_4_4_produkcja_miesieczna.csv")
zapisz_rys(ggplot(mies, aes(miesiac, mwh, colour = lokalizacja)) +
             geom_line(linewidth = 1.1) + geom_point(size = 2) +
             scale_x_continuous(breaks = 1:12, labels = MIESIACE) +
             scale_y_continuous(labels = przecinek(0)) +
             labs(title = "Miesięczna produkcja energii netto", x = NULL, y = "Energia [MWh]", colour = NULL) +
             motyw, "rys_4_4_produkcja_miesieczna.png")

# Udział klas PGT
pgt <- do.call(rbind, lapply(names(wyn_lok), function(n) {
  kl <- table(factor(wyn_lok[[n]]$w$godzinowe$klasa_pgt, levels = KLASY_PGT))
  data.frame(lokalizacja = n, klasa = names(kl), proc = 100 * as.numeric(kl) / sum(kl))
}))
pgt$lokalizacja <- factor(pgt$lokalizacja, levels = rev(LOKALIZACJE$nazwa))
pgt$klasa <- factor(pgt$klasa, levels = rev(KLASY_PGT))
zapisz_rys(ggplot(pgt, aes(proc, lokalizacja, fill = klasa)) +
             geom_col(width = 0.7) +
             scale_fill_manual(values = KOLORY_PGT, breaks = KLASY_PGT, name = "Klasa PGT") +
             scale_x_continuous(labels = przecinek(0), expand = expansion(mult = c(0, 0.03))) +
             labs(title = "Udział klas stabilności PGT w roku", x = "Udział godzin [%]", y = NULL) +
             motyw + guides(fill = guide_legend(nrow = 1)),
           "rys_4_4_klasy_pgt.png", wys = 4.5)

# Cykl dobowy prędkości na piaście (godziny UTC; czas lokalny = UTC+1 zimą, UTC+2 latem)
dob <- do.call(rbind, lapply(names(wyn_lok), function(n) {
  g <- wyn_lok[[n]]$w$godzinowe
  data.frame(lokalizacja = n, godzina = 0:23,
             v_hub = as.numeric(tapply(g$v_hub, factor(g$hour, levels = 0:23), mean)),
             v10 = as.numeric(tapply(g$v10, factor(g$hour, levels = 0:23), mean)))
}))
dob$lokalizacja <- factor(dob$lokalizacja, levels = LOKALIZACJE$nazwa)
zapisz_rys(ggplot(dob, aes(godzina)) +
             geom_line(aes(y = v_hub, colour = lokalizacja), linewidth = 1.1) +
             geom_line(aes(y = v10, colour = lokalizacja), linewidth = 0.7, linetype = "dashed") +
             scale_x_continuous(breaks = seq(0, 23, 3)) +
             scale_y_continuous(labels = przecinek(1)) +
             labs(title = "Średni cykl dobowy prędkości wiatru",
                  subtitle = sprintf("linia ciągła: wysokość piasty %d m, linia przerywana: 10 m", H_PIASTY),
                  x = "Godzina [UTC]", y = "Prędkość [m/s]", colour = NULL) +
             motyw, "rys_4_4_cykl_dobowy.png")

# --- 4.5 Analiza wrażliwości ------------------------------------------------------------------
aep <- function(d, H = H_PIASTY, z0 = "era5", straty = STRATY, lod = FALSE)
  oblicz_aep(d, TURBINA, H, z0, straty, lod)
tab45 <- do.call(rbind, lapply(names(dane_lok), function(n) {
  d <- dane_lok[[n]]
  war <- list(
    "Wariant bazowy (PGT, gęstość godzinowa, z0 z ERA5, straty 10%)" = aep(d),
    "Profil obojętny (bez poprawki stabilności)" = z_wariantem(NEUTRALNY, aep(d)),
    "Businger-Dyer bez ograniczenia z/L" = z_wariantem(BEZ_OGRANICZENIA, aep(d)),
    "Stała gęstość powietrza 1,225 kg/m3" = z_wariantem(STALA_GESTOSC, aep(d)),
    "Szorstkość stała 0,03 m" = aep(d, z0 = 0.03),
    "Szorstkość stała 0,1 m" = aep(d, z0 = 0.1),
    "Szorstkość stała 0,5 m" = aep(d, z0 = 0.5),
    "Oblodzenie łopat uwzględnione" = aep(d, lod = TRUE),
    "Straty systemowe 5%" = aep(d, straty = 5),
    "Straty systemowe 15%" = aep(d, straty = 15))
  baza <- war[[1]]$aep_mwh
  data.frame(lokalizacja = n, wariant = names(war),
             aep_mwh = round(vapply(war, `[[`, 0, "aep_mwh")),
             cf_proc = round(vapply(war, `[[`, 0, "cf"), 1),
             zmiana_proc = round(100 * (vapply(war, `[[`, 0, "aep_mwh") / baza - 1), 1),
             godz_oblodzenia = vapply(war, `[[`, 0, "godz_lodu"))
}))
zapisz_tab(tab45, "tabela_4_5_wrazliwosc.csv")

wys <- do.call(rbind, lapply(names(dane_lok), function(n) {
  d <- dane_lok[[n]]
  do.call(rbind, lapply(WYSOKOSCI, function(H) {
    a <- aep(d, H = H); b <- z_wariantem(NEUTRALNY, aep(d, H = H))
    data.frame(lokalizacja = n, H = H, profil = c("PGT + Businger-Dyer", "Obojętny"),
               aep_mwh = c(a$aep_mwh, b$aep_mwh), cf_proc = c(a$cf, b$cf), v_hub = c(a$v_hub_sr, b$v_hub_sr))
  }))
}))
wys$lokalizacja <- factor(wys$lokalizacja, levels = LOKALIZACJE$nazwa)
zapisz_tab(transform(wys, aep_mwh = round(aep_mwh), cf_proc = round(cf_proc, 1), v_hub = round(v_hub, 2)),
           "tabela_4_5_wysokosc_piasty.csv")
zapisz_rys(ggplot(wys, aes(H, cf_proc, colour = lokalizacja, linetype = profil)) +
             geom_line(linewidth = 1.1) + geom_point(data = wys[wys$profil != "Obojętny", ], size = 2) +
             scale_y_continuous(labels = przecinek(0)) +
             scale_linetype_manual(values = c("PGT + Businger-Dyer" = "solid", "Obojętny" = "dashed")) +
             labs(title = sprintf("Współczynnik wykorzystania mocy a wysokość piasty (%s)", turbina_info(TURBINA)$nazwa),
                  x = "Wysokość piasty [m]", y = "CF [%]", colour = NULL, linetype = NULL) +
             motyw + guides(colour = guide_legend(nrow = 2), linetype = guide_legend(nrow = 2)),
           "rys_4_5_wysokosc_piasty.png")

# --- 4.6 Porównanie turbin -------------------------------------------------------------------
tab46 <- do.call(rbind, lapply(names(dane_lok), function(n) {
  r <- ranking_turbin(dane_lok[[n]], H_PIASTY, "era5", STRATY, FALSE)
  data.frame(lokalizacja = n, turbina = r$nazwa, moc_kw = r$moc_kw,
             srednica_m = TURBINY$srednica[match(r$id, TURBINY$id)],
             aep_mwh = round(r$aep), cf_proc = round(r$cf, 1))
}))
tab46$moc_jednostkowa_w_m2 <- round(tab46$moc_kw * 1000 / (pi * tab46$srednica_m^2 / 4))
zapisz_tab(tab46, "tabela_4_6_turbiny.csv")
tab46$lokalizacja <- factor(tab46$lokalizacja, levels = LOKALIZACJE$nazwa)
tab46$turbina <- factor(tab46$turbina, levels = TURBINY$nazwa[order(TURBINY$moc_kw)])
zapisz_rys(ggplot(tab46, aes(cf_proc, turbina, fill = lokalizacja)) +
             geom_col(position = position_dodge(width = 0.8), width = 0.75) +
             scale_x_continuous(labels = przecinek(0), expand = expansion(mult = c(0, 0.05))) +
             labs(title = sprintf("Współczynnik wykorzystania mocy turbin na wysokości %d m", H_PIASTY),
                  x = "CF [%]", y = NULL, fill = NULL) + motyw,
           "rys_4_6_turbiny.png", wys = 6)

# 3. Podsumowanie liczbowe do tekstu rozdziału

f <- function(x, d = 1) formatC(x, format = "f", digits = d, decimal.mark = ",", big.mark = " ")
baz <- tab45[grepl("^Wariant bazowy", tab45$wariant), ]
neu <- tab45[grepl("^Profil obojętny", tab45$wariant), ]
gst <- tab45[grepl("^Stała gęstość", tab45$wariant), ]
linie <- c(
  "PODSUMOWANIE WYNIKÓW DO ROZDZIAŁU 4",
  sprintf("Turbina: %s, wysokość piasty %d m, straty %d%%, dane ERA5 2025, %d węzłów.",
          turbina_info(TURBINA)$nazwa, H_PIASTY, STRATY, nrow(WEZLY)),
  "", "4.3 Weryfikacja profilu (prędkość na 100 m z 10 m wobec ERA5, wszystkie godziny i węzły):",
  sprintf("  %-50s MB %s m/s, MGE %s m/s, NMB %s, NMGE %s, RMSE %s m/s, r %s", wer$wariant, f(wer$mb_ms, 2),
          f(wer$mge_ms, 2), f(wer$nmb, 3), f(wer$nmge, 3), f(wer$rmse_ms, 2), f(wer$r, 3)),
  sprintf("  Korelacja r (model): %s; liczba godzin: %s", f(r_model, 3), f(sumy["model", "n"], 0)),
  "  Warianty dodatkowe (tylko tabela i tekst):",
  sprintf("  %-50s MB %s m/s, MGE %s m/s, NMB %s, NMGE %s, RMSE %s m/s, r %s", wer_dod$wariant, f(wer_dod$mb_ms, 2),
          f(wer_dod$mge_ms, 2), f(wer_dod$nmb, 3), f(wer_dod$nmge, 3), f(wer_dod$rmse_ms, 2), f(wer_dod$r, 3)),
  sprintf("  Udział grup równowagi [%% godzin] - tabela w aplikacji: %s; oryginalna tabela Pasquilla: %s",
          paste(sprintf("%s %s", names(udzial_grup_model), f(udzial_grup_model)), collapse = ", "),
          paste(sprintf("%s %s", names(udzial_grup_pasquill), f(udzial_grup_pasquill)), collapse = ", ")),
  "", "4.4 Lokalizacje:",
  sprintf("  %-8s v_piasta %s m/s, AEP %s MWh, CF %s%%, CO2 %s t",
          tab44$lokalizacja, f(tab44$v_piasta_ms, 2), f(tab44$aep_mwh, 0), f(tab44$cf_proc),
          f(tab44$co2_t, 0)),
  sprintf("  %-8s równowaga chwiejna %s%% (w tym C-D %s%%), obojętna %s%%, stała %s%% godzin",
          tab44$lokalizacja, f(tab44$udzial_chwiejnych_proc), f(tab44$udzial_cd_proc),
          f(tab44$udzial_obojetnych_proc), f(tab44$udzial_stalych_proc)),
  "", "4.5 Wpływ modelu na AEP (zmiana względem wariantu bazowego):",
  sprintf("  %-8s profil obojętny %s%%, stała gęstość %s%%", baz$lokalizacja,
          f(neu$zmiana_proc), f(gst$zmiana_proc)),
  "", "4.7 Mapa (wszystkie węzły):",
  sprintf("  CF: min %s%%, mediana %s%%, max %s%%; średnia prędkość na piaście %s-%s m/s",
          f(min(wezly_wyn$cf_proc)), f(median(wezly_wyn$cf_proc)), f(max(wezly_wyn$cf_proc)),
          f(min(wezly_wyn$v_hub), 2), f(max(wezly_wyn$v_hub), 2)),
  "", "4.8 Czas obliczeń dla jednego punktu (wczytanie + interpolacja + AEP, bez pamięci podręcznej):",
  sprintf("  %-8s %s s", names(czasy), f(czasy, 2)))
writeLines(linie, file.path(folder_wynikow, "podsumowanie_rozdz4.txt"), useBytes = FALSE)
cat(linie, sep = "\n")
setwd(stary_wd)
cat("\nGotowe. Wyniki w folderze:", folder_wynikow, "\n")
