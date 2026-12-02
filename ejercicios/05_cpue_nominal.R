# =============================================================================
# 05_cpue_nominal.R
# CPUE nominal (kg / hora de pesca) de una o varias especies, cada una por
# separado, por marea y por celda, para un arte y por año
# Correr después de R/04_effort_grid.R
# =============================================================================

library(data.table)
library(fst)
library(readxl)
library(ggplot2)
library(sf)
library(rnaturalearth)

dir.create("figs", showWarnings = FALSE)

# --- Arte y especies ---------------------------------------------------------
# La CPUE es específica de especie y de arte (la merluza, p. ej., la pescan
# OTB, LLS y GNS con capturabilidades distintas). Nunca se suman especies:
# si se eligen varias, cada una tiene su propia CPUE (paneles por especie).
# Combinaciones en los datos simulados (especie objetivo; acompañantes):
#   FPO: OCC (CTC) · GNS: SOL (CTC, HKE) · GTR: CTC (SOL, SBG) · LLS: HKE (COE)
#   LLSX: PAC (SWA) · OTB: HKE (DPS, CTC) · PS: PIL (ANE, MAC)
#   DRB: SVE (DON) · HMD: SVE (DON)
arte_sel    <- "OTB"
especie_sel <- "HKE"              # código FAO; una o varias
# especie_sel <- c("HKE", "DPS")

# Etiqueta para los nombres de fichero (p. ej. "HKE" o "HKE-DPS")
esp_tag <- paste(especie_sel, collapse = "-")

CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)
CV_NV <- CV_NV[LE_MET4 == arte_sel]

# --- 1. Kilos de cada especie por marea (notas de venta por especie) ---------
# CV_NV solo trae el total de la marea (todas las especies), así que se leen
# de nuevo las notas de venta brutas, con una fila por especie y marea
ficheros_nv <- list.files("data/raw/notas_venta", pattern = "^[^~].*\\.xlsx$", full.names = TRUE)
lista_nv <- vector("list", length(ficheros_nv))
for (i in seq_along(ficheros_nv)) {
  lista_nv[[i]] <- as.data.table(read_xlsx(ficheros_nv[i]))
}
NV <- rbindlist(lista_nv, use.names = TRUE, fill = TRUE)
NV[, FT_REF := paste0(ID_UDPROD, "_", format(as.Date(FECHAVENTA), "%Y_%m_%d"))]

# Especies vendidas en las mareas del arte: comprobar que las elegidas están
NV[FT_REF %in% CV_NV$FT_REF, .(kg = sum(TOTAL_KILOS), mareas = uniqueN(FT_REF)),
   by = .(FAO, NOMBRE_ESPECIE)][order(-kg)]

# %in% (no ==) para quedarse con todas las especies elegidas
kg_especie <- NV[FAO %in% especie_sel,
                 .(kg = sum(TOTAL_KILOS), euros = sum(TOTAL_EUROS)),
                 by = .(FT_REF, FAO)]
rm(NV, lista_nv)

# --- 2. Pings en estado de pesca (mismos límites que el script 04) -----------
limites <- data.table(
  LE_MET4 = c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"),
  v_min   = c(0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1),
  v_max   = c(1.0,   2.5,   3.0,   2.1,   2.1,   2.5,   2.5,    4.0,   2.0)
)

pesca <- CV_NV[limites, on = "LE_MET4", nomatch = NULL]
pesca <- pesca[SI_SPCA >= v_min & SI_SPCA <= v_max]

# Límite superior del intervalo entre pings: un ping que llega tras un hueco de
# transmisión no debe sumar todo el hueco como tiempo de pesca
dt_max_min <- 50
pesca[SI_TDIFF > dt_max_min * 60, .N]
pesca <- pesca[SI_TDIFF <= dt_max_min * 60]

# --- 3. CPUE por marea y especie ---------------------------------------------
# Horas de pesca de cada marea del arte (las mismas para todas las especies)
horas_marea <- pesca[, .(VE_REF = VE_REF[1], horas_pesca = sum(SI_TDIFF) / 3600),
                     by = .(FT_REF, ANYO, LE_MET4)]

