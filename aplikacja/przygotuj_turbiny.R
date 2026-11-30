# Pobiera krzywe mocy i parametry turbin z otwartej bazy OEDB (Open Energy
# Database), rozpowszechnianej razem z biblioteką windpowerlib (licencja MIT),
# i zapisuje je w formacie, który czyta aplikacja:
#   dane_turbin/turbiny.csv      - parametry turbin
#   dane_turbin/krzywe_mocy.csv  - krzywe mocy (id, v [m/s], P_kw [kW])


# Wersja bazy przypięta do konkretnego commita repozytorium windpowerlib
# (z 20.02.2024), żeby wynik był zawsze taki sam.
COMMIT <- "191d8ca894d6d830997630fa3599f048d6e8c7b4"
URL_BAZY <- paste0("https://raw.githubusercontent.com/wind-python/windpowerlib/", COMMIT, "/windpowerlib/oedb/")
FOLDER   <- "dane_turbin"

# --- Turbiny w aplikacji -----------------------------------------------------
# v_stop   - prędkość wyłączenia wg producenta [m/s] (krzywe w bazie bywają
#            ucięte wcześniej, np. V90 kończy się na 16,5 m/s)
# h_typowa - domyślna wysokość piasty ustawiana w aplikacji [m]
# karta    - strona z kartą techniczną turbiny
WYBOR <- data.frame(
  id   = c("v90", "ge275", "n131", "v126", "swt36", "e141"),
  typ  = c("V90/2000", "GE120/2750", "N131/3000", "V126/3450", "SWT130/3600", "E-141/4200"),
  nazwa = c("Vestas V90-2.0", "GE 2.75-120", "Nordex N131/3000", "Vestas V126-3.45",
            "Siemens SWT-3.6-130", "Enercon E-141 EP4"),
  v_stop   = c(25, 25, 20, 22.5, 25, 25),
  h_typowa = c(105, 110, 134, 137, 135, 129),
  karta = c(
    "https://en.wind-turbine-models.com/turbines/16-vestas-v90",
    "https://en.wind-turbine-models.com/turbines/983-ge-vernova-ge-2.75-120",
    "https://en.wind-turbine-models.com/turbines/837-nordex-n131-3000-delta",
    "https://en.wind-turbine-models.com/turbines/1249-vestas-v126-3.45",
    "https://en.wind-turbine-models.com/turbines/1468-siemens-swt-3.6-130",
    "https://en.wind-turbine-models.com/turbines/1297-enercon-e-141-ep4"
  ),
  stringsAsFactors = FALSE
)

# --- Pobranie bazy OEDB --------------------------------------------------------
cat("Pobieram bazę turbin OEDB...\n")
krzywe_oedb <- utils::read.csv(paste0(URL_BAZY, "power_curves.csv"), check.names = FALSE, stringsAsFactors = FALSE)
dane_oedb   <- utils::read.csv(paste0(URL_BAZY, "turbine_data.csv"), stringsAsFactors = FALSE)
cat("W bazie:", nrow(krzywe_oedb), "krzywych mocy\n")

brak <- setdiff(WYBOR$typ, krzywe_oedb$turbine_type)
if (length(brak)) stop("Brak w bazie OEDB: ", paste(brak, collapse = ", "))

# --- Krzywe mocy -----------------------------------------------------------------
# Kolumny tabeli power_curves.csv to kolejne prędkości wiatru [m/s],
# wartości to moc [W].
predkosci <- suppressWarnings(as.numeric(names(krzywe_oedb)[-1]))

krzywe <- do.call(rbind, lapply(seq_len(nrow(WYBOR)), function(i) {
  w <- WYBOR[i, ]
  wiersz <- unlist(krzywe_oedb[krzywe_oedb$turbine_type == w$typ, -1])
  ok <- !is.na(wiersz) & !is.na(predkosci)
  k <- data.frame(v = predkosci[ok], P = as.numeric(wiersz[ok]) / 1000)   # W -> kW
  k <- k[order(k$v), ]

  # Uzupełnienie płaskiej części krzywej do prędkości wyłączenia (co 0,5 m/s)
  if (max(k$v) < w$v_stop) {
    v_dod <- seq(max(k$v) + 0.5, w$v_stop, by = 0.5)
    k <- rbind(k, data.frame(v = v_dod, P = k$P[nrow(k)]))
  }
  k <- k[k$v <= w$v_stop + 1e-9, ]
  if (k$v[1] > 0) k <- rbind(data.frame(v = 0, P = 0), k)

  data.frame(id = w$id, v = k$v, P_kw = round(k$P, 1))
}))

# --- Parametry turbin -----------------------------------------------------------
turbiny <- do.call(rbind, lapply(seq_len(nrow(WYBOR)), function(i) {
  w <- WYBOR[i, ]
  d <- dane_oedb[dane_oedb$turbine_type == w$typ, ][1, ]
  data.frame(
    id = w$id, nazwa = w$nazwa,
    moc_kw = round(as.numeric(d$nominal_power) / 1000),
    srednica = as.numeric(d$rotor_diameter),
    v_stop = w$v_stop, h_typowa = w$h_typowa,
    h_dostepne = gsub("^;|;$", "", gsub(" ", "", d$hub_height)),
    oedb_typ = w$typ, karta_url = w$karta
  )
}))

# --- Zapis ------------------------------------------------------------------------
dir.create(FOLDER, showWarnings = FALSE)
utils::write.csv(turbiny, file.path(FOLDER, "turbiny.csv"), row.names = FALSE, fileEncoding = "UTF-8")
utils::write.csv(krzywe,  file.path(FOLDER, "krzywe_mocy.csv"), row.names = FALSE)

cat("\nZapisano", nrow(turbiny), "turbin i", nrow(krzywe), "punktów krzywych mocy do folderu", FOLDER, "\n")
print(turbiny[, c("nazwa", "moc_kw", "srednica", "v_stop")], row.names = FALSE)
