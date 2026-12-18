#  ERA5 Wind AEP

#    app.R               - interfejs (UI) i logika reaktywna (server)
#    R/konfiguracja.R    - stałe, katalog turbin, krzywe mocy, palety
#    R/dane.R            - węzły ERA5, wczytywanie CSV / tryb demo
#    R/silnik.R          - model fizyczny: profil wiatru, gęstość, AEP
#    R/wykresy.R         - wykresy plotly
#    R/ui_komponenty.R   - komponenty HTML (KPI, rysunek turbiny...)
#    www/styles.css      - wygląd (jasny i ciemny motyw)
#    www/app.js          - interakcje po stronie przeglądarki

library(shiny)
library(bslib)
library(leaflet)
library(plotly)
library(dplyr)
library(DT)
library(fitdistrplus)

BAZA <- wczytaj_wezly()            # z R/dane.R
WEZLY <- BAZA$wezly
TRYB_DEMO <- BAZA$zrodlo == "demo"
ATLAS <- wczytaj_atlas(BAZA)       # miesięczny wiatr na 100 m do animacji przepływu

motyw_app <- bs_theme(
  version = 5,
  bg = "#F4F5F7", fg = "#15181D",
  primary = "#2F86C8", secondary = "#5F6773",
  success = "#1E9E66", warning = "#F2B02E", danger = "#D2433A",
  base_font = "'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif",
  heading_font = "'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif",
  "border-radius" = "0.5rem"
)

