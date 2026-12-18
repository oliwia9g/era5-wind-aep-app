
# WYKRESY (plotly) - wspólny motyw + funkcje dla poszczególnych zakładek

motyw <- function(p, pal, ...) {
  os <- list(gridcolor = pal$grid, zerolinecolor = pal$grid, linecolor = pal$grid,
             tickfont = list(color = pal$muted, size = 12),
             title = list(font = list(color = pal$muted, size = 12)))
  domyslne <- list(
    paper_bgcolor = "rgba(0,0,0,0)", plot_bgcolor = "rgba(0,0,0,0)",
    font = list(family = "Inter, system-ui, sans-serif", color = pal$ink, size = 13),
    margin = list(l = 56, r = 16, t = 16, b = 48),
    xaxis = os, yaxis = os,
    hoverlabel = list(bgcolor = pal$surface, bordercolor = pal$grid,
                      font = list(family = "Inter, sans-serif", color = pal$ink)),
    legend = list(orientation = "h", x = 0, y = 1.1, font = list(color = pal$muted))
  )
  uzyt <- list(...)
  for (nm in intersect(names(uzyt), c("xaxis", "yaxis", "yaxis2"))) uzyt[[nm]] <- utils::modifyList(os, uzyt[[nm]])
  do.call(plotly::layout, c(list(p), utils::modifyList(domyslne, uzyt))) |>
    plotly::config(displaylogo = FALSE, locale = "pl",
                   modeBarButtonsToRemove = c("lasso2d", "select2d", "autoScale2d",
                                              "hoverClosestCartesian", "hoverCompareCartesian"))
}

# --- Przegląd: bilans energii (wodospad) --------------------------------------
wykres_bilans <- function(w, pal) {
  E <- w$energia
  etyk <- c("Produkcja brutto<br>(ρ = 1,225)", "Korekta gęstości", "Oblodzenie",
            "Straty systemowe", "AEP netto")
  wart <- c(E["brutto"], E["gestosc"] - E["brutto"], E["lod"] - E["gestosc"],
            E["netto"] - E["lod"], E["netto"])
  etyk_wart <- paste0(ifelse(seq_along(wart) %in% 2:4 & wart > 0, "+", ""), fmt(wart, 0), " MWh")
  etyk_wart[2:4][abs(wart[2:4]) < 0.5] <- "brak"
  plotly::plot_ly(
    type = "waterfall", x = factor(etyk, levels = etyk), y = unname(wart),
    measure = c("absolute", "relative", "relative", "relative", "total"),
    text = etyk_wart,
    textposition = "outside", cliponaxis = FALSE,
    textfont = list(color = pal$ink, size = 12),
    hovertemplate = "%{x}<br><b>%{y:,.0f} MWh</b><extra></extra>",
    connector = list(line = list(color = pal$grid, width = 1)),
    increasing = list(marker = list(color = pal$teal)),
    decreasing = list(marker = list(color = pal$strata)),
    totals = list(marker = list(color = pal$aep))
  ) |>
    motyw(pal, showlegend = FALSE, margin = list(l = 56, r = 16, t = 36, b = 56),
          xaxis = list(tickfont = list(color = pal$ink, size = 12)),
          yaxis = list(title = "MWh / rok", rangemode = "tozero", separatethousands = TRUE,
                       range = c(0, max(E) * 1.15)))
}