# Una fila por marea y especie elegida, también si la especie no se vendió:
# las mareas sin la especie entran con kg = 0 (quitarlas sesga la CPUE al alza)
cpue_marea <- horas_marea[, .(FAO = especie_sel), by = .(FT_REF, ANYO, LE_MET4, VE_REF, horas_pesca)]
cpue_marea <- merge(cpue_marea, kg_especie, by = c("FT_REF", "FAO"), all.x = TRUE)
cpue_marea[is.na(kg), `:=`(kg = 0, euros = 0)]
cpue_marea[, cpue := kg / horas_pesca]

cpue_marea[, as.list(summary(cpue)), by = FAO]

# Mareas con muy pocas horas de pesca dan CPUE extremas.
# Opcional: quedarse con mareas con al menos 0.5 h de pesca
# cpue_marea <- cpue_marea[horas_pesca >= 0.5]

# Resumen por especie y año
cpue_marea[, .(mareas       = .N,
               pct_presente = round(100 * mean(kg > 0), 1),
               horas_media  = round(mean(horas_pesca), 1),
               cpue_media   = round(mean(cpue), 1),
               cpue_mediana = round(median(cpue), 1)),
           by = .(FAO, ANYO)][order(FAO, ANYO)]

# Histograma de la CPUE por especie y año (todas las mareas del arte, ceros incluidos)
ggplot(cpue_marea, aes(cpue)) +
  geom_histogram(bins = 40) +
  facet_grid(FAO ~ ANYO, scales = "free") +
  labs(title = arte_sel, x = "CPUE (kg / h de pesca)", y = "Mareas") +
  theme_bw()

# Mismo histograma en escala log (solo mareas con la especie)
ggplot(cpue_marea[kg > 0], aes(cpue)) +
  geom_histogram(bins = 40) +
  scale_x_log10() +
  facet_grid(FAO ~ ANYO, scales = "free_y") +
  labs(title = paste(arte_sel, "(mareas con la especie)"),
       x = "CPUE (kg / h de pesca, escala log)", y = "Mareas") +
  theme_bw()

# Distribución por año (solo mareas con la especie: el log no admite ceros)
ggplot(cpue_marea[kg > 0], aes(factor(ANYO), cpue)) +
  geom_boxplot(outlier.size = 0.5) +
  scale_y_log10() +
  facet_wrap(~ FAO, scales = "free_y") +
  labs(title = paste(arte_sel, "(mareas con la especie)"),
       x = "Año", y = "CPUE (kg / h de pesca, escala log)") +
  theme_bw()

# Serie anual: mediana con rango intercuartílico (percentiles 25 y 75) y media
# (con muchos ceros la mediana puede ser 0; la media los incluye)
cpue_anual <- cpue_marea[, .(cpue_mediana = median(cpue),
                             q25          = quantile(cpue, 0.25),
                             q75          = quantile(cpue, 0.75),
                             cpue_media   = mean(cpue)),
                         by = .(FAO, ANYO)]

ggplot(cpue_anual, aes(ANYO)) +
  geom_errorbar(aes(ymin = q25, ymax = q75), width = 0.2) +
  geom_point(aes(y = cpue_mediana, shape = "Mediana"), size = 2) +
  geom_point(aes(y = cpue_media, shape = "Media"), size = 2) +
  scale_shape_manual(values = c(Mediana = 16, Media = 4)) +
  facet_wrap(~ FAO, scales = "free_y") +
  labs(title = arte_sel, x = "Año", y = "CPUE (kg / h de pesca)", shape = NULL) +
  theme_bw()

write_fst(cpue_marea, paste0("outputs/cpue_marea_", arte_sel, "_", esp_tag, "_2021_2024.fst"),
          compress = 75)

# --- 4. CPUE por celda y especie ---------------------------------------------
# Los kg de cada especie en cada marea se reparten entre los pings de pesca de
# esa marea. Cada ping se asigna entero a la celda donde cae, con sus kg y su
# SI_TDIFF; CPUE de la celda = kg / horas de todas las mareas que pescan en ella.
res <- 0.05
pesca[, lon_cel := floor(SI_LONG / res) * res + res / 2]
pesca[, lat_cel := floor(SI_LATI / res) * res + res / 2]

