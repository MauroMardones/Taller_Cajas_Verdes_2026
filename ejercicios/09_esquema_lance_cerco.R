# =============================================================================
# 09_esquema_lance_cerco.R
# Identificación del estado de pesca en el cerco (PS)
# 1. Esquema de un lance en pings VMS: búsqueda, cercado (círculo),
#    jareta y virado (racha lenta) y salida
# 2. Algoritmo paso a paso sobre una marea de ejemplo inventada:
#    cambio de rumbo, giro acumulado, rachas lentas y lance = cercado + racha lenta
# 3. Bloque comentado para aplicarlo a la base cruzada (script 03) y hacer
#    mapas de esfuerzo, comparando con el filtro de velocidad del script 04
# Criterios basados en: Joo et al. (2011, anchoveta Perú), de Souza et al. (2016),
# Sala-Coromina et al. (2026, Mediterráneo NO) y Global Fishing Watch
# =============================================================================

library(ggplot2)

set.seed(1)

# --- Búsqueda: pings separados, rumbo variable --------------------------------
busqueda <- data.frame(x = c(0, 0.45, 0.70, 1.10, 1.40, 1.65),
                       y = c(0, 0.40, 0.15, 0.60, 0.45, 0.70),
                       fase = "Búsqueda / navegación")

# --- Cercado: círculo a alta velocidad (pocos pings) -------------------------
centro <- c(x = 1.65, y = 1.40); radio <- 0.70
ang    <- seq(-pi / 2, 3 * pi / 2 - 0.35, length.out = 6)   # casi una vuelta completa
cercado <- data.frame(x = centro["x"] + radio * cos(ang),
                      y = centro["y"] + radio * sin(ang),
                      fase = "Cercado")

# --- Jareta y virado: pings lentos, muy juntos -------------------------------
virado <- data.frame(x = 1.62 + cumsum(rnorm(8, 0.03, 0.02)),
                     y = 0.78 + cumsum(rnorm(8, 0.02, 0.02)),
                     fase = "Jareta y virado")

# --- Salida: navegación hacia el siguiente lance -----------------------------
salida <- data.frame(x = c(2.30, 2.75, 3.20),
                     y = c(0.50, 0.20, -0.05),
                     fase = "Búsqueda / navegación")

track <- rbind(busqueda, cercado, virado, salida)
track$fase  <- factor(track$fase, levels = c("Búsqueda / navegación", "Cercado", "Jareta y virado"))

p_esquema <- ggplot(track, aes(x, y)) +
  geom_path(colour = "grey60", linetype = 2,
            arrow = arrow(length = unit(0.25, "cm"), type = "closed")) +
  geom_point(aes(colour = fase, size = fase)) +
  scale_colour_manual(values = c("Búsqueda / navegación" = "grey50",
                                 "Cercado"               = "#D85A30",
                                 "Jareta y virado"       = "#1D9E75")) +
  scale_size_manual(values = c(3, 3.5, 2)) +
  annotate("text", x = 2.45, y = 1.95, hjust = 0, size = 3.5,
           label = "Cercado\ngiro acumulado ≥ 270°\nmismo sentido, ≥ 4 nudos\n2–4 pings (5–10 min)") +
  annotate("text", x = -0.05, y = 1.75, hjust = 0, size = 3.5,
           label = "Jareta y virado\n< 1,5 nudos, pings juntos\nracha de 30 min a 4 h") +
  annotate("segment", x = 0.55, y = 1.48, xend = 1.60, yend = 0.86,
           colour = "grey40", linewidth = 0.3, linetype = 3) +
  annotate("text", x = 0.00, y = -0.35, hjust = 0, size = 3.5,
           label = "Lance = cercado + racha lenta válida   |   1 punto = 1 ping (~150 s)") +
  coord_equal(xlim = c(-0.1, 3.6), ylim = c(-0.45, 2.3)) +
  labs(title = "Esquema de un lance de cerco en pings VMS", colour = NULL, size = NULL, x = NULL, y = NULL) +
  theme_bw() +
  theme(axis.text = element_blank(), axis.ticks = element_blank(),
        panel.grid = element_blank(), legend.position = "bottom")