# --- Wiatr: róża wiatrów ---------------------------------------------------------
wykres_roza <- function(w, pal) {
  g <- w$godzinowe
  sektor <- floor(((g$kierunek + 11.25) %% 360) / 22.5) * 22.5
  przedz <- cut(g$v_hub, c(-Inf, 3, 6, 9, 12, Inf),
                labels = c("< 3 m/s", "3–6 m/s", "6–9 m/s", "9–12 m/s", "> 12 m/s"))
  tab <- as.data.frame(table(sektor = sektor, przedz = przedz))
  tab$sektor <- as.numeric(as.character(tab$sektor))
  tab$proc <- tab$Freq / nrow(g) * 100

  p <- plotly::plot_ly()
  for (i in seq_along(levels(przedz))) {
    s <- tab[tab$przedz == levels(przedz)[i], ]
    p <- p |> plotly::add_trace(
      type = "barpolar", r = s$proc, theta = s$sektor, name = levels(przedz)[i],
      marker = list(color = pal$wiatr[i], line = list(color = pal$surface, width = 1)),
      hovertemplate = paste0("%{theta}°<br>", levels(przedz)[i], ": <b>%{r:.1f}%</b> czasu<extra></extra>")
    )
  }
  p |> motyw(pal,
    margin = list(l = 32, r = 32, t = 40, b = 24),
    legend = list(orientation = "h", x = 0.5, xanchor = "center", y = -0.05, font = list(color = pal$muted)),
    polar = list(
      bgcolor = "rgba(0,0,0,0)",
      angularaxis = list(rotation = 90, direction = "clockwise", gridcolor = pal$grid, linecolor = pal$grid,
                         tickvals = seq(0, 315, 45),
                         ticktext = c("N", "NE", "E", "SE", "S", "SW", "W", "NW"),
                         tickfont = list(color = pal$ink, size = 12)),
      radialaxis = list(ticksuffix = "%", gridcolor = pal$grid, linecolor = "rgba(0,0,0,0)", angle = 112.5, tickangle = 112.5,
                        tickfont = list(color = pal$muted, size = 10))
    ))
}

# --- Wiatr: histogram + Weibull -------------------------------------------------
wykres_weibull <- function(w, pal) {
  v <- w$godzinowe$v_hub
  par <- dopasuj_weibull(v)
  xs <- seq(0, ceiling(max(v)), length.out = 200)
  plotly::plot_ly() |>
    plotly::add_histogram(
      x = v, histnorm = "probability density", xbins = list(start = 0, size = 1),
      name = "Rozkład empiryczny", marker = list(color = pal$teal, opacity = 0.55, line = list(color = pal$surface, width = 2)),
      hovertemplate = "%{x} m/s<br>gęstość: %{y:.3f}<extra></extra>"
    ) |>
    plotly::add_lines(
      x = xs, y = dweibull(xs, par["k"], par["c"]), name = "Dopasowany rozkład Weibulla",
      line = list(color = pal$ink, width = 2),
      hovertemplate = "%{x:.1f} m/s<br>f(v) = %{y:.3f}<extra></extra>"
    ) |>
    motyw(pal, bargap = 0,
          xaxis = list(title = paste0("Prędkość wiatru na wysokości ", w$parametry$H, " m [m/s]"),
                       gridcolor = pal$grid, tickfont = list(color = pal$muted)),
          yaxis = list(title = "Gęstość prawdopodobieństwa", gridcolor = pal$grid, tickfont = list(color = pal$muted)),
          annotations = list(list(
            x = 1, y = 1, xref = "paper", yref = "paper", xanchor = "right", yanchor = "top", showarrow = FALSE,
            align = "right", font = list(color = pal$ink, size = 13),
            text = paste0("k = ", fmt(par["k"], 2), "<br>c = ", fmt(par["c"], 2), " m/s")
          )))
}

# --- Energia: profil dobowy wg pór roku -------------------------------------------
wykres_dobowy <- function(w, pal) {
  g <- w$godzinowe
  g$sezon <- sezon_z_miesiaca(g$month)
  a <- stats::aggregate(P_netto_kw ~ sezon + hour, data = g, FUN = mean)
  p <- plotly::plot_ly()
  etykiety <- list()
  for (i in seq_along(SEZONY)) {
    s <- a[a$sezon == SEZONY[i], ]
    p <- p |> plotly::add_lines(
      x = s$hour, y = s$P_netto_kw / 1000, name = SEZONY[i],
      line = list(color = pal$sezony[i], width = 2, shape = "spline"),
      hovertemplate = paste0(SEZONY[i], " %{x}:00 UTC<br><b>%{y:.2f} MW</b><extra></extra>")
    )
    etykiety[[i]] <- list(x = 23, y = tail(s$P_netto_kw, 1) / 1000, text = SEZONY[i], xanchor = "left",
                          showarrow = FALSE, xshift = 6, font = list(color = pal$ink, size = 12))
  }
  p |> motyw(pal, hovermode = "x unified", annotations = etykiety,
             margin = list(l = 56, r = 64, t = 16, b = 48),
             xaxis = list(title = "Godzina (UTC)", dtick = 3, range = c(0, 23), gridcolor = pal$grid,
                          tickfont = list(color = pal$muted)),
             yaxis = list(title = "Średnia moc netto [MW]", rangemode = "tozero", gridcolor = pal$grid,
                          tickfont = list(color = pal$muted)))
}

