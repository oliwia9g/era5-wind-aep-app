// ERA5 Wind AEP: interakcje i animacje po stronie przeglądarki
//   1. ekran startowy
//   2. WiatrMapa  - animowany przepływ wiatru nad mapą (atlas miesięczny ERA5)
//   3. SymTurbina    - symulator pracy turbiny (odtwarzanie roku godzina po godzinie)
//   4. drobne: przycisk "Oblicz", liczniki KPI, wyniki nieaktualne
// Dane liczy R (serwer Shiny); JS tylko je pokazuje i animuje.

(function () {
  "use strict";
  const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const isDark = () => document.documentElement.getAttribute("data-bs-theme") !== "light";
  const MIES = ["sty", "lut", "mar", "kwi", "maj", "cze", "lip", "sie", "wrz", "paź", "lis", "gru"];
  const fmtPL = (x, d) => x.toLocaleString("pl-PL", { minimumFractionDigits: d, maximumFractionDigits: d });


  // 1. Ekran startowy
  // Ekran nie znika sam: po wczytaniu danych pojawia się przycisk wejścia.
  
  let splashGotowy = false;
  function ukryjSplash() {
    const s = document.getElementById("splash");
    if (!s || s.classList.contains("is-hidden") || !splashGotowy) return;
    s.classList.add("is-hidden");
    setTimeout(() => s.remove(), 800);
  }
  function splashGotowe() {
    if (splashGotowy) return;
    splashGotowy = true;
    const b = document.getElementById("splash-wejdz");
    if (b) { b.disabled = false; b.classList.add("is-ready"); b.focus({ preventScroll: true }); }
  }
  $(document).on("shiny:idle", () => setTimeout(splashGotowe, 300));
  setTimeout(splashGotowe, 15000);   // awaryjnie, gdyby serwer długo liczył
  $(document).on("click", "#splash-wejdz", ukryjSplash);
  document.addEventListener("keydown", e => {
    if (e.key === "Escape" && document.getElementById("splash")) ukryjSplash();
  });


  // 2. Przepływ wiatru nad Polską

  const WiatrMapa = (function () {
    let map = null, canvas = null, ctx = null, dpr = 1;
    let poleCanvas = null, poleCtx = null, offCanvas = null, offCtx = null, ostatniMotyw = null;
    // Kontur Polski (Natural Earth): przycina pole i smugi dokładnie do granicy
    let kontur = null, sciezka = null;
    fetch("granice/polska.geojson").then(r => r.json()).then(j => {
      kontur = j.features[0].geometry.coordinates;
      zbudujSciezke(); rysujPole();
    }).catch(() => {});
    function zbudujSciezke() {
      if (!kontur || !map) return;
      const p = new Path2D();
      for (const ring of kontur) {
        ring.forEach((pt, i) => {
          const c = map.latLngToContainerPoint([pt[1], pt[0]]);
          if (i === 0) p.moveTo(c.x, c.y); else p.lineTo(c.x, c.y);
        });
        p.closePath();
      }
      sciezka = p;
    }
    const wPolsce = (x, y) => !sciezka || offCtx.isPointInPath(sciezka, x, y, "evenodd");
    let atlas = null, grid = null, A = null, B = null, t = 1;
    let miesiac = 0, gra = !reduce, wlaczona = true, widoczna = true;
    let czasZmiany = 0, czastki = [], zoomuje = false;
    const OKRES = 2800;   // ms na miesiąc przy odtwarzaniu
    // Białe smugi nad kolorowym polem prędkości (jak w Windy / Ventusky)
    const KRYCIE = [0.45, 0.55, 0.65, 0.75, 0.85, 0.95];
    const GRUBOSC = [1.0, 1.1, 1.25, 1.4, 1.55, 1.7];
    // Skala barw prędkości [m/s]: błękit (słabo) -> czerwień (silnie)
    const SKALA = [[3, [59, 75, 168]], [4.5, [47, 127, 193]], [6, [36, 168, 180]], [7.5, [77, 187, 122]],
                   [9, [184, 201, 74]], [10.5, [240, 167, 58]], [12, [224, 83, 61]]];
    const LUT = (function () {
      const lut = new Uint8ClampedArray(256 * 3);
      for (let k = 0; k < 256; k++) {
        const v = 2 + k / 255 * 11;
        let i = 0; while (i < SKALA.length - 2 && v > SKALA[i + 1][0]) i++;
        const a = SKALA[i], b = SKALA[i + 1];
        const t = Math.max(0, Math.min(1, (v - a[0]) / (b[0] - a[0])));
        for (let c = 0; c < 3; c++) lut[k * 3 + c] = a[1][c] + (b[1][c] - a[1][c]) * t;
      }
      return lut;
    })();

    function zbudujSiatke(a) {
      const lats = [...new Set(a.lat)].sort((x, y) => x - y);
      const lons = [...new Set(a.lon)].sort((x, y) => x - y);
      const krok = 0.25, lat0 = lats[0], lon0 = lons[0];
      const nlat = Math.round((lats[lats.length - 1] - lat0) / krok) + 1;
      const nlon = Math.round((lons[lons.length - 1] - lon0) / krok) + 1;
      const idx = new Int32Array(nlat * nlon).fill(-1);
      a.lat.forEach((la, k) => {
        idx[Math.round((la - lat0) / krok) * nlon + Math.round((a.lon[k] - lon0) / krok)] = k;
      });
      return { lat0, lon0, krok, nlat, nlon, idx,
               bbox: [lats[0], lats[lats.length - 1], lons[0], lons[lons.length - 1]] };
    }
    const pole = m => ({ u: atlas.u[m], v: atlas.v[m], s: atlas.s[m] });

    // Interpolacja dwuliniowa pola (u, v, s) między węzłami ERA5 i miesiącami
    const wynik = [0, 0, 0, 0];
    function probka(la, lo) {
      const g = grid;
      const fi = (la - g.lat0) / g.krok, fj = (lo - g.lon0) / g.krok;
      const i = Math.floor(fi), j = Math.floor(fj);
      if (i < 0 || j < 0 || i >= g.nlat - 1 || j >= g.nlon - 1) return null;
      const di = fi - i, dj = fj - j;
      let u = 0, v = 0, s = 0, w = 0;
      const dodaj = (k, ww) => {
        if (k < 0 || ww <= 0) return;
        u += ww * (A.u[k] + (B.u[k] - A.u[k]) * t);
        v += ww * (A.v[k] + (B.v[k] - A.v[k]) * t);
        s += ww * (A.s[k] + (B.s[k] - A.s[k]) * t);
        w += ww;
      };
      dodaj(g.idx[i * g.nlon + j], (1 - di) * (1 - dj));
      dodaj(g.idx[(i + 1) * g.nlon + j], di * (1 - dj));
      dodaj(g.idx[i * g.nlon + j + 1], (1 - di) * dj);
      dodaj(g.idx[(i + 1) * g.nlon + j + 1], di * dj);
      if (w < (kontur ? 0.02 : 0.3)) return null;    // poza zasięgiem węzłów
      wynik[0] = u / w; wynik[1] = v / w; wynik[2] = s / w; wynik[3] = w;
      return wynik;
    }

    function obszar() {
      const b = map.getBounds(), g = grid.bbox;
      return [Math.max(b.getSouth(), g[0]), Math.min(b.getNorth(), g[1]),
              Math.max(b.getWest(), g[2]), Math.min(b.getEast(), g[3])];
    }
    function odrodz(p, obs) {
      for (let k = 0; k < 25; k++) {
        p.la = obs[0] + Math.random() * (obs[1] - obs[0]);
        p.lo = obs[2] + Math.random() * (obs[3] - obs[2]);
        if (probka(p.la, p.lo)) {
          const c = map.latLngToContainerPoint([p.la, p.lo]);
          if (wPolsce(c.x, c.y)) break;
        }
      }
      p.wiek = 0; p.max = 50 + Math.random() * 90;
    }
    function przygotujCzastki() {
      if (!map || !grid) return;
      const obs = obszar();
      const frac = Math.max(0.15, ((obs[1] - obs[0]) * (obs[3] - obs[2])) / 60);
      const n = Math.round(Math.min(2000, 2000 * Math.min(1, frac)) * (window.innerWidth < 700 ? 0.5 : 1));
      czastki = Array.from({ length: n }, () => { const p = {}; odrodz(p, obs); p.wiek = Math.random() * p.max; return p; });
    }

    function reset() {
      if (!map || !canvas) return;
      const r = map.getSize();
      dpr = window.devicePixelRatio || 1;
      [canvas, poleCanvas].forEach(c => {
        c.width = r.x * dpr; c.height = r.y * dpr;
        c.style.width = r.x + "px"; c.style.height = r.y + "px";
        L.DomUtil.setPosition(c, map.containerPointToLayerPoint([0, 0]));
      });
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, r.x, r.y);
      zbudujSciezke();
      rysujPole();
      if (reduce) rysujStatycznie();
    }

    // Kolorowe pole średniej prędkości wiatru (rastrowane co 4 px i wygładzane)
    function rysujPole() {
      if (!map || !grid || !poleCtx || !A) return;
      const r = map.getSize(), K = 4;
      if (!r.x || !r.y) return;
      const w = Math.ceil(r.x / K), h = Math.ceil(r.y / K);
      if (offCanvas.width !== w || offCanvas.height !== h) { offCanvas.width = w; offCanvas.height = h; }
      const img = offCtx.createImageData(w, h), px = img.data;
      const krycie = isDark() ? 0.78 : 0.72;
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const ll = map.containerPointToLatLng([x * K + K / 2, y * K + K / 2]);
          const f = probka(ll.lat, ll.lng);
          if (!f) continue;
          const k = Math.max(0, Math.min(255, Math.round((f[2] - 2) / 11 * 255))) * 3;
          const o = (y * w + x) * 4;
          px[o] = LUT[k]; px[o + 1] = LUT[k + 1]; px[o + 2] = LUT[k + 2];
          px[o + 3] = 255 * krycie * (kontur ? 1 : Math.min(1, (f[3] - 0.3) / 0.45));
        }
      }
      offCtx.putImageData(img, 0, 0);
      poleCtx.setTransform(1, 0, 0, 1, 0, 0);
      poleCtx.clearRect(0, 0, poleCanvas.width, poleCanvas.height);
      poleCtx.imageSmoothingEnabled = true; poleCtx.imageSmoothingQuality = "high";
      if (sciezka) {
        poleCtx.save();
        poleCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
        poleCtx.clip(sciezka, "evenodd");
        poleCtx.drawImage(offCanvas, 0, 0, w * K, h * K);
        poleCtx.restore();
      } else {
        poleCtx.drawImage(offCanvas, 0, 0, w * K * dpr, h * K * dpr);
      }
      ostatniMotyw = isDark();
    }

    function krokCzastki(p, zoomK) {
      const f = probka(p.la, p.lo);
      if (!f || p.wiek++ > p.max) return null;
      const dl = Math.hypot(f[0], f[1]) || 1;
      const k = 0.0024 * f[2] * zoomK;
      const la1 = p.la + k * f[1] / dl;
      const lo1 = p.lo + k * f[0] / dl / Math.cos(p.la * Math.PI / 180);
      const p0 = map.latLngToContainerPoint([p.la, p.lo]);
      const p1 = map.latLngToContainerPoint([la1, lo1]);
      p.la = la1; p.lo = lo1;
      return [p0.x, p0.y, p1.x, p1.y, Math.max(0, Math.min(5, Math.floor((f[2] - 3.5) / 1.4)))];
    }

    function rysujSegmenty(segs) {
      const rgb = "255,255,255";
      ctx.save();
      if (sciezka) ctx.clip(sciezka, "evenodd");
      ctx.lineCap = "round";
      for (let b = 0; b < 6; b++) {
        if (!segs[b].length) continue;
        ctx.beginPath();
        for (const s of segs[b]) { ctx.moveTo(s[0], s[1]); ctx.lineTo(s[2], s[3]); }
        ctx.lineWidth = GRUBOSC[b];
        ctx.strokeStyle = "rgba(" + rgb + "," + KRYCIE[b] + ")";
        ctx.stroke();
      }
      ctx.restore();
    }

    function klatka(ts) {
      requestAnimationFrame(klatka);
      if (!map || !grid || !wlaczona || !widoczna || zoomuje || reduce || document.hidden) return;
      if (gra && ts - czasZmiany > OKRES) ustawMiesiac((miesiac + 1) % 12, ts);
      if (t < 1) { t = Math.min(1, t + 0.02); if (Math.round(t * 50) % 3 === 0 || t === 1) rysujPole(); }
      if (ostatniMotyw !== isDark()) rysujPole();
      const r = map.getSize();
      ctx.globalCompositeOperation = "destination-in";
      ctx.fillStyle = "rgba(0,0,0,0.94)";
      ctx.fillRect(0, 0, r.x, r.y);
      ctx.globalCompositeOperation = "source-over";
      const zoomK = Math.pow(2, 6 - map.getZoom());
      const obs = obszar(), segs = [[], [], [], [], [], []];
      for (const p of czastki) {
        const s = krokCzastki(p, zoomK);
        if (!s) { odrodz(p, obs); continue; }
        segs[s[4]].push(s);
      }
      rysujSegmenty(segs);
    }

    // Wersja bez ruchu (prefers-reduced-motion): krótkie smugi, rysowane raz
    function rysujStatycznie() {
      if (!map || !grid || !ctx) return;
      const r = map.getSize(); ctx.clearRect(0, 0, r.x, r.y);
      if (!wlaczona) return;
      t = 1;
      const zoomK = Math.pow(2, 6 - map.getZoom()), obs = obszar();
      const segs = [[], [], [], [], [], []];
      czastki.slice(0, 900).forEach(p => {
        odrodz(p, obs);
        for (let k = 0; k < 14; k++) { const s = krokCzastki(p, zoomK); if (!s) break; segs[s[4]].push(s); }
      });
      rysujSegmenty(segs);
    }

    function ustawMiesiac(m, ts) {
      if (!atlas) return;
      A = (t < 1 && A && B) ? B : pole(miesiac);
      B = pole(m); t = reduce ? 1 : 0;
      miesiac = m; czasZmiany = ts || performance.now();
      document.querySelectorAll(".wiatr-mies").forEach(b =>
        b.classList.toggle("is-active", +b.dataset.m === m + 1));
      rysujPole();
      if (reduce) rysujStatycznie();
    }

    function ustawGre(stan) {
      gra = stan;
      const b = document.getElementById("wiatr-play");
      if (b) {
        b.classList.toggle("is-playing", gra);
        b.setAttribute("aria-label", gra ? "Zatrzymaj odtwarzanie miesięcy" : "Odtwarzaj kolejne miesiące");
      }
      czasZmiany = performance.now();
    }

    function podlacz(m) {
      map = m;
      if (!map.getPane("wiatrPane")) {
        const pane = map.createPane("wiatrPane");
        pane.style.zIndex = 390; pane.style.pointerEvents = "none";
      }
      poleCanvas = L.DomUtil.create("canvas", "wiatr-canvas wiatr-pole", map.getPane("wiatrPane"));
      poleCtx = poleCanvas.getContext("2d");
      offCanvas = document.createElement("canvas"); offCtx = offCanvas.getContext("2d");
      canvas = L.DomUtil.create("canvas", "wiatr-canvas", map.getPane("wiatrPane"));
      ctx = canvas.getContext("2d");
      map.on("movestart", () => { if (ctx) { const r = map.getSize(); ctx.clearRect(0, 0, r.x, r.y); } });
      map.on("move resize", reset);
      map.on("zoomstart", () => { zoomuje = true; canvas.style.opacity = 0; poleCanvas.style.opacity = 0; });
      map.on("zoomend", () => { zoomuje = false; reset(); przygotujCzastki(); canvas.style.opacity = 1; poleCanvas.style.opacity = 1; });
      map.on("moveend", () => { przygotujCzastki(); if (reduce) rysujStatycznie(); });
      if ("IntersectionObserver" in window) {
        new IntersectionObserver(e => { widoczna = e[0].isIntersecting; }).observe(map.getContainer());
      }
      reset();
      if (atlas) start();
    }

    function ustawAtlas(a) {
      atlas = a; grid = zbudujSiatke(a); A = pole(0); B = A; t = 1;
      if (map) start();
    }
    function start() {
      A = pole(0); B = A; t = 1;
      ustawMiesiac(0);
      przygotujCzastki();
      ustawGre(gra);
      if (reduce) rysujStatycznie();
    }

    // Sterowanie z osi czasu
    $(document).on("click", ".wiatr-mies", function () { ustawGre(false); ustawMiesiac(+this.dataset.m - 1); });
    $(document).on("click", "#wiatr-play", () => ustawGre(!gra));
    $(document).on("click", "#wiatr-toggle", function () {
      wlaczona = !wlaczona;
      this.classList.toggle("is-on", wlaczona);
      this.setAttribute("aria-pressed", wlaczona);
      if (canvas) { canvas.style.display = wlaczona ? "" : "none"; poleCanvas.style.display = wlaczona ? "" : "none"; }
      document.getElementById("wiatr-legenda")?.classList.toggle("is-hidden", !wlaczona);
      if (wlaczona) reset();
    });
    requestAnimationFrame(klatka);

    return { podlacz, ustawAtlas };
  })();
  window.WiatrMapa = WiatrMapa;

  // 3. Symulator pracy turbiny

  const SymTurbina = (function () {
    const LAMBDA = 7;                         // szybkobieżność wirnika
    let d = null, n = 0, suma = null, start = null;
    let godz = 0, gra = false, tempo = 168, tryb = "srednia";
    let kat = 0, omega = 0, ostatni = null, ostatniIndeks = -1;
    let svg = null, rotor = null, smugi = [], przes = [];
    // domyślne wartości dla smug przed pierwszym obliczeniem (wiatr "w tle")
    const domyslne = { v: 6, z0: 0.1, H: 120 };
    const $id = id => document.getElementById(id);

    function elementy() {
      if (rotor && rotor.isConnected) return;
      svg = document.querySelector("#turbina_svg svg");
      rotor = svg ? svg.querySelector(".rotor") : null;
      smugi = svg ? Array.from(svg.querySelectorAll(".ts-smuga")) : [];
      przes = smugi.map(() => Math.random() * 60);
    }

    function stan(v, lod) {
      if (!d) return ["brak", "Oblicz uzysk, aby uruchomić symulację"];
      if (v > d.v_stop) return ["stop", "Wyłączenie: zbyt silny wiatr"];
      if (v < d.v_start) return ["postoj", "Postój: za słaby wiatr"];
      const s = v >= d.v_nom ? ["nominal", "Moc nominalna"] : ["praca", "Praca częściowa"];
      return lod ? ["lod", s[1] + ", oblodzenie łopat"] : s;
    }

    // Rzeczywista prędkość kątowa wirnika [rad/s] dla danego wiatru
    function omegaDla(v) {
      if (!d) return 0;
      const R = d.R, wmax = LAMBDA * d.v_nom / R;
      if (v > d.v_stop) return 0;                              // łopaty w chorągiewce
      if (v < d.v_start) return 0.12 * LAMBDA * v / R;         // powolne obracanie na luzie
      return Math.min(wmax, LAMBDA * v / R);
    }

    function dataGodziny(i) {
      const dt = new Date(start.getTime() + i * 3600e3);
      return dt.getUTCDate() + " " + MIES[dt.getUTCMonth()] + " " + dt.getUTCFullYear() + ", " +
        String(dt.getUTCHours()).padStart(2, "0") + ":00 UTC";
    }

    function odswiezOdczyty(force) {
      if (!d) return;
      const i = Math.min(n - 1, Math.floor(godz));
      if (i === ostatniIndeks && !force) return;
      ostatniIndeks = i;
      let v, p, lod;
      if (tryb === "srednia") { v = d.v_sr; p = suma[n] / n; lod = 0; }
      else { v = d.v[i]; p = d.p[i]; lod = d.lod[i]; }
      $id("sym-v").textContent = fmtPL(v, 1);
      $id("sym-p").textContent = fmtPL(p, 2);
      $id("sym-p-pasek").style.width = Math.min(100, p / d.pnom * 100) + "%";
      const st = $id("sym-status");
      if (tryb === "srednia") {
        st.dataset.stan = "srednia";
        st.textContent = "Średnia z całego roku";
      } else {
        const s = stan(v, lod); st.dataset.stan = s[0]; st.textContent = s[1];
      }
      $id("sym-data").textContent = tryb === "srednia" ? "Rok 2025, wartości średnie" : dataGodziny(i);
      $id("sym-e").textContent = fmtPL(tryb === "srednia" ? suma[n] : suma[i + 1], 0);
      const suw = $id("sym-suwak"); if (document.activeElement !== suw) suw.value = i;
      const clip = $id("sym-clip-rect"); if (clip) clip.setAttribute("width", (i / 24).toFixed(1));
      if (svg) svg.classList.toggle("is-ice", tryb !== "srednia" && lod === 1);
    }

    function klatka(ts) {
      requestAnimationFrame(klatka);
      const dt = ostatni ? Math.min(0.1, (ts - ostatni) / 1000) : 0; ostatni = ts;
      if (document.hidden) return;
      elementy();
      if (gra && d) {
        godz += tempo * dt;
        if (godz >= n - 1) { godz = n - 1; ustawGre(false); }
        odswiezOdczyty();
      }
      const i = Math.min(n - 1, Math.floor(godz));
      const v = d ? (tryb === "srednia" ? d.v_sr : d.v[i]) : domyslne.v;
      const ruch = !reduce || gra;
      // wirnik: łagodne dochodzenie do docelowej prędkości
      const cel = d && ruch ? omegaDla(v) : 0;
      omega += (cel - omega) * Math.min(1, dt * 2.5);
      kat = (kat + omega * dt * 180 / Math.PI) % 360;
      if (rotor) rotor.setAttribute("transform", "rotate(" + kat.toFixed(2) + ")");
      // smugi wiatru: prędkość z profilu logarytmicznego u(z)/u(H)
      if (smugi.length && ruch) {
        const z0 = d ? d.z0 : domyslne.z0, H = d ? d.H : domyslne.H;
        const mian = Math.log(H / z0);
        smugi.forEach((el, k) => {
          const z = +el.dataset.z;
          const wsp = Math.max(0.05, Math.log(z / z0) / mian);
          przes[k] -= wsp * v * 9 * dt;
          el.style.strokeDashoffset = przes[k].toFixed(1);
        });
      }
    }

    function ustawGre(s) {
      if (!d) return;
      gra = s;
      if (gra) {
        if (tryb === "srednia" || godz >= n - 1) godz = 0;
        tryb = "godzinowy";
      }
      const b = $id("sym-play");
      b.classList.toggle("is-playing", gra);
      b.setAttribute("aria-label", gra ? "Pauza" : "Odtwórz rok");
      odswiezOdczyty(true);
    }

    function wykresDzienny() {
      // dzienna produkcja energii jako tło suwaka (365 słupków)
      const dni = Math.floor(n / 24), e = new Float64Array(dni);
      for (let k = 0; k < dni * 24; k++) e[Math.floor(k / 24)] += d.p[k];
      const mx = Math.max(...e) || 1;
      let sciezka = "M0,36";
      for (let k = 0; k < dni; k++) sciezka += " L" + k + "," + (36 - e[k] / mx * 32).toFixed(1) + " L" + (k + 1) + "," + (36 - e[k] / mx * 32).toFixed(1);
      sciezka += " L" + dni + ",36 Z";
      $id("sym-spark").innerHTML =
        '<defs><clipPath id="sym-clip"><rect id="sym-clip-rect" x="0" y="0" width="0" height="36"/></clipPath></defs>' +
        '<path class="spark-tlo" d="' + sciezka + '"/>' +
        '<path class="spark-postep" d="' + sciezka + '" clip-path="url(#sym-clip)"/>';
    }

    function ustawDane(m) {
      d = m; n = d.v.length; start = new Date(d.start);
      suma = new Float64Array(n + 1);
      for (let k = 0; k < n; k++) suma[k + 1] = suma[k] + d.p[k];
      godz = 0; tryb = "srednia"; gra = false; ostatniIndeks = -1;
      ["sym-play", "sym-suwak"].forEach(id => $id(id).removeAttribute("disabled"));
      $id("sym-suwak").max = n - 1;
      $id("sym").classList.add("is-ready");
      wykresDzienny();
      ustawGre(false);
    }

    $(document).on("click", "#sym-play", () => ustawGre(!gra));
    $(document).on("input", "#sym-suwak", function () {
      if (!d) return;
      tryb = "godzinowy"; godz = +this.value; odswiezOdczyty(true);
    });
    $(document).on("click", ".sym-tempo-btn", function () {
      tempo = +this.dataset.tempo;
      document.querySelectorAll(".sym-tempo-btn").forEach(b => b.classList.toggle("is-active", b === this));
    });
    requestAnimationFrame(klatka);
    return { ustawDane };
  })();


  // 3b. Wyszukiwarka miejsc (Nominatim / OpenStreetMap)
  //     Zasady Nominatim: maks. 1 zapytanie na sekundę, brak autouzupełniania,
  //     dlatego wyszukiwanie startuje dopiero po zatwierdzeniu.

  const Szukaj = (function () {
    const NOMINATIM = "https://nominatim.openstreetmap.org/";
    const WZOR_WSP = /^\s*(-?\d{1,2}(?:[.,]\d+)?)\s*[,;\s]\s*(-?\d{1,3}(?:[.,]\d+)?)\s*$/;
    let ostatnie = 0;
    const $id = id => document.getElementById(id);
    const esc = t => String(t).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
    async function odczekaj() {
      const d = Date.now() - ostatnie;
      if (d < 1100) await new Promise(r => setTimeout(r, 1100 - d));
      ostatnie = Date.now();
    }
    function wyslij(lat, lon, nazwa) {
      Shiny.setInputValue("szukaj_punkt", { lat: lat, lon: lon, nazwa: nazwa || "", t: Date.now() });
      schowaj();
    }
    function schowaj() { const w = $id("szukaj-wyniki"); if (w) { w.hidden = true; w.innerHTML = ""; } }
    function pokaz(html) { const w = $id("szukaj-wyniki"); w.innerHTML = html; w.hidden = false; }
    function opis(r) {
      const cz = r.display_name.split(", ").filter(x => x !== "Polska" && !/^\d{2}-\d{3}$/.test(x));
      const woj = cz.find(x => x.startsWith("województwo"));
      return { glowna: cz[0], reszta: cz.slice(1, 4).join(", "), nazwa: cz[0] + (woj && woj !== cz[0] ? ", " + woj : "") };
    }
    async function szukaj(q) {
      q = q.trim(); if (!q) return;
      const m = q.match(WZOR_WSP);
      if (m) { wyslij(parseFloat(m[1].replace(",", ".")), parseFloat(m[2].replace(",", ".")), ""); return; }
      pokaz('<div class="szukaj-info">Szukam\u2026</div>');
      await odczekaj();
      try {
        const res = await fetch(NOMINATIM + "search?format=jsonv2&limit=6&countrycodes=pl&accept-language=pl&q=" + encodeURIComponent(q));
        if (!res.ok) throw new Error(res.status);
        const dane = await res.json();
        if (!dane.length) {
          pokaz('<div class="szukaj-info">Nie znaleziono \u201e' + esc(q) + '\u201d. Dopisz nazwę miejscowości albo województwa.</div>');
          return;
        }
        pokaz(dane.map(r => {
          const o = opis(r);
          return '<button type="button" class="szukaj-wynik" role="option" data-lat="' + r.lat + '" data-lon="' + r.lon +
            '" data-nazwa="' + esc(o.nazwa) + '"><span class="sw-glowna">' + esc(o.glowna) + '</span><span class="sw-reszta">' +
            esc(o.reszta) + '</span></button>';
        }).join("") + '<div class="szukaj-stopka">Dane adresowe \u00a9 OpenStreetMap (Nominatim)</div>');
      } catch (e) {
        pokaz('<div class="szukaj-info">Wyszukiwarka jest chwilowo niedostępna. Możesz wpisać współrzędne, np. 54.20, 16.90.</div>');
      }
    }
    async function nazwaDla(lat, lon) {
      await odczekaj();
      try {
        const res = await fetch(NOMINATIM + "reverse?format=jsonv2&zoom=10&accept-language=pl&lat=" + lat + "&lon=" + lon);
        const j = await res.json(), a = j.address || {};
        const miejsce = a.city || a.town || a.village || a.hamlet || a.municipality || a.county || "";
        const nazwa = [miejsce, a.state || ""].filter(Boolean).join(", ");
        if (nazwa) Shiny.setInputValue("nazwa_odwrotna", { lat: lat, lon: lon, nazwa: nazwa, t: Date.now() });
      } catch (e) { /* nazwa jest tylko dodatkiem, bez niej aplikacja działa */ }
    }
    $(document).on("click", "#szukaj-btn", () => szukaj($id("szukaj-pole").value));
    $(document).on("click", ".szukaj-wynik", function () {
      $id("szukaj-pole").value = this.querySelector(".sw-glowna").textContent;
      wyslij(+this.dataset.lat, +this.dataset.lon, this.dataset.nazwa);
    });
    $(document).on("keydown", "#szukaj-pole", e => {
      if (e.key === "Escape") schowaj();
      if (e.key === "Enter") { e.preventDefault(); szukaj(e.target.value); }
    });
    document.addEventListener("click", e => { if (!e.target.closest("#szukaj")) schowaj(); });
    return { nazwaDla };
  })();


  // 4. Drobne interakcje

  $(document).on("click", "#btn_calc", function () {
    this.classList.add("is-busy");
    this.setAttribute("aria-busy", "true");
  });

  $(document).on("shiny:connected", function () {
    Shiny.addCustomMessageHandler("atlas", m => WiatrMapa.ustawAtlas(m));
    Shiny.addCustomMessageHandler("symulator", m => SymTurbina.ustawDane(m));
    Shiny.addCustomMessageHandler("calc-done", function (m) {
      const b = document.getElementById("btn_calc");
      if (!b) return;
      setTimeout(() => { b.classList.remove("is-busy"); b.removeAttribute("aria-busy"); }, 200);
    });
    Shiny.addCustomMessageHandler("nazwa-miejsca", m => Szukaj.nazwaDla(m.lat, m.lon));
    Shiny.addCustomMessageHandler("stale", m => document.body.classList.toggle("wyniki-nieaktualne", !!m.stan));
  });

  // Liczby KPI "dobiegają" do wyniku po każdym nowym obliczeniu
  function countup() {
    if (reduce) return;
    document.querySelectorAll("[data-countup]").forEach(function (el) {
      const cel = parseFloat(el.dataset.countup), dec = parseInt(el.dataset.dec || "0", 10);
      const koniec = el.textContent, t0 = performance.now(), dur = 900;
      (function krok(t) {
        const p = Math.min(1, (t - t0) / dur), e = 1 - Math.pow(1 - p, 3);
        el.textContent = p < 1 ? fmtPL(cel * e, dec) : koniec;
        if (p < 1) requestAnimationFrame(krok);
      })(t0);
    });
  }
  $(document).on("shiny:value", e => { if (e.name === "kpi") setTimeout(countup, 0); });
})();
