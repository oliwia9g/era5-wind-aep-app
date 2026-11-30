# =============================================================================
# SILNIK OBLICZENIOWY AEP
# Kolejność kroków odpowiada rozdziałowi 3.2 pracy:
#   3.2.2 profil pionowy wiatru: klasa PGT -> długość Obukhova L (Golder)
#         -> poprawka stabilności psi_m (Businger-Dyer) -> u(H)  (wzór 4)
#   3.2.3 korekta gęstości powietrza (wzory 5-6)
#   3.2.4 oblodzenie i straty systemowe (wzór 7)
#   3.2.5 wskaźniki: AEP, CF, CO2 (wzory 8-10)


# --- Klasa stabilności PGT (tabela 2) ------------------------------------------
# Wejście: prędkość wiatru na 10 m, promieniowanie [W/m2], zachmurzenie (0-1).
# Dzień = promieniowanie > 0; kolumny dnia wg natężenia promieniowania,
# kolumny nocy wg zachmurzenia.
TABELA_PGT <- matrix(c(
  #  silne  umiark.  słabe   noc_zachm  noc_pogodna
  "A",   "A-B",  "B",    "D",       "G",    # v < 2
  "A-B", "B",    "C",    "D",       "F",    # 2-3
  "B",   "B-C",  "C",    "D",       "E",    # 3-4
  "C",   "C-D",  "D",    "D",       "D",    # 4-6
  "C",   "D",    "D",    "D",       "D"     # > 6
), nrow = 5, byrow = TRUE)
KLASY_PGT <- c("A", "A-B", "B", "B-C", "C", "C-D", "D", "E", "F", "G")

klasa_pgt <- function(v10, rad, zachm) {
  kol <- ifelse(rad > 0,
                ifelse(rad > PGT_PROG_SILNE, 1L, ifelse(rad > PGT_PROG_UMIARK, 2L, 3L)),
                ifelse(zachm > PGT_PROG_ZACHM, 4L, 5L))
  wier <- findInterval(v10, c(2, 3, 4, 6)) + 1L
  TABELA_PGT[cbind(wier, kol)]
}

# --- Odwrotność długości Monina-Obukhova 1/L (Golder 1972) ---------------------
# 1/L = a + b*log10(z0). Klasy pośrednie (np. A-B) = średnia z obu klas.
# Klasa G (nie występuje u Goldera) jest traktowana jak F.
odwrotnosc_L <- function(klasa, z0) {
  z0 <- rep_len(z0, length(klasa))
  out <- numeric(length(klasa))
  for (k in unique(klasa)) {
    i <- which(klasa == k)
    cz <- strsplit(k, "-", fixed = TRUE)[[1]]
    cz[cz == "G"] <- "F"
    out[i] <- Reduce(`+`, lapply(cz, function(c) {
      v <- GOLDER[c, 1] + GOLDER[c, 2] * log10(z0[i])
      # aproksymacja liniowa dla z0 > ok. 1,3 m zmieniałaby znak 1/L klas C i E:
      # klasy chwiejne mają 1/L <= 0, klasy stałe 1/L >= 0
      if (c %in% c("A", "B", "C")) pmin(v, 0) else if (c %in% c("E", "F")) pmax(v, 0) else v
    })) / length(cz)
  }
  out
}

# --- Scałkowana funkcja stabilności psi_m (Businger-Dyer, tabela 3) ------------
# niestabilna: phi_m = (1 - 16 z/L)^(-1/4); stabilna: phi_m = 1 + 5 z/L,
# z/L ograniczone do ZETA_MAX (granica stosowalności postaci liniowej).
psi_m <- function(zeta) {
  out <- numeric(length(zeta))
  ns <- zeta < 0
  x <- (1 - 16 * zeta[ns])^0.25
  out[ns] <- 2 * log((1 + x) / 2) + log((1 + x^2) / 2) - 2 * atan(x) + pi / 2
  st <- zeta > 0
  out[st] <- -5 * pmin(zeta[st], ZETA_MAX)
  out
}

# Człon profilu z wzoru (4): ln(z/z0) - psi_m(z/L) + psi_m(z0/L)
czlon_profilu <- function(z, z0, odwL) log(z / z0) - psi_m(z * odwL) + psi_m(z0 * odwL)