# --- Energia: produkcja miesięczna i straty -----------------------------------------
wykres_miesieczny <- function(w, pal) {
  g <- w$godzinowe
  m <- stats::aggregate(cbind(P_rho_kw, P_netto_kw, lod = P_rho_kw * ifelse(oblodzenie, 1 - C_ICE, 0)) ~ month,
                        data = g, FUN = sum)
  m$straty <- m$P_rho_kw - m$lod - m$P_netto_kw
  x <- factor(MIESIACE[m$month], levels = MIESIACE)
  slupek <- function(p, y, nazwa, kolor) {
    plotly::add_bars(p, x = x, y = y / 1000, name = nazwa,
                     marker = list(color = kolor, line = list(color = pal$surface, width = 2)),
                     hovertemplate = paste0(nazwa, ": <b>%{y:,.0f} MWh</b><extra></extra>"))
  }
  plotly::plot_ly() |>
    slupek(m$P_netto_kw, "Produkcja netto", pal$aep) |>
    slupek(m$lod, "Utracone: oblodzenie", pal$lod) |>
    slupek(m$straty, "Utracone: straty systemowe", pal$straty) |>
    motyw(pal, barmode = "stack", bargap = 0.25, hovermode = "x unified",
          legend = list(orientation = "h", x = 0, y = 1.1, traceorder = "normal", font = list(color = pal$muted)),
          xaxis = list(title = "", gridcolor = "rgba(0,0,0,0)", tickfont = list(color = pal$muted)),
          yaxis = list(title = "MWh", gridcolor = pal$grid, tickfont = list(color = pal$muted)))
}

# --- Energia: mapa ciepła miesiąc x godzina -----------------------------------------
wykres_heatmapa <- function(w, pal) {
  g <- w$godzinowe
  a <- tapply(g$P_netto_kw / 1000, list(g$month, g$hour), mean)
  skala <- lapply(seq_along(pal$seq), function(i) list((i - 1) / (length(pal$seq) - 1), pal$seq[i]))
  plotly::plot_ly(
    x = 0:23, y = MIESIACE[as.integer(rownames(a))], z = a, type = "heatmap",
    colorscale = skala, xgap = 2, ygap = 2,
    colorbar = list(title = list(text = "MW", font = list(color = pal$muted)), thickness = 10,
                    outlinewidth = 0, tickfont = list(color = pal$muted)),
    hovertemplate = "%{y}, %{x}:00 UTC<br>średnio <b>%{z:.2f} MW</b><extra></extra>"
  ) |>
    motyw(pal, margin = list(l = 48, r = 16, t = 8, b = 44),
          xaxis = list(title = "Godzina (UTC)", dtick = 2, gridcolor = "rgba(0,0,0,0)", tickfont = list(color = pal$muted)),
          yaxis = list(title = "", autorange = "reversed", gridcolor = "rgba(0,0,0,0)", tickfont = list(color = pal$muted)))
}

# --- Turbina: krzywa mocy + liczba godzin w przedziałach ----------------------------
wykres_krzywa <- function(w, pal) {
  t <- w$parametry$turbina
  k <- krzywa_mocy(t$id)
  v <- w$godzinowe$v_hub
  h <- as.data.frame(table(cut(v, breaks = 0:31, right = FALSE, labels = 0:30 + 0.5)))
  h$v <- as.numeric(as.character(h$Var1))
  linie <- function(x) list(type = "line", x0 = x, x1 = x, y0 = 0, y1 = 1, xref = "x", yref = "paper",
                            layer = "below", line = list(color = pal$muted, width = 1, dash = "dot"))
  znaczniki <- c(t$v_start, w$parametry$v_nom, t$v_stop)
  nazwy <- c("start", "nominalna", "stop")

  gora <- plotly::plot_ly() |>
    plotly::add_lines(x = k$v, y = k$P, name = "Krzywa mocy", line = list(color = pal$aep, width = 2.5),
                      hovertemplate = "%{x} m/s<br><b>%{y:,.0f} kW</b><extra></extra>")
  dol <- plotly::plot_ly() |>
    plotly::add_bars(x = h$v, y = h$Freq, name = "Godziny w roku",
                     marker = list(color = pal$neutral, line = list(color = pal$surface, width = 1)),
                     hovertemplate = "%{x:.0f} m/s: <b>%{y} h</b><extra></extra>")
  plotly::subplot(gora, dol, nrows = 2, shareX = TRUE, heights = c(0.68, 0.32), titleY = TRUE, margin = 0.04) |>
    motyw(pal, showlegend = FALSE, bargap = 0,
          shapes = lapply(znaczniki, linie),
          annotations = lapply(seq_along(znaczniki), function(i) list(
            x = znaczniki[i], y = 1, yref = "paper", yanchor = "bottom", showarrow = FALSE,
            text = paste0("v ", nazwy[i], " ", fmt(znaczniki[i], 1)), font = list(color = pal$muted, size = 11))),
          margin = list(l = 64, r = 16, t = 28, b = 48),
          xaxis = list(title = "Prędkość wiatru na piaście [m/s]", range = c(0, 30), gridcolor = pal$grid,
                       tickfont = list(color = pal$muted)),
          yaxis = list(title = "Moc [kW]", gridcolor = pal$grid, tickfont = list(color = pal$muted)),
          yaxis2 = list(title = "Godziny", gridcolor = pal$grid, tickfont = list(color = pal$muted)))
}