# Una fila por ping y especie elegida
pesca[, id_ping := .I]
pesca_esp <- CJ(id_ping = pesca$id_ping, FAO = especie_sel)
pesca_esp <- merge(pesca_esp,
                   pesca[, .(id_ping, FT_REF, ANYO, VE_REF, lon_cel, lat_cel, SI_TDIFF)],
                   by = "id_ping")
pesca_esp <- merge(pesca_esp, kg_especie[, .(FT_REF, FAO, kg_marea = kg)],
                   by = c("FT_REF", "FAO"), all.x = TRUE)
pesca_esp[is.na(kg_marea), kg_marea := 0]

# a) Proporcional al tiempo de pesca de cada ping (SI_TDIFF): cada ping tiene la
#    CPUE de su marea y la CPUE de la celda es la media de las CPUE de las
#    mareas ponderada por las horas que cada una pesca en la celda
pesca_esp[, kg_ping := kg_marea * SI_TDIFF / sum(SI_TDIFF), by = .(FT_REF, FAO)]

# b) A partes iguales entre los pings de pesca (splitAmongPings de VMStools):
#    un ping tras un intervalo corto recibe los mismos kg que uno tras un intervalo largo
# pesca_esp[, kg_ping := kg_marea / .N, by = .(FT_REF, FAO)]

# Comprobación: el reparto conserva los kg de cada marea y especie
pesca_esp[, .(kg_marea = kg_marea[1], kg_repartido = sum(kg_ping)), by = .(FT_REF, FAO)][
  , all.equal(kg_marea, kg_repartido)]

cpue_celda <- pesca_esp[, .(kg          = sum(kg_ping),
                            horas_pesca = sum(SI_TDIFF) / 3600,
                            n_barcos    = uniqueN(VE_REF)),
                        by = .(lon_cel, lat_cel, ANYO, FAO)]
cpue_celda[, cpue := kg / horas_pesca]

write_fst(cpue_celda, paste0("outputs/cpue_celda_", arte_sel, "_", esp_tag, "_2021_2024.fst"),
          compress = 75)

# --- 5. Mapas de CPUE por celda ----------------------------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(cpue_celda$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(cpue_celda$lat_cel) + c(-0.1, 0.1)

# Una fila de paneles por especie. La escala de color es común y logarítmica,
# así que especies con CPUE de distinto orden de magnitud se pueden comparar.
# Alternativa: CPUE relativa a la media de cada especie (1 = media de la especie),
# para comparar el patrón espacial y no el nivel. Descomenta y usa fill = cpue_rel:
# cpue_celda[, cpue_rel := cpue / mean(cpue[cpue > 0]), by = FAO]

# 2021-2024 juntos (celdas con CPUE > 0; las celdas con esfuerzo y sin la
# especie quedarían fuera de la escala log)
cpue_acum <- cpue_celda[, .(cpue = sum(kg) / sum(horas_pesca)), by = .(lon_cel, lat_cel, FAO)]

p_cpue <- ggplot() +
  geom_tile(data = cpue_acum[cpue > 0], aes(lon_cel, lat_cel, fill = cpue),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "CPUE (kg/h)") +
  facet_wrap(~ FAO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("CPUE nominal", arte_sel, "2021-2024"), x = NULL, y = NULL) +
  theme_bw()
p_cpue

ggsave(paste0("figs/cpue_", arte_sel, "_", esp_tag, ".png"), p_cpue,
       width = 10, height = 8, dpi = 200)

# Especies en filas y años en columnas
p_cpue_anio <- ggplot() +
  geom_tile(data = cpue_celda[cpue > 0], aes(lon_cel, lat_cel, fill = cpue),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "CPUE (kg/h)") +
  facet_grid(FAO ~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("CPUE nominal", arte_sel), x = NULL, y = NULL) +
  theme_bw()
p_cpue_anio

ggsave(paste0("figs/cpue_", arte_sel, "_", esp_tag, "_anual.png"), p_cpue_anio,
       width = 12, height = 4 + 3 * length(especie_sel), dpi = 200)
