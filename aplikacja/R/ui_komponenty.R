# KOMPONENTY INTERFEJSU (HTML generowany z R)

library(htmltools)

# Ikona (i) z podpowiedzią po najechaniu lub dotknięciu
info <- function(opis, placement = "right") {
  bslib::tooltip(
    tags$span(class = "info-ikona", tabindex = "0", role = "button", `aria-label` = "Wyjaśnienie",
              shiny::icon("circle-info")),
    opis, placement = placement
  )
}
# Etykieta pola z podpowiedzią
etykieta <- function(tekst, opis) tags$span(class = "etykieta", tekst, info(opis))

# Link zewnętrzny otwierany w nowej karcie, z czytelną nazwą zamiast adresu
link_zewn <- function(tekst, url, opis = NULL) {
  tags$a(href = url, target = "_blank", rel = "noopener noreferrer", class = "link-zewn",
         tags$span(class = "link-tekst", tekst),
         if (!is.null(opis)) tags$span(class = "link-opis", opis),
         shiny::icon("arrow-up-right-from-square", class = "link-ikona"))
}
domena <- function(url) sub("^www\\.", "", sub("^https?://([^/]+).*$", "\\1", url))

# Teksty podpowiedzi (prosty język, dla osób spoza branży)
POMOC <- list(
  lokalizacja = "Miejsce, dla którego liczymy produkcję energii. Dane o wietrze pochodzą z siatki ERA5 z punktami co około 25 km i są uśredniane z najbliższych punktów.",
  turbina = "Model elektrowni wiatrowej. Moc nominalna to największa moc, jaką turbina oddaje do sieci, a większy wirnik zbiera więcej wiatru.",
  wysokosc = "Wysokość osi wirnika nad ziemią. Wyżej zwykle wieje mocniej i równiej, ale wyższa wieża jest droższa.",
  szorstkosc = "Opisuje, jak mocno teren hamuje wiatr przy ziemi. Pole i łąki hamują słabo, las i zabudowa mocno. Wartość z ERA5 zmienia się w ciągu roku, np. gdy rosną uprawy.",
  straty = "Część energii, która nie trafia do sieci: postoje serwisowe i awarie, straty w kablach i transformatorze, wzajemne zasłanianie się turbin. Często przyjmuje się około 10-15%.",
  oblodzenie = "Zimą, przy mrozie i wilgotnym powietrzu, na łopatach osadza się lód i turbina pracuje gorzej. Po włączeniu w takich godzinach moc jest obniżana o 20%.",
  aep = "Ile energii elektrycznej turbina wyprodukuje w ciągu roku, po odjęciu wszystkich strat.",
  wiatr = "Średnia prędkość wiatru na wysokości osi wirnika w roku 2025.",
  cf = "Jaką część maksymalnej możliwej produkcji (praca przez cały rok z pełną mocą) turbina faktycznie osiąga. Dla lądowych farm w Polsce to zwykle kilkadziesiąt procent.",
  co2 = "Ile CO2 wyemitowałaby energetyka konwencjonalna, wytwarzając tę samą ilość energii (wskaźnik KOBiZE dla energii z elektrowni spalających paliwa, 0,717 t/MWh)."
)

# Tytuł kroku w panelu bocznym (kolejne etapy konfiguracji)
krok <- function(nr, tytul) {
  tags$span(class = "krok", tags$span(class = "krok-nr", nr), tytul)
}

# Etykiety turbin jako "karty" w radioButtons
etykiety_turbin <- function() {
  lapply(seq_len(nrow(TURBINY)), function(i) {
    t <- TURBINY[i, ]
    tags$span(class = "turbina-opcja",
      tags$span(class = "turbina-nazwa", t$nazwa),
      tags$span(class = "turbina-meta",
                paste0(fmt(t$moc_kw / 1000, 2), " MW"), tags$span(class = "sep"),
                paste0("wirnik ", t$srednica, " m"))
    )
  })
}

