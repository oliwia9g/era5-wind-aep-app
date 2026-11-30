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
UDZIAL_PROBKI <- 0.01      # część godzin z każdego węzła do wykresu rozrzutu (4.3)
set.seed(2025)

# --- Wczytanie silnika aplikacji ---------------------------------------------------
projekt <- normalizePath(if (dir.exists("aplikacja")) "." else "..")
folder_wynikow <- file.path(projekt, "wyniki_rozdz4")
dir.create(folder_wynikow, showWarnings = FALSE)
stary_wd <- setwd(file.path(projekt, "aplikacja"))   # ścieżki w konfiguracji są względne
on.exit(setwd(stary_wd), add = TRUE)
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

WARIANTY <- c(model = "Businger-Dyer, z/L ≤ 1 (model w aplikacji)",
              neutralny = "Profil obojętny (bez poprawki stabilności)",
              bd_bez_ogr = "Businger-Dyer bez ograniczenia z/L",
              bh = "Beljaars-Holtslag",
              ustar_era5 = "Wzór (8) z u* pobranym z ERA5")
sumy <- matrix(0, length(WARIANTY), 3, dimnames = list(names(WARIANTY), c("n", "s", "s2")))
sumy_r <- c(n = 0, x = 0, y = 0, xx = 0, yy = 0, xy = 0)
probka <- list(); wyniki_wezlow <- vector("list", nrow(WEZLY))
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
    e <- pred[[k]] - obs
    sumy[k, ] <- sumy[k, ] + c(length(e), sum(e), sum(e^2))
  }
  x <- pred$model
  sumy_r <- sumy_r + c(length(x), sum(x), sum(obs), sum(x^2), sum(obs^2), sum(x * obs))
  j <- sample(length(x), ceiling(length(x) * UDZIAL_PROBKI))
  probka[[i]] <- data.frame(pred = x[j], obs = obs[j])

  wynik <- oblicz_aep(d, TURBINA, H_PIASTY, "era5", STRATY, FALSE)
  wyniki_wezlow[[i]] <- data.frame(
    lat = w$lat, lon = w$lon, v100 = mean(obs), v_hub = wynik$v_hub_sr,
    aep_mwh = wynik$aep_mwh, cf_proc = wynik$cf, z0_med = median(d$surf_roughness),
    bias_model = mean(pred$model - obs), rmse_model = sqrt(mean((pred$model - obs)^2)))
  if (i %% 50 == 0 || i == nrow(WEZLY))
    cat(sprintf("  węzły: %d/%d (%.0f s)\n", i, nrow(WEZLY), as.numeric(difftime(Sys.time(), t0, units = "secs"))))
}
wezly_wyn <- do.call(rbind, wyniki_wezlow)
probka <- do.call(rbind, probka)

# --- 4.3 Tabela weryfikacji ---------------------------------------------------------
wer <- data.frame(
  wariant = unname(WARIANTY),
  bias_ms = sumy[, "s"] / sumy[, "n"],
  rmse_ms = sqrt(sumy[, "s2"] / sumy[, "n"]),
  liczba_godzin = sumy[, "n"])
r_model <- with(as.list(sumy_r), (n * xy - x * y) / sqrt((n * xx - x^2) * (n * yy - y^2)))
wer$bias_ms <- round(wer$bias_ms, 2); wer$rmse_ms <- round(wer$rmse_ms, 2)
zapisz_tab(wer, "tabela_4_3_weryfikacja_profilu.csv")

rys <- ggplot(probka, aes(obs, pred)) +
  geom_bin2d(bins = 70) +
  geom_abline(slope = 1, intercept = 0, linetype = "dashed") +
  scale_fill_gradient(low = "#C9DDF0", high = "#1F4E79", trans = "log10",
                      name = sprintf("Liczba godzin\n(próba %s%%)", UDZIAL_PROBKI * 100)) +
  coord_equal(xlim = c(0, 25), ylim = c(0, 25)) +
  labs(title = "Weryfikacja profilu wiatru na wysokości 100 m",
       x = "Prędkość ERA5 na 100 m [m/s]", y = "Prędkość z modelu (z 10 m) [m/s]") +
  motyw + theme(legend.position = "right")
zapisz_rys(rys, "rys_4_3_weryfikacja_rozrzut.png", szer = 7.5, wys = 6)

# --- 4.7 Mapa współczynnika wykorzystania mocy -------------------------------------------
zapisz_tab(transform(wezly_wyn, v100 = round(v100, 2), v_hub = round(v_hub, 2),
                     aep_mwh = round(aep_mwh), cf_proc = round(cf_proc, 1),
                     bias_model = round(bias_model, 2), rmse_model = round(rmse_model, 2)),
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
zapisz_rys(mapa("bias_model", "Błąd średni profilu na 100 m (model - ERA5)", "bias [m/s]",
                scale_fill_gradient2(low = "#2166AC", mid = "#F7F7F7", high = "#B2182B", midpoint = 0,
                                     labels = przecinek(1))),
           "rys_4_7_mapa_bias.png", szer = 8, wys = 7)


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
klasy_stale <- c("E", "F", "G"); klasy_chwiejne <- c("A", "A-B", "B", "B-C", "C")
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
    udzial_chwiejnych_proc = round(100 * sum(kl[klasy_chwiejne]) / sum(kl), 1),
    udzial_obojetnych_proc = round(100 * sum(kl[c("C-D", "D")]) / sum(kl), 1),
    udzial_stalych_proc = round(100 * sum(kl[klasy_stale]) / sum(kl), 1),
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
  sprintf("  %-50s bias %s m/s, RMSE %s m/s", wer$wariant, f(wer$bias_ms, 2), f(wer$rmse_ms, 2)),
  sprintf("  Korelacja r (model): %s; liczba godzin: %s", f(r_model, 3), f(sumy["model", "n"], 0)),
  "", "4.4 Lokalizacje:",
  sprintf("  %-8s v_piasta %s m/s, AEP %s MWh, CF %s%%, CO2 %s t, klasy stałe %s%% godzin",
          tab44$lokalizacja, f(tab44$v_piasta_ms, 2), f(tab44$aep_mwh, 0), f(tab44$cf_proc),
          f(tab44$co2_t, 0), f(tab44$udzial_stalych_proc)),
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
cat("\nGotowe. Wyniki w folderze:", folder_wynikow, "\n")