p_esquema

dir.create("figs", showWarnings = FALSE)
ggsave("figs/esquema_lance_cerco.png", p_esquema, width = 8, height = 6.5, dpi = 200)

# =============================================================================
# CÓMO IDENTIFICAR LOS LANCES: ALGORITMO SOBRE UNA MAREA DE EJEMPLO
# Marea de cerco inventada, con pings cada ~150 s, para ver el algoritmo
# funcionando paso a paso. Al final, el mismo código para los datos reales.
# =============================================================================

library(data.table)
library(geosphere)

# --- Umbrales del algoritmo (cámbialos y vuelve a correr) --------------------
umbral_giro  <- 270   # giro acumulado mínimo en la ventana (grados)
ventana      <- 4     # nº de pings para acumular el giro
v_cercado    <- 4     # velocidad media mínima durante el cercado (nudos)
v_virado     <- 1.5   # velocidad máxima en jareta y virado (nudos)
dur_min      <- 30    # duración mínima de la racha lenta (min)
dur_max      <- 240   # duración máxima de la racha lenta (min)

# --- 1. Marea de ejemplo ------------------------------------------------------
# Se construye en km sobre un plano y se pasa a lon/lat alrededor de 36.9 N, 6.9 W
set.seed(2)
km_lon <- 111.32 * cos(36.9 * pi / 180); km_lat <- 110.57

dt <- 150                                   # s entre pings

# Búsqueda: 8 pings a ~7 nudos con rumbo variable
n1 <- 8; v1 <- 7 * 1.852 * dt / 3600        # km por ping
rumbo1 <- cumsum(c(60, rnorm(n1 - 1, 0, 25)))
x1 <- cumsum(v1 * sin(rumbo1 * pi / 180)); y1 <- cumsum(v1 * cos(rumbo1 * pi / 180))

# Cercado: 5 pings a ~9 nudos girando 72° cada vez (una vuelta)
n2 <- 5; v2 <- 9 * 1.852 * dt / 3600
rumbo2 <- tail(rumbo1, 1) + 72 * seq_len(n2)
x2 <- tail(x1, 1) + cumsum(v2 * sin(rumbo2 * pi / 180))
y2 <- tail(y1, 1) + cumsum(v2 * cos(rumbo2 * pi / 180))

# Jareta y virado: 36 pings (~90 min) a ~0.5 nudos, deriva lenta
n3 <- 36; v3 <- abs(rnorm(n3, 0.5, 0.2)) * 1.852 * dt / 3600
rumbo3 <- runif(n3, 0, 360)
x3 <- tail(x2, 1) + cumsum(v3 * sin(rumbo3 * pi / 180))
y3 <- tail(y2, 1) + cumsum(v3 * cos(rumbo3 * pi / 180))

# Navegación: 8 pings a ~8 nudos hacia otra zona
n4 <- 8; v4 <- 8 * 1.852 * dt / 3600
rumbo4 <- 140 + rnorm(n4, 0, 5)
x4 <- tail(x3, 1) + cumsum(v4 * sin(rumbo4 * pi / 180))
y4 <- tail(y3, 1) + cumsum(v4 * cos(rumbo4 * pi / 180))

marea <- data.table(
  FT_REF  = "ESP000999999_2024_06_10",
  SI_LONG = -6.9 + c(0, x1, x2, x3, x4) / km_lon,
  SI_LATI = 36.9 + c(0, y1, y2, y3, y4) / km_lat,
  fase_real = c("Búsqueda / navegación", rep("Búsqueda / navegación", n1), rep("Cercado", n2),
                rep("Jareta y virado", n3), rep("Búsqueda / navegación", n4))
)
marea[, SI_TIMESTAMP := as.POSIXct("2024-06-10 05:00:00", tz = "Europe/Madrid") + (seq_len(.N) - 1) * dt]