# Rysunek turbiny w skali + smugi wiatru na kilku wysokościach.
# Wysokość wieży i średnica wirnika odpowiadają wybranym parametrom.
# Obrót wirnika, prędkość smug i oblodzenie łopat steruje www/app.js.

svg_turbina <- function(H, D) {
  ziemia <- 246; s <- 218 / (160 + 72)            # px na metr
  hy <- ziemia - H * s; R <- D / 2 * s; cx <- 196
  lopata <- sprintf("M0,0 C%.1f,%.1f %.1f,%.1f 1.3,%.1f L-0.7,%.1f C-2.6,%.1f -2.8,%.1f 0,0 Z",
                    R * 0.075, -R * 0.18, R * 0.065, -R * 0.62, -R, -R, -R * 0.6, -R * 0.2)
  wys_smug <- c(12, 35, 60, 90, 120, 150, 180, 210, 235)
  wzory <- c("26 46", "14 30", "34 58", "18 36", "40 64", "22 44", "30 52", "16 34", "28 50")
  smugi <- paste(vapply(seq_along(wys_smug), function(i) {
    y <- ziemia - wys_smug[i] * s
    sprintf('<line class="ts-smuga" data-z="%d" x1="-20" y1="%.1f" x2="320" y2="%.1f" stroke-dasharray="%s"/>',
            wys_smug[i], y, y, wzory[i])
  }, ""), collapse = "\n  ")
  przeswit <- H - D / 2
  HTML(sprintf('
<svg class="turbina-svg" viewBox="0 0 300 262" role="img" aria-label="Turbina: wieża %d m, wirnik %d m">
  <g class="ts-smugi">
  %s
  </g>
  <line class="ts-ground" x1="0" y1="%.1f" x2="300" y2="%.1f"/>
  <circle class="ts-sweep" cx="%d" cy="%.1f" r="%.1f"/>
  <polygon class="ts-tower" points="%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f"/>
  <rect class="ts-nacelle" x="%.1f" y="%.1f" width="16" height="7" rx="2.8"/>
  <g transform="translate(%d,%.1f)">
    <g class="rotor">
      <path class="ts-blade" d="%s"/>
      <path class="ts-blade" d="%s" transform="rotate(120)"/>
      <path class="ts-blade" d="%s" transform="rotate(240)"/>
      <circle class="ts-hub" r="3.6"/>
    </g>
  </g>
  <g class="ts-dim">
    <line x1="22" y1="%.1f" x2="22" y2="%.1f"/>
    <line x1="16" y1="%.1f" x2="28" y2="%.1f"/><line x1="16" y1="%.1f" x2="28" y2="%.1f"/>
    <text x="30" y="%.1f">H %d m</text>
  </g>
  <text class="ts-note" x="296" y="258" text-anchor="end">prześwit łopat %d m</text>
</svg>',
    H, D, smugi, ziemia, ziemia,
    cx, hy, R,
    cx - 2.3, hy, cx + 2.3, hy, cx + 4.6, ziemia, cx - 4.6, ziemia,
    cx - 4, hy - 3.5,
    cx, hy,
    lopata, lopata, lopata,
    hy, ziemia, hy, hy, ziemia, ziemia, (hy + ziemia) / 2 + 4, H,
    round(przeswit)))
}

# Symulator pracy turbiny: scena + sterowanie odtwarzaniem roku (obsługa w JS)