ui <- page_navbar(
  id = "zakladki",
  title = tags$span(class = "marka",
    HTML('<svg class="marka-znak" viewBox="0 0 32 32" aria-hidden="true">
            <g class="marka-rotor"><path d="M16 15 C17 10 17 6 16.4 2 L15.6 2 C15 6 15 10 16 15Z"/>
            <path d="M16 15 C17 10 17 6 16.4 2 L15.6 2 C15 6 15 10 16 15Z" transform="rotate(120 16 15)"/>
            <path d="M16 15 C17 10 17 6 16.4 2 L15.6 2 C15 6 15 10 16 15Z" transform="rotate(240 16 15)"/></g>
            <path class="marka-wieza" d="M15.2 16 L16.8 16 L17.6 31 L14.4 31Z"/></svg>'),
    tags$span(class = "marka-nazwa", APP_NAZWA),
    tags$span(class = "marka-opis", "potencjał wiatru i AEP w Polsce")
  ),
  window_title = APP_NAZWA,
  theme = motyw_app,
  fillable = FALSE,
  header = tagList(
    tags$head(
      tags$link(rel = "stylesheet", href = "styles.css"),
      tags$script(src = "app.js"),
      tags$meta(name = "viewport", content = "width=device-width, initial-scale=1")
    ),
    ekran_startowy(nrow(WEZLY), TRYB_DEMO)
  ),

  # Panel boczny ---------------------------
  sidebar = sidebar(
    width = 340, class = "panel-boczny", open = "desktop",
    accordion(
      id = "kroki", open = TRUE, multiple = TRUE,
      accordion_panel(
        krok(1, "Lokalizacja"), value = "lok",
        uiOutput("lok_skrot")
      ),
      accordion_panel(
        krok(2, "Turbina"), value = "tur",
        radioButtons("in_turbine", etykieta("Model turbiny", POMOC$turbina), choiceNames = etykiety_turbin(),
                     choiceValues = TURBINY$id, selected = "n131"),
        sliderInput("in_height", etykieta("Wysokość piasty", POMOC$wysokosc),
                    min = 80, max = 160, value = 120, post = " m", ticks = FALSE)
      ),
      accordion_panel(
        krok(3, "Teren"), value = "teren",
        selectizeInput("in_roughness", etykieta("Szorstkość terenu z₀", POMOC$szorstkosc), choices = c(
          "Z danych ERA5 (zmienna w roku)" = "era5",
          "Otwarte pole (0,03 m)" = 0.03,
          "Niskie uprawy (0,1 m)" = 0.1,
          "Las, zabudowa (0,5 m)" = 0.5
        ), options = list(dropdownParent = "body"))
      ),
      accordion_panel(
        krok(4, "Straty"), value = "straty",
        sliderInput("in_losses", etykieta("Straty systemowe", POMOC$straty),
                    min = 0, max = 30, value = 10, post = "%", ticks = FALSE),
        div(class = "wiersz-przelacznik",
            input_switch("in_winter", "Uwzględnij oblodzenie łopat", value = FALSE),
            info(POMOC$oblodzenie))
      )
    ),
    div(class = "akcje",
      actionButton("btn_calc", class = "btn-oblicz w-100",
                   label = tagList(tags$span(class = "btn-spinner", `aria-hidden` = "true"),
                                   tags$span(class = "btn-tekst", "Oblicz uzysk"))),
      downloadButton("btn_csv", "Pobierz dane godzinowe (CSV)", class = "btn-drugorzedny w-100")
    )
  ),

  # --- Zakładka: Przegląd ---------------------------------------------------------
  nav_panel(
    "Przegląd", value = "przeglad", icon = icon("map-location-dot"),
    uiOutput("baner"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(8, 4)), fill = FALSE,
      card(
        class = "karta-mapa", full_screen = TRUE,
        card_header(tags$span("Przepływ wiatru nad Polską"),
                    tags$small("Kliknij na mapie albo wyszukaj miejsce. Dane w punkcie są interpolowane z najbliższych węzłów ERA5.")),
        card_body(padding = 0, class = "mapa-body",
                  leafletOutput("mapa", height = 560),
                  szukaj_ui(),
                  os_czasu_ui(!is.null(ATLAS)))
      ),
      card(
        class = "karta-sym",
        card_header(tags$span("Symulator pracy turbiny"), tags$small("rok 2025, krok godzinowy")),
        card_body(
          symulator_ui(),
          tags$details(class = "punkt-szczegoly", open = NA,
                       tags$summary("Dane ERA5 dla wybranego punktu"), uiOutput("info_punktu"))
        )
      )
    ),
    uiOutput("kpi"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(8, 4)), fill = FALSE,
      card(card_header(tags$span("Przepływ energii: od wiatru do AEP netto"),
                       tags$small("szerokość pasma odpowiada ilości energii")),
           uiOutput("przeplyw")),
      card(card_header("Czas pracy turbiny w roku"), uiOutput("godziny"))
    )
  ),

  # --- Zakładka: Wiatr ---------------------------------------------------------------
  nav_panel(
    "Wiatr", value = "wiatr", icon = icon("wind"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(6, 6)), fill = FALSE,
      card(full_screen = TRUE, card_header("Róża wiatrów na wysokości piasty"),
           plotlyOutput("plot_roza", height = "400px")),
      card(full_screen = TRUE, card_header("Histogram prędkości i rozkład Weibulla"),
           plotlyOutput("plot_weibull", height = "400px"))
    ),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(8, 4)), fill = FALSE,
      card(full_screen = TRUE,
           card_header(tags$span("Stabilność atmosfery w ciągu doby (klasy PGT)"),
                       tags$small("schemat Pasquilla-Gifforda-Turnera: wiatr na 10 m, promieniowanie, zachmurzenie")),
           plotlyOutput("plot_pgt_dobowy", height = "320px")),
      card(card_header("Częstość klas stabilności"), plotlyOutput("plot_pgt_klasy", height = "320px"))
    ),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(8, 4)), fill = FALSE,
      card(card_header("Statystyki wiatru i parametry Weibulla (MLE)"), DTOutput("tabela_statystyk", height = "auto")),
      card(card_header(tags$span("Weryfikacja profilu wiatru"), tags$small("wiatr na 100 m przewidziany z 10 m")),
           uiOutput("weryfikacja"))
    )
  ),

  # --- Zakładka: Energia -------------------------------------------------------------
  nav_panel(
    "Energia", value = "energia", icon = icon("bolt"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(6, 6)), fill = FALSE,
      card(full_screen = TRUE, card_header("Średni profil dobowy mocy wg pór roku"),
           plotlyOutput("plot_dobowy", height = "360px")),
      card(full_screen = TRUE, card_header("Produkcja miesięczna i straty"),
           plotlyOutput("plot_miesieczny", height = "360px"))
    ),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(7, 5)), fill = FALSE,
      card(full_screen = TRUE, card_header("Średnia moc netto: miesiąc × godzina"),
           plotlyOutput("plot_heatmapa", height = "360px")),
      card(full_screen = TRUE, card_header("Bilans energii: od produkcji brutto do AEP netto"),
           plotlyOutput("plot_bilans", height = "360px"))
    )
  ),

  # --- Zakładka: Turbina --------------------------------------------------------------
  nav_panel(
    "Turbina", value = "turbina", icon = icon("fan"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(8, 4)), fill = FALSE,
      card(full_screen = TRUE, card_header("Krzywa mocy i rozkład godzin pracy"),
           plotlyOutput("plot_krzywa", height = "460px")),
      card(full_screen = TRUE, card_header(tags$span("Kontrola profilu pionowego wiatru"),
                                              tags$small("profil z 100 m i z 10 m wobec danych ERA5")),
           plotlyOutput("plot_profil", height = "460px"))
    ),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(7, 5)), fill = FALSE,
      card(card_header(tags$span("Ranking turbin w wybranym punkcie"),
                       tags$small("ta sama wysokość piasty i straty dla wszystkich modeli")),
           plotlyOutput("plot_ranking", height = "330px")),
      card(card_header("Parametry turbiny"), uiOutput("parametry_turbiny"))
    )
  ),

  # --- Zakładka: Dane i metoda --------------------------------------------------------
  nav_panel(
    "Dane i metoda", value = "metoda", icon = icon("layer-group"),
    layout_columns(
      col_widths = breakpoints(sm = 12, lg = c(7, 5)), fill = FALSE,
      card(card_header("Jak liczony jest uzysk"),
        tags$ol(class = "metoda-kroki",
          tags$li(tags$b("Dane ERA5."), " Godzinowy szereg z 2025 r. (Copernicus C3S). Dla wybranego punktu dane są interpolowane metodą odwrotnych odległości (IDW) z maks. 4 najbliższych węzłów siatki 0,25°."),
          tags$li(tags$b("Klasa stabilności PGT."), " Dla każdej godziny wg schematu Pasquilla-Gifforda-Turnera: prędkość wiatru na 10 m, natężenie promieniowania w dzień (progi ", PGT_PROG_UMIARK, " i ", PGT_PROG_SILNE, " W/m²) i zachmurzenie w nocy."),
          tags$li(tags$b("Długość Monina-Obukhova."), " 1/L = a + b·log₁₀(z₀) wg Goldera (1972); klasy pośrednie uśredniane, klasa G traktowana jak F."),
          tags$li(tags$b("Profil pionowy wiatru."), " Profil logarytmiczny z poprawką stabilności Businger-Dyera, z ograniczeniem z/L ≤ ", ZETA_MAX, ". Prędkość tarcia u* wyznaczana z wiatru ERA5 na ", Z_REF, " m, co zakotwicza profil w danych reanalizy."),
          tags$li(tags$b("Krzywa mocy."), " Charakterystyki producentów z bazy OEDB (windpowerlib). Korekta gęstości wg IEC 61400-12-1 dla turbin z regulacją kąta łopat: krzywą odczytuje się dla prędkości v·(ρ/ρ₀)^⅓, gdzie ρ wynika z ciśnienia, temperatury i wilgotności."),
          tags$li(tags$b("Oblodzenie i straty."), " Gdy T ≤ 0°C, a różnica między temperaturą i punktem rosy nie przekracza 1,5°C, moc spada do 80%. Na końcu odejmowane są straty systemowe."),
          tags$li(tags$b("Wskaźniki."), " Roczna produkcja netto (AEP) jako suma mocy godzinowych, współczynnik wykorzystania mocy (CF) i uniknięta emisja CO₂ ze wskaźnikiem KOBiZE 0,717 t/MWh (energia elektryczna wytworzona w jednostkach spalania paliw, dane za 2024 r.).")
        )
      ),
      card(card_header("Źródło danych"),
        if (TRYB_DEMO) div(class = "zrodlo zrodlo-demo",
          icon("flask"), tags$b("Tryb demonstracyjny"),
          p("Nie znaleziono danych w ", tags$code(FOLDER_RDS), " ani w ", tags$code(FOLDER_DANYCH),
            ". Aplikacja generuje syntetyczny rok o strukturze kolumn identycznej z plikami z przetwarzanie.R."),
          p("Popraw ścieżki w R/konfiguracja.R i uruchom aplikację ponownie, aby liczyć na danych ERA5."))
        else div(class = "zrodlo",
          icon("database"), tags$b("Reanaliza ERA5, rok 2025"),
          p(sprintf("%d węzłów siatki w granicach Polski, krok godzinowy.", nrow(WEZLY)))),
        hr(),
        p(class = "text-muted small mb-2", "Pełny wynik godzinowy dla bieżącego obliczenia:"),
        downloadButton("btn_csv2", "Pobierz dane godzinowe (CSV)", class = "btn-drugorzedny")
      )
    ),
    card(card_header(tags$span("Źródła danych i metod"), tags$small("otwierają się w nowej karcie")),
      div(class = "lista-zrodel",
        link_zewn("ERA5 hourly data on single levels", "https://cds.climate.copernicus.eu/datasets/reanalysis-era5-single-levels",
                  "Copernicus Climate Data Store: dane meteorologiczne"),
        link_zewn("Golder (1972), Boundary-Layer Meteorology 3", "https://doi.org/10.1007/BF00769106",
                  "relacje między klasami stabilności a długością Monina-Obukhova"),
        link_zewn("windpowerlib i baza turbin OEDB", "https://github.com/wind-python/windpowerlib",
                  "krzywe mocy turbin wiatrowych (licencja MIT)"),
        link_zewn("KOBiZE: wskaźniki emisyjności", "https://www.kobize.pl/",
                  "wskaźnik emisji CO₂ dla energii elektrycznej"),
        link_zewn("OpenStreetMap i Nominatim", "https://www.openstreetmap.org/copyright",
                  "mapa podkładowa i wyszukiwanie adresów (licencja ODbL)"),
        link_zewn("Esri World Imagery", "https://www.arcgis.com/home/item.html?id=10df2279f9684e4a9f6a7f08febac2a9",
                  "zdjęcia satelitarne"),
        link_zewn("Natural Earth", "https://www.naturalearthdata.com/",
                  "granice Polski i województw (domena publiczna)")
      )
    )
  ),

  nav_spacer(),
  nav_item(tags$span(class = paste("znacznik-zrodla", if (TRYB_DEMO) "is-demo"),
                     if (TRYB_DEMO) "Dane demonstracyjne" else sprintf("ERA5 2025, %d węzłów", nrow(WEZLY)))),
  nav_item(input_dark_mode(id = "tryb", mode = "dark"))
)