# Parametry profilu dla każdej godziny: z0, klasa PGT, 1/L i efektywne u*
parametry_profilu <- function(dane, z0_wybor = "era5") {
  z0 <- if (identical(z0_wybor, "era5")) pmax(dane$surf_roughness, 1e-4) else rep(as.numeric(z0_wybor), nrow(dane))
  klasa <- klasa_pgt(dane$wind_speed_10m, dane$solar_radiation_wm2, dane$cloud_cover)
  odwL <- odwrotnosc_L(klasa, z0)
  # u* wyznaczone z prędkości ERA5 na wysokości odniesienia (kotwica profilu).
  # Sam u* z ERA5 z fsr nie odtwarza wiatru ERA5 (zaniżenie ok. 2 m/s na 100 m).
  ustar <- KAPPA * dane$wind_speed_100m / czlon_profilu(Z_REF, z0, odwL)
  list(z0 = z0, klasa = klasa, odwL = odwL, ustar = ustar)
}

# Prędkość wiatru na wysokości H (wzór 4)
predkosc_na_wysokosci <- function(dane, H, z0_wybor = "era5", pp = NULL) {
  if (is.null(pp)) pp <- parametry_profilu(dane, z0_wybor)
  pmax(0, pp$ustar / KAPPA * czlon_profilu(H, pp$z0, pp$odwL))
}

# Weryfikacja modelu: prędkość na 100 m przewidziana z wiatru ERA5 na 10 m
# (ten sam model PGT + Golder + psi_m) w porównaniu z ERA5 na 100 m
weryfikacja_profilu <- function(dane, z0_wybor = "era5", pp = NULL) {
  if (is.null(pp)) pp <- parametry_profilu(dane, z0_wybor)
  pred <- dane$wind_speed_10m * czlon_profilu(100, pp$z0, pp$odwL) / czlon_profilu(10, pp$z0, pp$odwL)
  neut <- dane$wind_speed_10m * log(100 / pp$z0) / log(10 / pp$z0)
  # wariant porównawczy: wzór (4) z prędkością tarcia pobraną wprost z ERA5
  ust <- if (is.null(dane$friction_velocity)) NA_real_ else
    dane$friction_velocity / KAPPA * czlon_profilu(100, pp$z0, pp$odwL)
  obs <- dane$wind_speed_100m
  c(bias = mean(pred - obs), rmse = sqrt(mean((pred - obs)^2)),
    bias_neutr = mean(neut - obs), rmse_neutr = sqrt(mean((neut - obs)^2)),
    bias_ustar = mean(ust - obs), rmse_ustar = sqrt(mean((ust - obs)^2)),
    r = stats::cor(pred, obs))
}

# Gęstość z równania stanu dla temperatury wirtualnej Tv = T(1 + 0,608 q),
# q z punktu rosy (wzór Magnusa); ciśnienie przy powierzchni (wzór 5).
gestosc_powietrza <- function(dane) {
  T_K <- dane$temp_celsius + 273.15
  e   <- 6.112 * exp(17.67 * dane$dewpoint_celsius / (dane$dewpoint_celsius + 243.5))  # hPa
  q   <- 0.622 * e / (dane$pressure_hpa - 0.378 * e)
  Tv  <- T_K * (1 + 0.608 * q)
  dane$pressure_hpa * 100 / (RD * Tv)               # wzór 5
}