# --- 2. Velocidad, intervalo y rumbo entre pings (como en el script 02) -------
marea[, SI_TDIFF := c(NA, as.numeric(diff(SI_TIMESTAMP), units = "secs")), by = FT_REF]
marea[, SI_DISTANCECA := c(NA, distHaversine(cbind(SI_LONG[-.N], SI_LATI[-.N]),
                                             cbind(SI_LONG[-1],  SI_LATI[-1]))), by = FT_REF]
marea[, SI_SPCA := SI_DISTANCECA / SI_TDIFF * 1.94384]
marea[, SI_COG  := c(NA, bearing(cbind(SI_LONG[-.N], SI_LATI[-.N]),
                                 cbind(SI_LONG[-1],  SI_LATI[-1]))) %% 360, by = FT_REF]
marea <- marea[!is.na(SI_SPCA)]

# --- 3. Algoritmo -------------------------------------------------------------
# 3a. Cambio de rumbo entre pings, con signo (-180 a 180): + derecha, - izquierda
marea[, d_rumbo := ((SI_COG - shift(SI_COG) + 180) %% 360) - 180, by = FT_REF]
marea[is.na(d_rumbo), d_rumbo := 0]
# A baja velocidad el rumbo calculado es ruido (el barco casi no se mueve): no cuenta
marea[SI_SPCA < v_cercado, d_rumbo := 0]

# 3b. Giro acumulado y velocidad media en los últimos `ventana` pings
marea[, giro_acum := frollsum(d_rumbo, n = ventana, align = "right"), by = FT_REF]
marea[, v_media   := frollmean(SI_SPCA, n = ventana, align = "right"), by = FT_REF]

# 3c. Cercado: giro acumulado grande (en un mismo sentido) a velocidad alta
marea[, cercado := !is.na(giro_acum) & abs(giro_acum) >= umbral_giro & v_media >= v_cercado]
# El giro se detecta en el último ping de la ventana: marcar también los anteriores
marea[, cercado := frollsum(as.integer(cercado), n = ventana, align = "left", fill = 0) > 0, by = FT_REF]

# 3d. Rachas lentas: pings seguidos por debajo de v_virado
marea[, lento := SI_SPCA < v_virado]
marea[, racha := rleid(lento), by = FT_REF]
marea[, dur_racha_min := sum(SI_TDIFF) / 60, by = .(FT_REF, racha)]

# 3e. ¿Hubo cercado en los `ventana` pings anteriores al inicio de la racha?
marea[, cercado_previo := shift(frollsum(as.integer(cercado), n = ventana, align = "right", fill = 0),
                                fill = 0) > 0, by = FT_REF]
marea[, racha_tras_cercado := cercado_previo[1], by = .(FT_REF, racha)]

# 3f. Lance = racha lenta de duración válida que empieza justo después de un cercado
marea[, lance := lento & racha_tras_cercado &
                 dur_racha_min >= dur_min & dur_racha_min <= dur_max]

marea[, estado := fcase(lance,   "Jareta y virado",
                        cercado, "Cercado",
                        default = "Búsqueda / navegación")]

# --- 4. Resultado y comparación -----------------------------------------------
# Fase real (conocida en el ejemplo) frente a la estimada por el algoritmo
table(real = marea$fase_real, estimada = marea$estado)

# Horas de pesca: algoritmo frente al filtro de velocidad del script 04 (PS 0.1-2.0 nudos)
marea[, .(horas_algoritmo     = sum(SI_TDIFF[lance]) / 3600,
          horas_filtro_vel    = sum(SI_TDIFF[SI_SPCA >= 0.1 & SI_SPCA <= 2.0]) / 3600)]

p_marea <- ggplot(marea, aes(SI_LONG, SI_LATI)) +
  geom_path(colour = "grey60", linetype = 2) +
  geom_point(aes(colour = estado), size = 2) +
  scale_colour_manual(values = c("Búsqueda / navegación" = "grey50",
                                 "Cercado"               = "#D85A30",
                                 "Jareta y virado"       = "#1D9E75")) +
  coord_quickmap() +
  labs(title = "Marea de ejemplo: estado estimado por el algoritmo",
       x = NULL, y = NULL, colour = NULL) +
  theme_bw() +
  theme(legend.position = "bottom")