# --- Turbina: profil pionowy wiatru --------------------------------------------------
wykres_profil <- function(w, dane, pal) {
  # Kontrola profilu: profil z ERA5 na 100 m (używany w obliczeniach AEP) oraz ten sam
  # model profilu poprowadzony od prędkości ERA5 na 10 m. Zbieżność obu krzywych z punktem
  # ERA5 na drugiej wysokości pokazuje, jak dobrze model odtwarza pionowy profil wiatru.
  H <- w$parametry$H
  wys <- seq(10, 200, by = 5)
  pp <- parametry_profilu(dane, w$parametry$z0)
  F10 <- czlon_profilu(10, pp$z0, pp$odwL)
  v_z100 <- vapply(wys, function(z) mean(predkosc_na_wysokosci(dane, z, pp = pp)), numeric(1))
  v_z10  <- vapply(wys, function(z) mean(dane$wind_speed_10m * czlon_profilu(z, pp$z0, pp$odwL) / F10), numeric(1))
  plotly::plot_ly() |>
    plotly::add_lines(x = v_z100, y = wys, name = "Profil z ERA5 100 m (obliczenia AEP)",
                      line = list(color = pal$teal, width = 2.5),
                      hovertemplate = "%{y} m: <b>%{x:.2f} m/s</b><extra>z 100 m</extra>") |>
    plotly::add_lines(x = v_z10, y = wys, name = "Profil z ERA5 10 m (kontrola)",
                      line = list(color = pal$amber, width = 2, dash = "dash"),
                      hovertemplate = "%{y} m: <b>%{x:.2f} m/s</b><extra>z 10 m</extra>") |>
    plotly::add_markers(x = c(mean(dane$wind_speed_10m), mean(dane$wind_speed_100m)), y = c(10, 100),
                        name = "ERA5 (10 m, 100 m)",
                        marker = list(color = pal$surface, size = 10, line = list(color = pal$ink, width = 2)),
                        hovertemplate = "ERA5 %{y} m: <b>%{x:.2f} m/s</b><extra></extra>") |>
    plotly::add_markers(x = w$v_hub_sr, y = H, name = "Wysokość piasty",
                        marker = list(color = pal$ink, symbol = "diamond", size = 11,
                                      line = list(color = pal$surface, width = 2)),
                        hovertemplate = "piasta %{y} m: <b>%{x:.2f} m/s</b><extra></extra>") |>
    motyw(pal, legend = list(orientation = "h", x = 0, y = 1.22, font = list(color = pal$muted)),
          margin = list(l = 56, r = 16, t = 72, b = 48),
          xaxis = list(title = "Średnia prędkość [m/s]", rangemode = "tozero", gridcolor = pal$grid,
                       tickfont = list(color = pal$muted)),
          yaxis = list(title = "Wysokość [m]", range = c(0, 205), gridcolor = pal$grid,
                       tickfont = list(color = pal$muted)))
}