oblicz_aep <- function(dane, turbina_id, H, z0_wybor = "era5", straty_proc = 10, oblodzenie = FALSE) {
  t <- turbina_info(turbina_id)
  krzywa <- krzywa_mocy(turbina_id)

  pp    <- parametry_profilu(dane, z0_wybor)
  v_hub <- predkosc_na_wysokosci(dane, H, pp = pp)
  kier  <- (atan2(-dane$u100, -dane$v100) * 180 / pi + 360) %% 360   # wzory 2-3
  rho   <- gestosc_powietrza(dane)

  P_std <- stats::approx(krzywa$v, krzywa$P, xout = v_hub, rule = 2)$y
  # Korekta gęstości wg IEC 61400-12-1 dla turbin z regulacją kąta łopat (pitch):
  # krzywą mocy odczytuje się dla prędkości znormalizowanej v_n = v * (rho/rho0)^(1/3)
  # (wzór 6). O wyłączeniu turbiny decyduje rzeczywista prędkość wiatru v_hub.
  v_n   <- v_hub * (rho / RHO0)^(1 / 3)
  k     <- KRZYWE[KRZYWE$id == turbina_id, ]
  P_rho <- stats::approx(k$v, k$P_kw, xout = v_n, rule = 2)$y
  P_rho[v_hub > t$v_stop] <- 0
  lod   <- if (isTRUE(oblodzenie)) {
    dane$temp_celsius <= 0 & (dane$temp_celsius - dane$dewpoint_celsius) <= 1.5
  } else rep(FALSE, nrow(dane))
  P_lod <- ifelse(lod, P_rho * C_ICE, P_rho)
  P_net <- P_lod * (1 - straty_proc / 100)

  n_h <- nrow(dane)
  E <- c(brutto = sum(P_std), gestosc = sum(P_rho), lod = sum(P_lod), netto = sum(P_net)) / 1000
  aep <- unname(E["netto"])
  v_nom <- predkosc_nominalna(turbina_id)

  stany <- c(
    "Postój (poniżej v startowej)" = sum(v_hub < t$v_start),
    "Praca częściowa"              = sum(v_hub >= t$v_start & v_hub < v_nom),
    "Moc nominalna"                = sum(v_hub >= v_nom & v_hub <= t$v_stop),
    "Wyłączenie (powyżej v stop)"  = sum(v_hub > t$v_stop)
  )

  # Energia kinetyczna wiatru przepływająca przez powierzchnię omiataną wirnika
  # (punkt wyjścia łańcucha sprawności; 1/2 * rho * A * v^3, W -> MWh)
  A <- pi * t$srednica^2 / 4
  E_wiatr <- sum(0.5 * rho * A * v_hub^3) / 1e6

  list(
    energia_wiatru = E_wiatr,
    godzinowe = data.frame(
      date = dane$date, month = dane$month, hour = dane$hour,
      v10 = dane$wind_speed_10m, v100 = dane$wind_speed_100m, v_hub = v_hub,
      kierunek = kier, rho = rho, v_znorm = v_n, oblodzenie = lod,
      klasa_pgt = pp$klasa, L_m = ifelse(pp$odwL == 0, Inf, 1 / pp$odwL), z0 = pp$z0,
      P_std_kw = P_std, P_rho_kw = P_rho, P_netto_kw = P_net
    ),
    energia = E,
    aep_mwh = aep,
    cf      = aep / (t$moc_kw / 1000 * n_h) * 100,   # wzór 9
    co2_t   = aep * WSK_KOBIZE,                       # wzór 10
    weryfikacja = weryfikacja_profilu(dane, pp = pp),
    v_hub_sr = mean(v_hub),
    godz_lodu = sum(lod),
    stany = stany,
    parametry = list(turbina = t, H = H, z0 = z0_wybor, straty = straty_proc,
                     oblodzenie = oblodzenie, v_nom = v_nom, n_h = n_h)
  )
}

# Parametry Weibulla (MLE, fitdistrplus) dla wektora prędkości
dopasuj_weibull <- function(v) {
  v <- v[is.finite(v) & v > 0]
  fit <- fitdistrplus::fitdist(v, "weibull", method = "mle")
  c(k = unname(fit$estimate["shape"]), c = unname(fit$estimate["scale"]))
}

# Porównanie wszystkich turbin z katalogu w tym samym punkcie i na tej samej
# wysokości piasty (ranking do zakładki "Turbina")
ranking_turbin <- function(dane, H, z0_wybor = "era5", straty_proc = 10, oblodzenie = FALSE) {
  do.call(rbind, lapply(TURBINY$id, function(id) {
    w <- oblicz_aep(dane, id, H, z0_wybor, straty_proc, oblodzenie)
    data.frame(id = id, nazwa = TURBINY$nazwa[TURBINY$id == id],
               moc_kw = TURBINY$moc_kw[TURBINY$id == id], aep = w$aep_mwh, cf = w$cf)
  }))
}