p_marea

ggsave("figs/ejemplo_algoritmo_cerco.png", p_marea, width = 8, height = 6.5, dpi = 200)

# =============================================================================
# CON DATOS REALES (o simulados con lances de cerco)
# Mismo algoritmo sobre los pings de cerco de la base cruzada (script 03),
# por marea, y mapa de esfuerzo con las horas de los lances.
# Descomenta el bloque para usarlo.
# =============================================================================
# library(fst)
# library(sf)
# library(rnaturalearth)
#
# cerco <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)
# cerco <- cerco[LE_MET4 == "PS"]
# setorder(cerco, FT_REF, SI_TIMESTAMP)
#
# cerco[, d_rumbo := ((SI_COG - shift(SI_COG) + 180) %% 360) - 180, by = FT_REF]
# cerco[is.na(d_rumbo), d_rumbo := 0]
# cerco[SI_SPCA < v_cercado, d_rumbo := 0]
# cerco[, giro_acum := frollsum(d_rumbo, n = ventana, align = "right"), by = FT_REF]
# cerco[, v_media   := frollmean(SI_SPCA, n = ventana, align = "right"), by = FT_REF]
# cerco[, cercado := !is.na(giro_acum) & abs(giro_acum) >= umbral_giro & v_media >= v_cercado]
# cerco[, cercado := frollsum(as.integer(cercado), n = ventana, align = "left", fill = 0) > 0, by = FT_REF]
# cerco[, lento := SI_SPCA < v_virado]
# cerco[, racha := rleid(lento), by = FT_REF]
# cerco[, dur_racha_min := sum(SI_TDIFF) / 60, by = .(FT_REF, racha)]
# cerco[, cercado_previo := shift(frollsum(as.integer(cercado), n = ventana, align = "right", fill = 0),
#                                 fill = 0) > 0, by = FT_REF]
# cerco[, racha_tras_cercado := cercado_previo[1], by = .(FT_REF, racha)]
# cerco[, lance := lento & racha_tras_cercado & dur_racha_min >= dur_min & dur_racha_min <= dur_max]
#
# # Nº de lances por marea (cada racha válida = un lance)
# cerco[lance == TRUE, .(lances = uniqueN(racha)), by = FT_REF][, summary(lances)]
#
# # Esfuerzo por celda: algoritmo frente a filtro de velocidad
# res <- 0.05
# cerco[, lon_cel := floor(SI_LONG / res) * res + res / 2]
# cerco[, lat_cel := floor(SI_LATI / res) * res + res / 2]
# esf_cerco <- rbind(
#   cerco[lance == TRUE, .(horas_pesca = sum(SI_TDIFF) / 3600, metodo = "Algoritmo (lances)"),
#         by = .(lon_cel, lat_cel)],
#   cerco[SI_SPCA >= 0.1 & SI_SPCA <= 2.0, .(horas_pesca = sum(SI_TDIFF) / 3600, metodo = "Filtro de velocidad"),
#         by = .(lon_cel, lat_cel)]
# )
# esf_cerco[, .(horas = round(sum(horas_pesca))), by = metodo]
#
# costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"), returnclass = "sf")
# ggplot() +
#   geom_tile(data = esf_cerco, aes(lon_cel, lat_cel, fill = horas_pesca), width = res, height = res) +
#   geom_sf(data = costa, fill = "grey85", colour = "grey50") +
#   scale_fill_viridis_c(trans = "log10", name = "Horas de pesca") +
#   facet_wrap(~ metodo) +
#   coord_sf(xlim = range(esf_cerco$lon_cel) + c(-0.1, 0.1),
#            ylim = range(esf_cerco$lat_cel) + c(-0.1, 0.1)) +
#   labs(title = "Cerco: esfuerzo según el método", x = NULL, y = NULL) +
#   theme_bw()
