# =============================================================================
# 05_cpue_nominal.R
# CPUE nominal (kg / hora de pesca) por marea y por celda, por arte y año
# Correr después de R/04_effort_grid.R
# =============================================================================

library(data.table)
library(fst)
library(ggplot2)
library(sf)
library(rnaturalearth)

dir.create("figs", showWarnings = FALSE)

CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)

# --- Selección de artes ------------------------------------------------------
artes_sel <- c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS")
#artes_sel <- "DRB"
# artes_sel <- c("DRB", "HMD")

CV_NV <- CV_NV[LE_MET4 %in% artes_sel]

# --- 1. Pings en estado de pesca (mismos límites que el script 04) -----------
limites <- data.table(
  LE_MET4 = c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"),
  v_min   = c(0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1),
  v_max   = c(1.0,   2.5,   0.3,   2.1,   2.1,   2.5,   2.5,    4.5,   1.6)
)

pesca <- CV_NV[limites, on = "LE_MET4", nomatch = NULL]
pesca <- pesca[SI_SPCA >= v_min & SI_SPCA <= v_max]

# --- 2. CPUE por marea -------------------------------------------------------
# TOTAL_KILOS es el total vendido en la marea (todas las especies)
# y se repite en cada ping: se toma el primer valor
cpue_marea <- pesca[, .(VE_REF      = VE_REF[1],
                        horas_pesca = sum(SI_TDIFF) / 3600,
                        kg          = TOTAL_KILOS[1],
                        euros       = TOTAL_EUROS[1]),
                    by = .(FT_REF, ANYO, LE_MET4)]
cpue_marea[, cpue := kg / horas_pesca]

summary(cpue_marea$horas_pesca)
summary(cpue_marea$cpue)

# Mareas con muy pocas horas de pesca dan CPUE extremas.
# Opcional: quedarse con mareas con al menos 0.5 h de pesca
# cpue_marea <- cpue_marea[horas_pesca >= 0.5]

# Resumen por arte y año
cpue_marea[, .(mareas      = .N,
               horas_media = round(mean(horas_pesca), 1),
               cpue_media  = round(mean(cpue), 1),
               cpue_mediana = round(median(cpue), 1)),
           by = .(LE_MET4, ANYO)][order(LE_MET4, ANYO)]

ggplot(cpue_marea, aes(factor(ANYO), cpue)) +
  geom_boxplot(outlier.size = 0.5) +
  scale_y_log10() +
  facet_wrap(~ LE_MET4, scales = "free_y") +
  labs(x = "Año", y = "CPUE (kg / h de pesca, escala log)") +
  theme_bw()

# Serie anual de la mediana
cpue_anual <- cpue_marea[, .(cpue_mediana = median(cpue)), by = .(LE_MET4, ANYO)]

ggplot(cpue_anual, aes(ANYO, cpue_mediana)) +
  geom_line() +
  geom_point() +
  facet_wrap(~ LE_MET4, scales = "free_y") +
  labs(x = "Año", y = "CPUE mediana (kg / h)") +
  theme_bw()

write_fst(cpue_marea, "outputs/cpue_marea_2021_2024.fst", compress = 75)

# --- 3. CPUE por celda -------------------------------------------------------
# Los kg de cada marea se reparten a partes iguales entre sus pings de pesca
# (como splitAmongPings de VMStools); CPUE de la celda = kg / horas
pesca[, n_pings := .N, by = FT_REF]
pesca[, kg_ping := TOTAL_KILOS / n_pings]

res <- 0.05
pesca[, lon_cel := floor(SI_LONG / res) * res + res / 2]
pesca[, lat_cel := floor(SI_LATI / res) * res + res / 2]

cpue_celda <- pesca[, .(kg          = sum(kg_ping),
                        horas_pesca = sum(SI_TDIFF) / 3600,
                        n_barcos    = uniqueN(VE_REF)),
                    by = .(lon_cel, lat_cel, ANYO, LE_MET4)]
cpue_celda[, cpue := kg / horas_pesca]

write_fst(cpue_celda, "outputs/cpue_celda_2021_2024.fst", compress = 75)

# --- 4. Mapa de CPUE por celda -----------------------------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(cpue_celda$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(cpue_celda$lat_cel) + c(-0.1, 0.1)

# Todos los artes seleccionados, 2021-2024 juntos
cpue_acum <- cpue_celda[, .(cpue = sum(kg) / sum(horas_pesca)),
                        by = .(lon_cel, lat_cel, LE_MET4)]

p_cpue <- ggplot() +
  geom_tile(data = cpue_acum, aes(lon_cel, lat_cel, fill = cpue),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "CPUE (kg/h)") +
  facet_wrap(~ LE_MET4) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = "CPUE nominal 2021-2024", x = NULL, y = NULL) +
  theme_bw()
p_cpue

ggsave("figs/cpue_artes.png", p_cpue, width = 12, height = 9, dpi = 200)

# Un arte, con los años en paneles. Cambia el arte y vuelve a correr el bloque
arte <- artes_sel[1]

p_cpue_arte <- ggplot() +
  geom_tile(data = cpue_celda[LE_MET4 == arte], aes(lon_cel, lat_cel, fill = cpue),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "CPUE (kg/h)") +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("CPUE nominal -", arte), x = NULL, y = NULL) +
  theme_bw()
p_cpue_arte

ggsave(paste0("figs/cpue_", arte, ".png"), p_cpue_arte, width = 10, height = 8, dpi = 200)