# --- Turbina: ranking turbin w wybranym punkcie --------------------------------------
wykres_ranking <- function(r, wybrana, pal) {
  r <- r[order(r$aep), ]
  y <- factor(r$nazwa, levels = r$nazwa)
  kolory <- ifelse(r$id == wybrana, pal$amber, pal$neutral)
  plotly::plot_ly(
    y = y, x = r$aep, type = "bar", orientation = "h",
    marker = list(color = kolory, line = list(color = pal$surface, width = 2)),
    text = paste0(fmt(r$aep), " MWh  •  CF ", fmt(r$cf, 1), "%"),
    textposition = "inside", insidetextanchor = "start",
    textfont = list(color = ifelse(r$id == wybrana, pal$akcent_tekst, pal$ink), size = 13),
    customdata = paste0(fmt(r$moc_kw / 1000, 2), " MW"),
    hovertemplate = "%{y} (%{customdata})<br><b>%{x:,.0f} MWh/rok</b><extra></extra>"
  ) |>
    motyw(pal, showlegend = FALSE, bargap = 0.28, margin = list(l = 170, r = 16, t = 8, b = 44),
          xaxis = list(title = "AEP netto [MWh/rok]", rangemode = "tozero", separatethousands = TRUE),
          yaxis = list(title = "", gridcolor = "rgba(0,0,0,0)", tickfont = list(color = pal$ink, size = 13)))
}


# --- Wiatr: stabilność atmosfery (klasy PGT) -------------------------------------------
KOLORY_PGT <- c(A = "#E0533D", "A-B" = "#E8794A", B = "#F0A73A", "B-C" = "#F2C25A", C = "#E9D27A",
                "C-D" = "#CFCBB0", D = "#9BA3AE", E = "#8FB8DE", F = "#4F8FCB", G = "#2F5FA8")
grupa_pgt <- function(k) factor(ifelse(k %in% c("E", "F", "G"), "Stała (E-G)",
                               ifelse(k == "D", "Obojętna (D)", "Chwiejna (A-C)")),
                               levels = c("Chwiejna (A-C)", "Obojętna (D)", "Stała (E-G)"))

wykres_pgt_dobowy <- function(w, pal) {
  g <- w$godzinowe
  tab <- prop.table(table(g$hour, grupa_pgt(g$klasa_pgt)), 1) * 100
  kol <- c(KOLORY_PGT[["B"]], pal$neutral, KOLORY_PGT[["F"]])
  p <- plotly::plot_ly()
  for (i in seq_len(ncol(tab))) {
    p <- p |> plotly::add_bars(x = as.integer(rownames(tab)), y = tab[, i], name = colnames(tab)[i],
      marker = list(color = kol[i], line = list(color = pal$surface, width = 1)),
      hovertemplate = paste0(colnames(tab)[i], ": <b>%{y:.0f}%</b><extra>%{x}:00 UTC</extra>"))
  }
  p |> motyw(pal, barmode = "stack", bargap = 0.08, hovermode = "x unified",
             legend = list(orientation = "h", x = 0, y = 1.12, traceorder = "normal", font = list(color = pal$muted)),
             xaxis = list(title = "Godzina (UTC)", dtick = 3),
             yaxis = list(title = "Udział godzin [%]", range = c(0, 100)))
}

wykres_pgt_klasy <- function(w, pal) {
  # trzy grupy jak na wykresie dobowym: klasy pośrednie (A-B, B-C, C-D) należą do grupy chwiejnej
  g <- grupa_pgt(w$godzinowe$klasa_pgt)
  proc <- as.numeric(prop.table(table(g))) * 100
  kol <- c(KOLORY_PGT[["B"]], pal$neutral, KOLORY_PGT[["F"]])
  opis <- c("klasy A-C (z pośrednimi)", "klasa D", "klasy E-G")
  plotly::plot_ly(x = levels(g), y = proc, type = "bar",
    marker = list(color = kol, line = list(color = pal$surface, width = 1)),
    text = paste0(fmt(proc, 0), "%"), textposition = "outside", cliponaxis = FALSE,
    textfont = list(color = pal$muted, size = 12), customdata = opis,
    hovertemplate = "%{x}<br>%{customdata}: <b>%{y:.1f}%</b> godzin<extra></extra>") |>
    motyw(pal, showlegend = FALSE, bargap = 0.35, margin = list(l = 44, r = 8, t = 24, b = 40),
          xaxis = list(title = "", type = "category", gridcolor = "rgba(0,0,0,0)",
                       categoryorder = "array", categoryarray = levels(g)),
          yaxis = list(title = "% godzin", rangemode = "tozero"))
}