symulator_ui <- function() {
  tempo <- function(h, etyk, akt = FALSE) {
    tags$button(type = "button", class = paste("sym-tempo-btn", if (akt) "is-active"),
                `data-tempo` = h, etyk)
  }
  div(class = "sym", id = "sym",
    div(class = "sym-scena",
      uiOutput("turbina_svg"),
      div(class = "sym-odczyty",
        div(class = "odczyt", tags$span(class = "odczyt-k", "Wiatr na piaście"),
            tags$span(class = "odczyt-v", tags$span(id = "sym-v", "—"), tags$span(class = "jedn", "m/s"))),
        div(class = "odczyt", tags$span(class = "odczyt-k", "Moc"),
            tags$span(class = "odczyt-v", tags$span(id = "sym-p", "—"), tags$span(class = "jedn", "MW")),
            div(class = "odczyt-pasek", div(id = "sym-p-pasek")))
      )
    ),
    div(class = "sym-panel",
      div(class = "sym-wiersz sym-wiersz-stan",
        div(class = "sym-status", id = "sym-status", `data-stan` = "brak", "Oblicz uzysk, aby uruchomić symulację"),
        div(class = "sym-tempo", role = "group", `aria-label` = "Tempo odtwarzania",
            tempo(24, "doba/s"), tempo(168, "tydzień/s", TRUE), tempo(720, "miesiąc/s"))
      ),
      div(class = "sym-wiersz",
        tags$button(id = "sym-play", class = "sym-play", type = "button", disabled = NA,
                    `aria-label` = "Odtwórz rok", title = "Odtwórz rok 2025 godzina po godzinie",
                    tags$span(class = "ikona-play"), tags$span(class = "ikona-pauza")),
        div(class = "sym-czas",
            tags$span(id = "sym-data", class = "sym-data", "1 sty 2025, 00:00 UTC"),
            tags$span(class = "sym-licznik", "Wyprodukowano od 1 stycznia: ",
                      tags$b(tags$span(id = "sym-e", "0"), " MWh")))
      ),
      div(class = "sym-os",
          HTML('<svg id="sym-spark" class="sym-spark" viewBox="0 0 365 36" preserveAspectRatio="none" aria-hidden="true"></svg>'),
          tags$input(id = "sym-suwak", class = "sym-suwak", type = "range", min = 0, max = 8759, value = 0,
                     step = 1, disabled = NA, `aria-label` = "Godzina roku"),
          div(class = "sym-miesiace", lapply(MIESIACE, tags$span)))
    )
  )
}


# Przepływ energii: od energii wiatru w wirniku do AEP netto (wykres Sankeya
# w SVG). Pasma mają grubość proporcjonalną do energii; straty odpadają w dół.

