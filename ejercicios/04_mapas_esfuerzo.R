# =============================================================================
# 04_mapas_esfuerzo.R
# Mapas: tracks de mareas y esfuerzo en la grilla
# Correr después de R/04_effort_grid.R
# =============================================================================

library(data.table)
library(fst)
library(ggplot2)
library(sf)
library(rnaturalearth)

CV_NV    <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)
esfuerzo <- read_fst("outputs/esfuerzo_2021_2024.fst", as.data.table = TRUE)

dir.create("figs", showWarnings = FALSE)

# --- Costa y límites del mapa ------------------------------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(esfuerzo$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(esfuerzo$lat_cel) + c(-0.1, 0.1)

# --- 1. Track de una marea ---------------------------------------------------
limites <- data.table(
  LE_MET4 = c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"),
  v_min   = c(0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1),
  v_max   = c(1.0,   2.5,    3,   2.1,   2.1,   2.5,   2.5,    4,   2)
)

# Cambia el arte o el número de marea para ver otras
arte_track <- "OTB"
marea      <- CV_NV[LE_MET4 == arte_track, unique(FT_REF)][1]

track <- CV_NV[FT_REF == marea][limites, on = "LE_MET4", nomatch = NULL]
track[, estado := fifelse(SI_SPCA >= v_min & SI_SPCA <= v_max, "pesca", "no pesca")]

ggplot() +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  geom_path(data = track, aes(SI_LONG, SI_LATI), colour = "grey40") +
  geom_point(data = track, aes(SI_LONG, SI_LATI, colour = estado), size = 1) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = marea, x = NULL, y = NULL, colour = NULL) +
  theme_bw()

# --- 2. Tracks de todas las mareas de un arte, con los años en paneles -------
# Cambia el arte y vuelve a correr el bloque
arte_tracks <- "OTB"

tracks <- CV_NV[LE_MET4 == arte_tracks][limites, on = "LE_MET4", nomatch = NULL]
tracks[, estado := fifelse(SI_SPCA >= v_min & SI_SPCA <= v_max, "pesca", "no pesca")]
setorder(tracks, FT_REF, SI_TIMESTAMP)

tracks[, .(mareas = uniqueN(FT_REF)), by = ANYO][order(ANYO)]

p_tracks <- ggplot() +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  geom_path(data = tracks, aes(SI_LONG, SI_LATI, group = FT_REF),
            colour = "grey40", alpha = 0.2, linewidth = 0.2) +
  geom_point(data = tracks, aes(SI_LONG, SI_LATI, colour = estado),
             size = 0.1, alpha = 0.3) +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  guides(colour = guide_legend(override.aes = list(size = 3, alpha = 1))) +
  labs(title = paste(arte_tracks, "- todas las mareas"), x = NULL, y = NULL, colour = NULL) +
  theme_bw()
p_tracks

ggsave(paste0("figs/tracks_", arte_tracks, ".png"), p_tracks, width = 10, height = 8, dpi = 200)

# --- 3. Esfuerzo de un arte, con los años en paneles -------------------------
# Cambia el arte y vuelve a correr el bloque
arte <- "PS"

p_arte <- ggplot() +
  geom_tile(data = esfuerzo[LE_MET4 == arte],
            aes(lon_cel, lat_cel, fill = horas_pesca),
            width = 0.05, height = 0.05) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(option = "C",
    trans = "log10", 
                       name = "Horas de pesca") +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = arte, x = NULL, y = NULL) +
  theme_bw()
p_arte

ggsave(paste0("figs/esfuerzo_", arte, ".png"), p_arte, width = 10, height = 8, dpi = 200)

# --- 4. Esfuerzo total (todos los artes) ------------------------------------
total <- esfuerzo[LE_MET4 == "TOTAL",
                  .(horas_pesca = sum(horas_pesca)),
                  by = .(lon_cel, lat_cel)]

ggplot() +
  geom_tile(data = total, aes(lon_cel, lat_cel, fill = horas_pesca),
            width = 0.05, height = 0.05) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "Horas de pesca") +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = "Todos los artes, 2021-2024", x = NULL, y = NULL) +
  theme_bw()