# SERWER -----------------------------------------------------------------------
server <- function(input, output, session) {

  ciemny <- reactive(!identical(input$tryb, "light"))   # domyślnie tryb ciemny
  pal <- reactive(paleta(ciemny()))
  GRANICE_WOJ <- paste(readLines("www/granice/wojewodztwa.geojson", warn = FALSE, encoding = "UTF-8"), collapse = "")
  GRANICA_PL  <- paste(readLines("www/granice/polska.geojson", warn = FALSE, encoding = "UTF-8"), collapse = "")

  wybor <- reactiveVal(NULL)
  wynik <- reactiveVal(NULL)
  ranking <- reactiveVal(NULL)
  param_wyniku <- reactiveVal(NULL)

  # --- Mapa ----------------------------------------------------------------------
  output$mapa <- renderLeaflet({
    # Podkłady bez klucza API: OpenStreetMap (także w wersji stonowanej, dopasowanej
    # do motywu przez filtr CSS) i zdjęcia satelitarne Esri World Imagery
    leaflet(options = leafletOptions(minZoom = 5, maxZoom = 16, zoomControl = FALSE)) |>
      addTiles(group = "Mapa stonowana", options = tileOptions(className = "kafelki-stonowane")) |>
      addTiles(group = "OpenStreetMap") |>
      addProviderTiles(providers$Esri.WorldImagery, group = "Zdjęcia satelitarne") |>
      fitBounds(14.1, 49.0, 24.2, 54.9) |>
      addGeoJSON(GRANICE_WOJ, group = "Granice województw", fill = FALSE, weight = 1, opacity = 0.7,
                 color = "#FFFFFF", options = pathOptions(className = "granica-woj", pointerEvents = "none")) |>
      addGeoJSON(GRANICA_PL, group = "Granice województw", fill = FALSE, weight = 2, opacity = 0.9,
                 color = "#FFFFFF", options = pathOptions(className = "granica-kraj", pointerEvents = "none")) |>
      addCircleMarkers(data = WEZLY, lng = ~lon, lat = ~lat, layerId = ~id, group = "Węzły siatki ERA5",
                       radius = 2, stroke = FALSE, fillColor = isolate(pal()$ink), fillOpacity = 0.45) |>
      addLayersControl(baseGroups = c("Mapa stonowana", "OpenStreetMap", "Zdjęcia satelitarne"),
                       overlayGroups = c("Granice województw", "Węzły siatki ERA5"),
                       position = "topright", options = layersControlOptions(collapsed = TRUE)) |>
      hideGroup("Węzły siatki ERA5") |>
      # przyciski powiększenia na dole oraz warstwa z animacją przepływu wiatru (www/app.js)
      htmlwidgets::onRender("function(el, x) {
        L.control.zoom({ position: 'bottomright', zoomInTitle: 'Przybliż', zoomOutTitle: 'Oddal' }).addTo(this);
        if (window.WiatrMapa) WiatrMapa.podlacz(this);
      }")
  })

  # Atlas wiatru do animacji: wysyłany raz, na starcie sesji
  if (!is.null(ATLAS)) {
    session$sendCustomMessage("atlas", list(
      lat = ATLAS$lat[ATLAS$month == 1], lon = ATLAS$lon[ATLAS$month == 1],
      u = lapply(1:12, function(m) round(ATLAS$u[ATLAS$month == m], 2)),
      v = lapply(1:12, function(m) round(ATLAS$v[ATLAS$month == m], 2)),
      s = lapply(1:12, function(m) round(ATLAS$s[ATLAS$month == m], 2)),
      miesiace = MIESIACE
    ))
  }

  observeEvent(input$tryb, {
    leafletProxy("mapa") |> clearGroup("Węzły siatki ERA5") |>
      addCircleMarkers(data = WEZLY, lng = ~lon, lat = ~lat, layerId = ~id, group = "Węzły siatki ERA5",
                       radius = 2, stroke = FALSE, fillColor = pal()$ink, fillOpacity = 0.45)
    if (!is.null(wybor())) rysuj_wybor(wybor())
  }, ignoreInit = TRUE)

  rysuj_wybor <- function(w) {
    p <- pal(); n <- w$wezly
    m <- leafletProxy("mapa") |> clearGroup("wybor")
    # linie do węzłów użytych w interpolacji, grubość = waga IDW
    for (i in seq_len(nrow(n))) {
      m <- m |>
        addPolylines(lng = c(w$lon, n$lon[i]), lat = c(w$lat, n$lat[i]), group = "wybor",
                     color = p$ink, weight = 1 + 4 * n$waga[i], opacity = 0.75, dashArray = "3 5") |>
        addCircleMarkers(n$lon[i], n$lat[i], group = "wybor", radius = 4, color = p$ink, weight = 1.5,
                         fillColor = p$surface, fillOpacity = 1,
                         label = sprintf("Węzeł ERA5 %s°N %s°E: waga %s%%", fmt(n$lat[i], 2), fmt(n$lon[i], 2), fmt(100 * n$waga[i], 0)))
    }
    m |> addCircleMarkers(w$lon, w$lat, group = "wybor", radius = 7, color = p$surface, weight = 2.5,
                          fillColor = p$amber, fillOpacity = 1)
  }

  # Nazwa wybranego miejsca: z wyszukiwarki albo z geokodowania odwrotnego (JS)
  nazwa_miejsca <- reactiveVal(NULL)

  w_polsce <- function(lat, lon) lat >= 48.9 && lat <= 55 && lon >= 14 && lon <= 24.3

  wybierz <- function(lat, lon, nazwa = NULL) {
    w <- lokalizacja(WEZLY, lat, lon)
    wybor(w)
    rysuj_wybor(w)
    nazwa_miejsca(nazwa)
    if (is.null(nazwa)) session$sendCustomMessage("nazwa-miejsca", list(lat = lat, lon = lon))
  }

  observeEvent(input$mapa_click, wybierz(input$mapa_click$lat, input$mapa_click$lng))
  observeEvent(input$mapa_marker_click, wybierz(input$mapa_marker_click$lat, input$mapa_marker_click$lng))

  # Wynik wyszukiwarki (www/app.js): współrzędne albo wybrany adres
  observeEvent(input$szukaj_punkt, {
    p <- input$szukaj_punkt
    lat <- as.numeric(p$lat); lon <- as.numeric(p$lon)
    if (!w_polsce(lat, lon)) {
      showNotification("To miejsce leży poza obszarem danych ERA5 dla Polski.", type = "warning")
      return()
    }
    wybierz(lat, lon, if (nzchar(p$nazwa %||% "")) p$nazwa else NULL)
    leafletProxy("mapa") |> flyTo(lon, lat, zoom = 9)
  })

  # Nazwa klikniętego miejsca odesłana przez geokodowanie odwrotne
  observeEvent(input$nazwa_odwrotna, {
    n <- input$nazwa_odwrotna; w <- wybor()
    if (!is.null(w) && abs(as.numeric(n$lat) - w$lat) < 1e-6 && abs(as.numeric(n$lon) - w$lon) < 1e-6)
      nazwa_miejsca(n$nazwa)
  })

  dane_punktu <- reactive({
    req(wybor())
    wczytaj_dane_punktu(wybor())
  })

  # --- Panel "Wybrany punkt" -------------------------------------------------------
  output$turbina_svg <- renderUI({
    svg_turbina(input$in_height, turbina_info(input$in_turbine)$srednica)
  })

  output$info_punktu <- renderUI({
    w <- wybor()
    if (is.null(w)) {
      return(div(class = "punkt-pusty", p("Nie wybrano jeszcze punktu."),
                 p(class = "small", "Kliknij na mapie albo wpisz nazwę miejscowości lub adres w polu wyszukiwania.")))
    }
    d <- dane_punktu()
    wiersz <- function(k, v) tags$div(class = "dl-wiersz", tags$dt(k), tags$dd(v))
    tags$dl(class = "punkt-dane",
      if (!is.null(nazwa_miejsca())) wiersz("Miejsce", nazwa_miejsca()),
      wiersz("Współrzędne", sprintf("%s°N, %s°E", fmt(w$lat, 3), fmt(w$lon, 3))),
      wiersz("Interpolacja", w$metoda),
      wiersz("Najbliższy węzeł ERA5", paste(fmt(w$odleglosc_km, 1), "km")),
      wiersz("Wysokość terenu", paste(fmt(mean(d$geopotential)), "m n.p.m.")),
      wiersz("Średni wiatr 100 m (ERA5)", paste(fmt(mean(d$wind_speed_100m), 2), "m/s")),
      wiersz("Średnia temperatura", paste(fmt(mean(d$temp_celsius), 1), "°C")),
      wiersz("Szorstkość z₀ (ERA5)", paste(fmt(mean(d$surf_roughness), 3), "m"))
    )
  })

  output$lok_skrot <- renderUI({
    w <- wybor()
    if (is.null(w)) return(div(class = "lok-hint",
                               p(icon("hand-pointer"), " Kliknij punkt na mapie albo wyszukaj miejscowość lub adres."),
                               info(POMOC$lokalizacja)))
    div(class = "lok-wybrany",
        tags$span(class = "lok-nazwa", nazwa_miejsca() %||% "Wybrany punkt"),
        tags$span(class = "lok-wsp", sprintf("%s°N, %s°E", fmt(w$lat, 3), fmt(w$lon, 3))),
        tags$span(class = "lok-odl", w$metoda, info(POMOC$lokalizacja)))
  })

  # Domyślna wysokość piasty dla wybranej turbiny
  observeEvent(input$in_turbine, {
    updateSliderInput(session, "in_height", value = turbina_info(input$in_turbine)$h_typowa)
  }, ignoreInit = TRUE)

  # --- Obliczenia -----------------------------------------------------------------
  parametry <- reactive(list(
    wezel = wybor()$id, turbina = input$in_turbine, H = input$in_height,
    z0 = input$in_roughness, straty = input$in_losses, lod = input$in_winter
  ))

  observeEvent(input$btn_calc, {
    on.exit(session$sendCustomMessage("calc-done", list()))
    if (is.null(wybor())) {
      showNotification("Najpierw wybierz punkt na mapie.", type = "warning")
      return()
    }
    w <- oblicz_aep(dane_punktu(), input$in_turbine, input$in_height,
                    input$in_roughness, input$in_losses, input$in_winter)
    wynik(w)
    param_wyniku(parametry())
    ranking(ranking_turbin(dane_punktu(), input$in_height, input$in_roughness,
                           input$in_losses, input$in_winter))

    # Dane do symulatora pracy turbiny (odtwarzanie roku w przeglądarce)
    t <- w$parametry$turbina
    z0 <- if (identical(input$in_roughness, "era5")) mean(dane_punktu()$surf_roughness) else as.numeric(input$in_roughness)
    session$sendCustomMessage("symulator", list(
      v = round(w$godzinowe$v_hub, 2),
      p = round(w$godzinowe$P_netto_kw / 1000, 3),
      lod = as.integer(w$godzinowe$oblodzenie),
      pnom = t$moc_kw / 1000, v_start = t$v_start, v_stop = t$v_stop, v_nom = w$parametry$v_nom,
      H = w$parametry$H, z0 = z0, R = t$srednica / 2, v_sr = w$v_hub_sr,
      start = format(min(w$godzinowe$date), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
    ))
  })

  nieaktualne <- reactive(!is.null(wynik()) && !identical(parametry(), param_wyniku()))

  output$baner <- renderUI({
    if (!nieaktualne()) return(NULL)
    div(class = "baner", role = "status", icon("rotate"),
        tags$span("Zmieniono parametry. Kliknij „Oblicz uzysk”, aby odświeżyć wyniki."))
  })

  output$kpi <- renderUI(pasek_kpi(wynik()))
  observe(session$sendCustomMessage("stale", list(stan = nieaktualne())))

  wymagaj_wyniku <- function() {
    validate(need(!is.null(wynik()), "Wybierz punkt na mapie i kliknij „Oblicz uzysk”."))
    wynik()
  }

  output$przeplyw <- renderUI({
    w <- wynik()
    if (is.null(w)) return(pusty_stan())
    przeplyw_energii(w)
  })

  output$godziny <- renderUI({
    w <- wynik()
    if (is.null(w)) return(pusty_stan())
    pasek_godzin(w)
  })

  # --- Wykresy ----------------------------------------------------------------------
  output$plot_bilans     <- renderPlotly(wykres_bilans(wymagaj_wyniku(), pal()))
  output$plot_roza       <- renderPlotly(wykres_roza(wymagaj_wyniku(), pal()))
  output$plot_weibull    <- renderPlotly(wykres_weibull(wymagaj_wyniku(), pal()))
  output$plot_dobowy     <- renderPlotly(wykres_dobowy(wymagaj_wyniku(), pal()))
  output$plot_miesieczny <- renderPlotly(wykres_miesieczny(wymagaj_wyniku(), pal()))
  output$plot_heatmapa   <- renderPlotly(wykres_heatmapa(wymagaj_wyniku(), pal()))
  output$plot_krzywa     <- renderPlotly(wykres_krzywa(wymagaj_wyniku(), pal()))
  output$plot_pgt_dobowy <- renderPlotly(wykres_pgt_dobowy(wymagaj_wyniku(), pal()))
  output$plot_pgt_klasy  <- renderPlotly(wykres_pgt_klasy(wymagaj_wyniku(), pal()))
  output$weryfikacja <- renderUI({
    w <- wynik()
    if (is.null(w)) return(pusty_stan())
    v <- w$weryfikacja
    pole <- function(k, wart, opis = NULL) div(class = "param", tags$span(class = "param-k", k),
                                               tags$span(class = "param-v", wart), if (!is.null(opis)) tags$small(class = "text-muted", opis))
    div(
      p(class = "small text-muted mb-2",
        "Model (PGT + Golder + Businger-Dyer) przelicza wiatr ERA5 z 10 m na 100 m i porównuje wynik z wiatrem ERA5 na 100 m w każdej godzinie roku. ",
        "Dla porównania: profil neutralny (bez poprawki stabilności) oraz profil liczony z prędkości tarcia u* pobranej wprost z ERA5."),
      div(class = "parametry-siatka",
        pole("Błąd średni (model)", paste(fmt(v[["bias"]], 2), "m/s")),
        pole("RMSE (model)", paste(fmt(v[["rmse"]], 2), "m/s")),
        pole("Błąd średni (profil neutralny)", paste(fmt(v[["bias_neutr"]], 2), "m/s")),
        pole("RMSE (profil neutralny)", paste(fmt(v[["rmse_neutr"]], 2), "m/s")),
        if (is.finite(v[["bias_ustar"]])) pole("Błąd średni (u* z ERA5)", paste(fmt(v[["bias_ustar"]], 2), "m/s")),
        if (is.finite(v[["rmse_ustar"]])) pole("RMSE (u* z ERA5)", paste(fmt(v[["rmse_ustar"]], 2), "m/s")),
        pole("Korelacja r (model)", fmt(v[["r"]], 3))
      )
    )
  })
  output$plot_ranking    <- renderPlotly({
    validate(need(!is.null(ranking()), "Wybierz punkt na mapie i kliknij „Oblicz uzysk”."))
    wykres_ranking(ranking(), param_wyniku()$turbina, pal())
  })
  output$plot_profil     <- renderPlotly({
    w <- wymagaj_wyniku()
    wykres_profil(w, isolate(dane_punktu()), pal())
  })

  # --- Tabela statystyk ---------------------------------------------------------------
  output$tabela_statystyk <- renderDT({
    w <- wymagaj_wyniku()
    g <- w$godzinowe
    kol <- list(g$v10, g$v100, g$v_hub)
    wb <- lapply(kol, dopasuj_weibull)
    gust <- max(isolate(dane_punktu())$wind_gust_10m, na.rm = TRUE)
    wiersz <- function(f) vapply(kol, f, numeric(1))
    # macierz: wiersze = parametry, kolumny = wysokości (10 m, 100 m, piasta)
    m <- rbind(wiersz(mean), wiersz(median), wiersz(function(v) quantile(v, 0.9)),
               vapply(wb, `[[`, 0, "k"), vapply(wb, `[[`, 0, "c"), c(gust, NA, NA))
    tab <- data.frame(
      c("Średnia prędkość", "Mediana prędkości", "Percentyl 90%",
        "Parametr kształtu k", "Parametr skali c", "Maksymalny poryw (10 m)"),
      round(m, 2), c("m/s", "m/s", "m/s", "–", "m/s", "m/s")
    )
    names(tab) <- c("Parametr", "10 m (ERA5)", "100 m (ERA5)",
                    paste0(w$parametry$H, " m (piasta)"), "Jedn.")
    datatable(tab, rownames = FALSE, class = "tabela-statystyk", fillContainer = FALSE,
              options = list(dom = "t", ordering = FALSE, paging = FALSE,
                             columnDefs = list(list(className = "dt-right", targets = 1:3)),
                             language = list(emptyTable = "Brak danych"))) |>
      formatRound(columns = 2:4, digits = 2, mark = "\u00a0", dec.mark = ",")
  })

  # --- Parametry turbiny -------------------------------------------------------------
  output$parametry_turbiny <- renderUI({
    t <- turbina_info(input$in_turbine)
    pole <- function(k, v) div(class = "param", tags$span(class = "param-k", k), tags$span(class = "param-v", v))
    div(class = "parametry-siatka",
      pole("Model", t$nazwa),
      pole("Moc nominalna", paste(fmt(t$moc_kw), "kW")),
      pole("Średnica wirnika", paste(t$srednica, "m")),
      pole("Powierzchnia omiatana", paste(fmt(pi * t$srednica^2 / 4), "m²")),
      pole("Prędkość startowa", paste(fmt(t$v_start, 1), "m/s")),
      pole("Prędkość nominalna", paste(fmt(predkosc_nominalna(t$id), 1), "m/s")),
      pole("Prędkość wyłączenia", paste(fmt(t$v_stop, 1), "m/s")),
      pole("Prześwit łopat", paste(round(input$in_height - t$srednica / 2), "m")),
      div(class = "param param-szeroki", tags$span(class = "param-k", "Źródła"),
          div(class = "linki",
            link_zewn("Karta techniczna turbiny", t$karta_url, domena(t$karta_url)),
            link_zewn("Krzywa mocy w bazie OEDB (windpowerlib)", "https://github.com/wind-python/windpowerlib",
                      paste("typ", t$oedb_typ))))
    )
  })

  # --- Pobieranie -------------------------------------------------------------------
  csv_handler <- downloadHandler(
    filename = function() {
      w <- wybor()
      sprintf("era5_wind_aep_%s_%.2fN_%.2fE_%s.csv", input$in_turbine, w$lat, w$lon, Sys.Date())
    },
    content = function(file) {
      req(wynik())
      utils::write.csv(wynik()$godzinowe, file, row.names = FALSE)
    }
  )
  output$btn_csv  <- csv_handler
  output$btn_csv2 <- csv_handler

  # RAPORT PDF (kolejny etap): downloadHandler z rmarkdown::render() / quarto,
  # przekazujący wynik() jako parametr szablonu raportu.
}

shinyApp(ui, server)