przeplyw_energii <- function(w) {
  E <- unname(c(w$energia_wiatru, w$energia_wiatru * 16 / 27,
                w$energia["gestosc"], w$energia["lod"], w$energia["netto"]))
  E[3] <- min(E[3], E[2]); E[4] <- min(E[4], E[3]); E[5] <- min(E[5], E[4])
  nazwy  <- c("Energia wiatru w wirniku", "Granica Betza", "Praca turbiny", "Po oblodzeniu", "AEP netto")
  straty <- c("Limit Betza (40,7%)", "Charakterystyka turbiny", "Oblodzenie", "Straty systemowe")
  klasy  <- c("fs-betz", "fs-turb", "fs-lod", "fs-sys")
  y0 <- 96; Hm <- 124; bw <- 10; xs <- c(24, 272, 492, 712, 928)
  h <- pmax(2.5, E / E[1] * Hm)
  el <- character()

  for (i in 1:4) {
    x1 <- xs[i] + bw; x2 <- xs[i + 1]; hh <- h[i + 1]
    el <- c(el, sprintf('<rect class="fs-band%s" x="%.1f" y="%.1f" width="%.1f" height="%.1f"/>',
                       if (i == 4) " fs-band-aep" else "", x1, y0, x2 - x1, hh))
    for (f in c(0.25, 0.5, 0.75)) {
      if (hh > 8 || f == 0.5) el <- c(el, sprintf(
        '<line class="fs-iskry" x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" style="animation-delay:-%.2fs"/>',
        x1, y0 + hh * f, x2, y0 + hh * f, f * 1.7))
    }
    t <- h[i] - h[i + 1]
    stracone <- E[i] - E[i + 1]
    xe <- x1 + 92; yb <- 262; yc <- y0 + h[i + 1] + t / 2
    if (t > 0.4) {
      d <- sprintf("M%.1f,%.1f C%.1f,%.1f %.1f,%.1f %.1f,%.1f", x1, yc, xe, yc, xe, yc, xe, yb)
      el <- c(el,
        sprintf('<path class="fs-loss %s" d="%s" stroke-width="%.1f"/>', klasy[i], d, t),
        sprintf('<path class="fs-iskry fs-iskry-strata" d="%s"/>', d))
    }
    el <- c(el, sprintf(
      '<text class="fs-strata-wart" x="%.1f" y="%.1f" text-anchor="middle">%s</text><text class="fs-strata-nazwa" x="%.1f" y="%.1f" text-anchor="middle">%s</text>',
      xe, yb + 20, if (i == 3 && !isTRUE(w$parametry$oblodzenie)) "nie uwzględniono" else if (stracone < 0.5) "brak" else paste0("−", fmt(stracone), " MWh"), xe, yb + 37, straty[i]))
  }
  for (i in 1:5) {
    anchor <- c("start", "middle", "middle", "middle", "end")[i]
    xt <- c(xs[1], xs[2:4] + bw / 2, xs[5] + bw)[i]
    el <- c(el,
      sprintf('<rect class="fs-node%s" x="%.1f" y="%.1f" width="%d" height="%.1f" rx="2"/>',
              if (i == 5) " fs-node-final" else "", xs[i], y0, bw, h[i]),
      sprintf('<text class="fs-nazwa" x="%.1f" y="%.1f" text-anchor="%s">%s</text>', xt, y0 - 40, anchor, nazwy[i]),
      sprintf('<text class="fs-wart%s" x="%.1f" y="%.1f" text-anchor="%s">%s <tspan class="fs-jedn">MWh</tspan></text>',
              if (i == 5) " fs-wart-final" else "", xt, y0 - 14, anchor, fmt(E[i])))
  }
  sprawnosc <- E[5] / E[1] * 100
  div(class = "przeplyw",
    HTML(sprintf('<svg class="flow-svg" viewBox="0 0 960 310" role="img" aria-label="Przepływ energii od wiatru do AEP netto"><g class="fs-reveal">%s</g></svg>',
                 paste(el, collapse = ""))),
    p(class = "przeplyw-opis",
      sprintf("Do sieci trafia %s%% energii kinetycznej wiatru przepływającego przez wirnik. Teoretyczne maksimum to 59,3%% (granica Betza).",
              fmt(sprawnosc, 1)))
  )
}

# Ekran startowy

