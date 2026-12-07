# KONFIGURACJA: stałe fizyczne, parametry modelu, katalog turbin, palety

# --- Stałe fizyczne ----------------------------------------------------------
KAPPA       <- 0.4      # stała von Kármána [-]
RD          <- 287.05   # stała gazowa suchego powietrza [J/(kg*K)]
RHO0        <- 1.225    # gęstość referencyjna krzywych mocy [kg/m3]
C_ICE       <- 0.80     # współczynnik redukcji mocy przy oblodzeniu [-]
WSK_KOBIZE  <- 0.717    # wskaźnik emisyjności KOBiZE [t CO2 / MWh]

APP_NAZWA   <- "ERA5 Wind AEP"

`%||%` <- function(a, b) if (is.null(a)) b else a

# --- Model profilu wiatru (rozdz. 3.2.2) ---------------------------------------
# Wysokość odniesienia: profil Monina-Obukhova jest "zakotwiczony" w prędkości
# ERA5 na 100 m (tab. 1: główna zmienna wejściowa), a z 10 m liczona jest
# klasa PGT i weryfikacja modelu.
Z_REF <- 100
# Progi natężenia promieniowania dla klas PGT w dzień [W/m2]
# (silne / umiarkowane / słabe nasłonecznienie). Sprawdź i zacytuj źródło progów.
PGT_PROG_SILNE  <- 600
PGT_PROG_UMIARK <- 300
# Noc: zachmurzenie powyżej tego progu (0-1) -> kolumna "duże zachmurzenie"
PGT_PROG_ZACHM  <- 0.5
# Współczynniki Goldera: 1/L = a + b*log10(z0)  (Golder 1972, wg Seinfeld i Pandis)
GOLDER <- rbind(
  A = c(-0.096,  0.029),
  B = c(-0.037,  0.029),
  C = c(-0.002,  0.018),
  D = c( 0,      0    ),
  E = c( 0.004, -0.018),
  F = c( 0.035, -0.036)
)
# Granica stosowalności liniowej funkcji stabilnej Businger-Dyera (z/L <= 1)
ZETA_MAX <- 1

# Ścieżki do danych, względem folderu z app.R (można też podać pełną ścieżkę,
# np. "C:/Users/.../Inz/dane/dane_rds_2025"). Aplikacja sprawdza kolejno:
# folder .rds (wynik przygotuj_dane.R) -> folder CSV -> tryb demonstracyjny.
# na serwerze (shinyapps.io) dane leżą w folderze aplikacji, lokalnie w ../dane
FOLDER_RDS    <- if (dir.exists("dane_rds_2025")) "dane_rds_2025" else "../dane/dane_rds_2025"
FOLDER_DANYCH <- "../dane/dane_punkty_2025_657"

# --- Katalog turbin ----------------------------------------------------------
# Krzywe mocy z otwartej bazy OEDB (rozpowszechnianej z biblioteką windpowerlib,
# licencja MIT). Pliki w dane_turbin/ tworzy skrypt przygotuj_turbiny.R; nową
# turbinę dodajesz, dopisując ją w tabeli WYBOR w tym skrypcie.
TURBINY <- utils::read.csv("dane_turbin/turbiny.csv", stringsAsFactors = FALSE, encoding = "UTF-8")
KRZYWE  <- utils::read.csv("dane_turbin/krzywe_mocy.csv", stringsAsFactors = FALSE)
TURBINY$v_start <- vapply(TURBINY$id, function(i) {
  k <- KRZYWE[KRZYWE$id == i, ]; min(k$v[k$P_kw > 0])
}, numeric(1))

turbina_info <- function(id) as.list(TURBINY[TURBINY$id == id, ])

# Krzywa mocy przy gęstości referencyjnej; powyżej prędkości wyłączenia P = 0
krzywa_mocy <- function(id) {
  k <- KRZYWE[KRZYWE$id == id, ]
  vs <- turbina_info(id)$v_stop
  data.frame(v = c(k$v, vs + 0.01, 60), P = c(k$P_kw, 0, 0))
}

# Prędkość nominalna odczytana z krzywej (pierwsze v, przy którym P >= 99% Pmax)
predkosc_nominalna <- function(id) {
  k <- KRZYWE[KRZYWE$id == id, ]
  min(k$v[k$P_kw >= 0.99 * max(k$P_kw)])
}

# --- Palety --------------------------------------------------------------------
# Kolory serii sprawdzone walidatorem (CVD i rozróżnialność) dla obu motywów.
paleta <- function(ciemny = FALSE) {
  # skala prędkości wiatru wspólna z mapą (błękit -> czerwień), dla przedziałów
  # < 3, 3-6, 6-9, 9-12, > 12 m/s
  wiatr <- c("#3B4BA8", "#2F7FC1", "#4DBB7A", "#F0A73A", "#E0533D")
  if (isTRUE(ciemny)) {
    list(
      ink = "#ECEEF1", muted = "#9BA3AE", grid = "rgba(236,238,241,0.07)",
      surface = "#16191E", teal = "#5AA9E6", amber = "#7C6AF0", aep = "#3FB984",
      strata = "#E5534B", lod = "#8EC9E8", straty = "#59616C", neutral = "#3A414B",
      akcent_tekst = "#FFFFFF", wiatr = wiatr,
      seq = c("#12261D", "#17583B", "#22895A", "#3FB984", "#A6E3C4"),
      sezony = c("#3987e5", "#199e70", "#c98500", "#9085e9")
    )
  } else {
    list(
      ink = "#15181D", muted = "#5F6773", grid = "rgba(21,24,29,0.07)",
      surface = "#FFFFFF", teal = "#2F86C8", amber = "#6E56CF", aep = "#1E9E66",
      strata = "#D2433A", lod = "#7DBBE0", straty = "#A3ABB5", neutral = "#C5CBD3",
      akcent_tekst = "#FFFFFF", wiatr = wiatr,
      seq = c("#E3F4EB", "#A9DDC2", "#5DBE8E", "#1E9E66", "#0F5E3C"),
      sezony = c("#2a78d6", "#1baf7a", "#eda100", "#6250d6")
    )
  }
}

SEZONY <- c("Zima", "Wiosna", "Lato", "Jesień")
sezon_z_miesiaca <- function(m) {
  factor(SEZONY[c(1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 1)[m]], levels = SEZONY)
}

MIESIACE <- c("sty", "lut", "mar", "kwi", "maj", "cze",
              "lip", "sie", "wrz", "paź", "lis", "gru")

# Formatowanie liczb po polsku: spacja tysięcy, przecinek dziesiętny
fmt <- function(x, d = 0) {
  formatC(round(x, d), format = "f", digits = d, big.mark = " ", decimal.mark = ",")
}
