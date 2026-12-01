# =============================================================================
# 06_caladeros_principales.R
# Caladeros principales (core fishing ground, CFG): celdas que acumulan
# el 75 % y el 90 % del esfuerzo, por arte; acumulado 2021-2024 y por año
# Correr después de R/04_effort_grid.R
# Basado en HUMUH/R/06_core_fishing_ground.R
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

res <- 0.05

# --- 1. CFG acumulado 2021-2024 ----------------------------------------------
cfg <- esfuerzo[, .(horas_pesca = sum(horas_pesca)),
                by = .(lon_cel, lat_cel, csq, LE_MET4)]
cfg <- cfg[horas_pesca > 0]

# Para cada arte: ordenar celdas de mayor a menor esfuerzo y acumular
setorder(cfg, LE_MET4, -horas_pesca)
cfg[, cum_prop := cumsum(horas_pesca) / sum(horas_pesca), by = LE_MET4]

# Core = celdas que juntas acumulan hasta el umbral
# (la celda que cruza el umbral también se incluye)
cfg[, core_75 := as.integer(shift(cum_prop, 1, fill = 0) < 0.75), by = LE_MET4]
cfg[, core_90 := as.integer(shift(cum_prop, 1, fill = 0) < 0.90), by = LE_MET4]

cfg[, area_km2 := (res * 111.32) * (res * 111.32 * cos(lat_cel * pi / 180))]

# Resumen por arte
cfg[, .(celdas_total = .N,
        celdas_75    = sum(core_75),
        celdas_90    = sum(core_90),
        km2_75       = round(sum(area_km2[core_75 == 1])),
        km2_90       = round(sum(area_km2[core_90 == 1])),
        pct_celdas_90 = round(100 * sum(core_90) / .N, 1)),
    by = LE_MET4]

write_fst(cfg, "outputs/cfg_2021_2024.fst", compress = 75)

# --- 2. CFG por año ----------------------------------------------------------
cfg_anual <- esfuerzo[horas_pesca > 0,
                      .(lon_cel, lat_cel, csq, ANYO, LE_MET4, horas_pesca)]

setorder(cfg_anual, LE_MET4, ANYO, -horas_pesca)
cfg_anual[, cum_prop := cumsum(horas_pesca) / sum(horas_pesca), by = .(LE_MET4, ANYO)]
cfg_anual[, core_75 := as.integer(shift(cum_prop, 1, fill = 0) < 0.75), by = .(LE_MET4, ANYO)]
cfg_anual[, core_90 := as.integer(shift(cum_prop, 1, fill = 0) < 0.90), by = .(LE_MET4, ANYO)]
cfg_anual[, area_km2 := (res * 111.32) * (res * 111.32 * cos(lat_cel * pi / 180))]

# ¿La huella se contrae o se expande?
resumen_anual <- cfg_anual[, .(km2_75 = sum(area_km2[core_75 == 1]),
                               km2_90 = sum(area_km2[core_90 == 1])),
                           by = .(LE_MET4, ANYO)]
resumen_anual[order(LE_MET4, ANYO)]

ggplot(melt(resumen_anual, id.vars = c("LE_MET4", "ANYO"),
            variable.name = "umbral", value.name = "km2"),
       aes(ANYO, km2, colour = umbral)) +
  geom_line() +
  geom_point() +
  facet_wrap(~ LE_MET4, scales = "free_y") +
  scale_colour_discrete(labels = c(km2_75 = "CFG 75 %", km2_90 = "CFG 90 %")) +
  labs(x = "Año", y = "Superficie del caladero principal (km²)", colour = NULL) +
  theme_bw()

write_fst(cfg_anual, "outputs/cfg_anual_2021_2024.fst", compress = 75)

# --- 3. Mapas ----------------------------------------------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(cfg$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(cfg$lat_cel) + c(-0.1, 0.1)

cfg[, zona := fcase(core_75 == 1, "CFG 75 %",
                    core_90 == 1, "CFG 90 %",
                    default = "resto")]

colores_cfg <- c("CFG 75 %" = "darkred", "CFG 90 %" = "orange", "resto" = "grey75")

# Acumulado 2021-2024, un panel por arte
p_cfg <- ggplot() +
  geom_tile(data = cfg, aes(lon_cel, lat_cel, fill = zona), width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_manual(values = colores_cfg, name = NULL) +
  facet_wrap(~ LE_MET4) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = "Caladeros principales 2021-2024", x = NULL, y = NULL) +
  theme_bw()
p_cfg

ggsave("figs/cfg_artes.png", p_cfg, width = 12, height = 9, dpi = 200)

# Un arte, con los años en paneles. Cambia el arte y vuelve a correr el bloque
arte <- artes_sel[1]

cfg_anual[, zona := fcase(core_75 == 1, "CFG 75 %",
                          core_90 == 1, "CFG 90 %",
                          default = "resto")]

p_cfg_arte <- ggplot() +
  geom_tile(data = cfg_anual[LE_MET4 == arte], aes(lon_cel, lat_cel, fill = zona),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_manual(values = colores_cfg, name = NULL) +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("Caladeros principales -", arte), x = NULL, y = NULL) +
  theme_bw()
p_cfg_arte

ggsave(paste0("figs/cfg_", arte, ".png"), p_cfg_arte, width = 10, height = 8, dpi = 200)