ekran_startowy <- function(n_wezlow = NULL, demo = FALSE) {
  div(id = "splash", class = "splash", role = "dialog", `aria-modal` = "true", `aria-labelledby` = "splash-tytul",
    div(class = "splash-karta",
      HTML('<svg class="splash-znak" viewBox="0 0 120 160" aria-hidden="true">
        <path class="splash-wieza" d="M57 62 L63 62 L66 158 L54 158Z"/>
        <g class="splash-rotor">
          <path d="M60 60 C64 40 64 20 61.5 2 L58.5 2 C56 20 56 40 60 60Z"/>
          <path d="M60 60 C64 40 64 20 61.5 2 L58.5 2 C56 20 56 40 60 60Z" transform="rotate(120 60 60)"/>
          <path d="M60 60 C64 40 64 20 61.5 2 L58.5 2 C56 20 56 40 60 60Z" transform="rotate(240 60 60)"/>
          <circle cx="60" cy="60" r="4.5"/>
        </g></svg>'),
      tags$h1(id = "splash-tytul", class = "splash-nazwa", APP_NAZWA),
      p(class = "splash-opis", "Roczna produkcja energii z wiatru dla dowolnego miejsca w Polsce, na podstawie reanalizy ERA5."),
      tags$ol(class = "splash-kroki",
        tags$li(tags$b("Wybierz miejsce"), tags$span("kliknij na mapie lub wpisz adres")),
        tags$li(tags$b("Dobierz turbinę"), tags$span("model, wysokość wieży, straty")),
        tags$li(tags$b("Sprawdź uzysk"), tags$span("energia, wiatr, symulacja roku"))),
      tags$button(id = "splash-wejdz", type = "button", class = "splash-wejdz", disabled = NA,
                  tags$span(class = "splash-wejdz-ladowanie", "Wczytywanie danych\u2026"),
                  tags$span(class = "splash-wejdz-gotowe", "Przejdź do aplikacji")),
      p(class = "splash-stopka",
        if (isTRUE(demo)) "Tryb demonstracyjny: brak plików ERA5 na dysku."
        else if (!is.null(n_wezlow)) sprintf("Reanaliza ERA5 2025, %d węzłów siatki nad Polską.", n_wezlow))
    )
  )
}

# Wyszukiwarka miejsc na mapie (geokodowanie: Nominatim / OpenStreetMap, w JS)

szukaj_ui <- function() {
  div(class = "szukaj", id = "szukaj",
    # Uwaga: bez <form> i przycisku type="submit". Shiny traktuje taki przycisk jak
    # submitButton() i wstrzymuje wysyłanie wszystkich zmian do serwera.
    div(id = "szukaj-form", class = "szukaj-form", role = "search",
      shiny::icon("magnifying-glass", class = "szukaj-lupa"),
      tags$input(id = "szukaj-pole", class = "szukaj-pole", type = "search", enterkeyhint = "search", autocomplete = "off",
                 placeholder = "Miejscowość lub adres", `aria-label` = "Szukaj miejsca",
                 title = "Wpisz miejscowość, adres albo współrzędne, np. 54.20, 16.90"),
      tags$button(type = "button", id = "szukaj-btn", class = "szukaj-btn", "Szukaj")),
    tags$div(id = "szukaj-wyniki", class = "szukaj-wyniki", role = "listbox", hidden = NA)
  )
}


# Pasek wyników (KPI). Jedna karta z hierarchią zamiast 4 identycznych kafelków.

pasek_kpi <- function(w = NULL) {
  pusty <- is.null(w)
  liczba <- function(x, d, jedn) {
    if (pusty) return(tags$span(class = "kpi-liczba kpi-pusta", "—"))
    tags$span(class = "kpi-liczba",
              tags$span(`data-countup` = round(x, d), `data-dec` = d, fmt(x, d)),
              tags$span(class = "kpi-jedn", jedn))
  }
  cf <- if (pusty) 0 else w$cf
  H  <- if (pusty) NULL else w$parametry$H

  div(class = paste("kpi-pasek", if (pusty) "is-empty"),
    div(class = "kpi kpi-glowny",
      div(class = "kpi-etykieta", "Roczna produkcja energii netto (AEP)", info(POMOC$aep, "bottom")),
      liczba(if (pusty) NA else w$aep_mwh, 0, "MWh"),
      div(class = "kpi-opis",
          if (pusty) "Wybierz punkt na mapie i kliknij „Oblicz uzysk”."
          else paste0(w$parametry$turbina$nazwa, ", wieża ", H, " m, straty ", w$parametry$straty, "%"))
    ),
    div(class = "kpi",
      div(class = "kpi-etykieta", "Średni wiatr na piaście", info(POMOC$wiatr, "bottom")),
      liczba(if (pusty) NA else w$v_hub_sr, 1, "m/s"),
      div(class = "kpi-opis", if (pusty) " " else paste0("na wysokości ", H, " m"))
    ),
    div(class = "kpi",
      div(class = "kpi-etykieta", "Wykorzystanie mocy (CF)", info(POMOC$cf, "bottom")),
      liczba(if (pusty) NA else cf, 1, "%"),
      div(class = "kpi-skala", role = "img", `aria-label` = paste0("CF ", round(cf, 1), "% na skali 0-60%"),
          div(class = "kpi-skala-wypelnienie", style = sprintf("width:%.1f%%", min(100, cf / 60 * 100)))),
      div(class = "kpi-opis kpi-skala-opis", tags$span("0%"), tags$span("60%"))
    ),
    div(class = "kpi",
      div(class = "kpi-etykieta", "Uniknięta emisja CO₂", info(POMOC$co2, "bottom")),
      liczba(if (pusty) NA else w$co2_t, 0, "t/rok"),
      div(class = "kpi-opis", "wskaźnik KOBiZE 0,717 t/MWh")
    )
  )
}

# Pasek godzin pracy turbiny w roku (stany od postoju do wyłączenia)
pasek_godzin <- function(w) {
  st <- w$stany; n <- sum(st)
  klasy <- c("st-0", "st-1", "st-2", "st-3")
  div(class = "godziny",
    div(class = "godziny-pasek",
      lapply(seq_along(st), function(i) {
        if (st[i] == 0) return(NULL)
        div(class = paste("godziny-seg", klasy[i]), style = sprintf("flex-grow:%d", st[i]),
            title = sprintf("%s: %s h", names(st)[i], fmt(st[i])))
      })
    ),
    tags$ul(class = "godziny-legenda",
      lapply(seq_along(st), function(i) tags$li(
        tags$span(class = paste("kropka", klasy[i])),
        tags$span(class = "gl-nazwa", names(st)[i]),
        tags$span(class = "gl-wart", paste0(fmt(st[i]), " h")),
        tags$span(class = "gl-proc", paste0(fmt(st[i] / n * 100, 1), "%"))
      ))
    ),
    if (isTRUE(w$parametry$oblodzenie))
      p(class = "godziny-lod", bsicon_lod(), sprintf("Warunki oblodzenia: %s h w roku (moc obniżona do %d%%).",
                                                   fmt(w$godz_lodu), round(C_ICE * 100)))
  )
}

bsicon_lod <- function() shiny::icon("snowflake", class = "me-1")

# Pusty stan dla kart z wykresami
pusty_stan <- function(tekst = "Wybierz punkt na mapie i kliknij „Oblicz uzysk”.") {
  div(class = "pusty-stan", shiny::icon("wind"), p(tekst))
}


# Oś czasu nad mapą: odtwarzanie miesięcy i legenda prędkości (obsługa w JS)

os_czasu_ui <- function(dostepny = TRUE) {
  if (!dostepny) {
    return(div(class = "wiatr-os wiatr-os-brak",
               shiny::icon("circle-info"),
               tags$span("Animacja przepływu wiatru pojawi się po uruchomieniu skryptu przygotuj_dane.R.")))
  }
  tagList(
    div(class = "wiatr-os", id = "wiatr-os",
      tags$button(id = "wiatr-play", class = "wiatr-play is-playing", type = "button",
                  `aria-label` = "Zatrzymaj odtwarzanie miesięcy",
                  tags$span(class = "ikona-play"), tags$span(class = "ikona-pauza")),
      div(class = "wiatr-miesiace", role = "group", `aria-label` = "Miesiąc",
          lapply(seq_along(MIESIACE), function(m)
            tags$button(type = "button", class = "wiatr-mies", `data-m` = m, MIESIACE[m]))),
      tags$button(id = "wiatr-toggle", class = "wiatr-toggle is-on", type = "button",
                  `aria-pressed` = "true", title = "Pokaż lub ukryj animację wiatru", shiny::icon("wind"))
    ),
    div(class = "wiatr-legenda", id = "wiatr-legenda",
        tags$span(class = "wl-tytul", "Średni wiatr na 100 m"),
        div(class = "wl-skala"),
        div(class = "wl-etykiety", tags$span("3"), tags$span("6"), tags$span("9"), tags$span("12 m/s")))
  )
}
