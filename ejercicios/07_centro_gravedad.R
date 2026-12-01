# =============================================================================
# 07_centro_gravedad.R
# Centro de gravedad (COG) del esfuerzo: latitud y longitud media
# ponderadas por horas de pesca, por arte y año
#   COG_lon = Σ(horas × lon) / Σ(horas)
#   COG_lat = Σ(horas × lat) / Σ(horas)
# Correr después de R/04_effort_grid.R
# Basado en HUMUH/R/07_cog.R (sin profundidad)
# =============================================================================

library(data.table)
library(fst)
library(ggplot2)
library(sf)
library(rnaturalearth)

dir.create("figs", showWarnings = FALSE)

esfuerzo <- read_fst("outputs/esfuerzo_2021_2024.fst", as.data.table = TRUE)

# --- Selección de artes ------------------------------------------------------
artes_sel <- c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS")
# artes_sel <- "DRB"
# artes_sel <- c("DRB", "HMD")

esfuerzo <- esfuerzo[LE_MET4 %in% artes_sel]

# --- 1. Centro de gravedad por arte y año ------------------------------------
cog <- esfuerzo[, .(lon_cog     = weighted.mean(lon_cel, horas_pesca),
                    lat_cog     = weighted.mean(lat_cel, horas_pesca),
                    horas_pesca = sum(horas_pesca),
                    celdas      = .N),
                by = .(LE_MET4, ANYO)]
setorder(cog, LE_MET4, ANYO)
cog

# Desplazamiento entre el primer y el último año (km)
cog_extremos <- cog[, .(dlon_km = (lon_cog[.N] - lon_cog[1]) * 111.32 * cos(mean(lat_cog) * pi / 180),
                        dlat_km = (lat_cog[.N] - lat_cog[1]) * 110.57),
                    by = LE_MET4]
cog_extremos[, dist_km := round(sqrt(dlon_km^2 + dlat_km^2), 2)]
cog_extremos

write_fst(cog, "outputs/cog_2021_2024.fst", compress = 75)

# --- 2. Mapa de trayectorias del COG -----------------------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(esfuerzo$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(esfuerzo$lat_cel) + c(-0.1, 0.1)

p_cog <- ggplot() +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  geom_path(data = cog, aes(lon_cog, lat_cog, colour = LE_MET4),
            arrow = arrow(length = unit(0.15, "cm"))) +
  geom_point(data = cog, aes(lon_cog, lat_cog, colour = LE_MET4), size = 2) +
  geom_text(data = cog[ANYO %in% range(ANYO)], aes(lon_cog, lat_cog, label = ANYO),
            size = 2.5, vjust = -0.8) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = "Centro de gravedad del esfuerzo 2021-2024", x = NULL, y = NULL, colour = "Arte") +
  theme_bw()
p_cog

ggsave("figs/cog_artes.png", p_cog, width = 10, height = 7, dpi = 200)

# Detalle de cada arte (escala propia en cada panel)
ggplot(cog, aes(lon_cog, lat_cog)) +
  geom_path(arrow = arrow(length = unit(0.15, "cm"))) +
  geom_point(aes(colour = factor(ANYO)), size = 2.5) +
  facet_wrap(~ LE_MET4, scales = "free") +
  labs(x = "Longitud", y = "Latitud", colour = "Año") +
  theme_bw()

# --- 3. Series de latitud y longitud del COG ---------------------------------
ggplot(melt(cog, id.vars = c("LE_MET4", "ANYO"), measure.vars = c("lon_cog", "lat_cog")),
       aes(ANYO, value)) +
  geom_line() +
  geom_point() +
  facet_grid(variable ~ LE_MET4, scales = "free_y",
             labeller = labeller(variable = c(lon_cog = "Longitud", lat_cog = "Latitud"))) +
  labs(x = "Año", y = NULL) +
  theme_bw()

