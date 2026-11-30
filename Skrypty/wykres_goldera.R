library(ggplot2)

# --- Katalog projektu ---------------------------------------------------------
projekt <- if (file.exists("aplikacja/R/konfiguracja.R")) "." else ".."
plik_konf   <- file.path(projekt, "aplikacja", "R", "konfiguracja.R")
plik_silnik <- file.path(projekt, "aplikacja", "R", "silnik.R")
stopifnot(file.exists(plik_konf), file.exists(plik_silnik))

# --- Współczynniki i funkcja z aplikacji ---------------------------------------
# Z plików wykonywane są tylko przypisania GOLDER i odwrotnosc_L, bez reszty
# konfiguracji (która wczytuje m.in. katalog turbin)
wczytaj_obiekt <- function(plik, nazwa) {
  wyr <- Filter(function(e) is.call(e) && identical(e[[1]], as.name("<-")) &&
                  identical(e[[2]], as.name(nazwa)), as.list(parse(plik, encoding = "UTF-8")))
  stopifnot(length(wyr) == 1)
  eval(wyr[[1]], envir = globalenv())
}
wczytaj_obiekt(plik_konf, "GOLDER")
wczytaj_obiekt(plik_silnik, "odwrotnosc_L")
print(GOLDER)

# --- Dane do wykresu ----------------------------------------------------------
z0 <- 10^seq(log10(0.001), log10(4), length.out = 200)
dane <- do.call(rbind, lapply(rownames(GOLDER), function(k) {
  data.frame(klasa = k, z0 = z0, odwL = odwrotnosc_L(rep(k, length(z0)), z0))
}))

# Etykiety klas przy dolnym końcu linii (z0 = 0,001 m), gdzie linie są najdalej od siebie
etykiety <- dane[dane$z0 == min(dane$z0), ]

# --- Wykres -------------------------------------------------------------------
wykres <- ggplot(dane, aes(x = odwL, y = z0, colour = klasa)) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey40", linewidth = 0.4) +
  geom_line(linewidth = 1.2) +
  geom_label(data = etykiety, aes(label = klasa), vjust = 1.25, size = 4,
             fontface = "bold", label.size = 0, fill = "white", show.legend = FALSE) +
  scale_y_log10(breaks = c(0.001, 0.01, 0.1, 1, 4),
                labels = c("0,001", "0,01", "0,1", "1", "4"),
                expand = expansion(mult = c(0.12, 0.04))) +
  scale_x_continuous(breaks = seq(-0.20, 0.15, by = 0.05),
                     labels = function(x) formatC(x, format = "f", digits = 2, decimal.mark = ",")) +
  labs(title = "Zależność parametru stabilności L od szorstkości z0",
       x = expression("Odwrotność długości Monina-Obukhova " * L^{-1} * " [" * m^{-1} * "]"),
       y = expression("Szorstkość podłoża " * z[0] * " [m]"),
       colour = "Klasa") +
  theme_minimal(base_size = 13) +
  theme(plot.title = element_text(face = "bold"),
        axis.title = element_text(face = "bold"),
        panel.border = element_rect(colour = "black", fill = NA),
        legend.position = "right")

plik_wyj <- file.path(projekt, "wykres_goldera_model.png")
ggsave(plik_wyj, wykres, width = 9, height = 5.2, dpi = 300, bg = "white")
cat("Zapisano:", normalizePath(plik_wyj), "\n")
