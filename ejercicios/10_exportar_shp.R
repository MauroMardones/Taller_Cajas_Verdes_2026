# =============================================================================
# 10_exportar_shp.R
# Exporta a shapefile (para QGIS / ArcGIS) los resultados espaciales del taller
#   Parte A: grilla de esfuerzo a la resolución que se elija, con código C-square
#            y caladeros principales (CFG 75 % y 90 %), acumulado y por año.
#            Se calcula desde los pings con arte del script 03 (independiente del 04)
#   Parte B: objetos guardados por otros ejercicios: centro de gravedad (07)
#            y CPUE por celda de un arte y una especie (05)
# Correr después de R/03_join_CV_NV.R (parte A) y de los ejercicios 05 y 07 (parte B)
# Basado en HUMUH/R/04_effort_grid.R y HUMUH/R/09_export_shp.R
# =============================================================================

library(data.table)
library(fst)
library(sf)
library(ggplot2)

dir.create("outputs/shp", showWarnings = FALSE, recursive = TRUE)

crs <- 4258        # ETRS89 geográficas, como las cajas verdes
sf_use_s2(FALSE)   # cuadrados en grados (geometría plana)

# Notas sobre shapefile:
# - Los nombres de columna tienen como máximo 10 caracteres: se renombran antes
#   de exportar (si no, st_write los corta: horas_pesca → horas_pesc).
# - No guarda fecha-hora (POSIXct): habría que pasarla a texto.
# - Límite de 2 GB por fichero.
#
# Qué NO se exporta:
# - CV_*, CV_NV_* y tacsat: son millones de pings. Un shapefile tiene un límite
#   de 2 GB y sería lentísimo de abrir en QGIS. Si se necesitan los pings,
#   mejor un subconjunto (un arte, un año). Ejemplo comentado:
# CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE,
#                   columns = c("VE_REF", "FT_REF", "ANYO", "LE_MET4",
#                               "SI_TIMESTAMP", "SI_LATI", "SI_LONG", "SI_SPCA"))
# pings <- CV_NV[LE_MET4 == "DRB" & ANYO == 2024]
# pings[, SI_TIMESTAMP := format(SI_TIMESTAMP, "%Y-%m-%d %H:%M")]
# pings_sf <- st_as_sf(pings, coords = c("SI_LONG", "SI_LATI"), crs = crs, remove = FALSE)
# st_write(pings_sf, "outputs/shp/pings_DRB_2024.shp", delete_dsn = TRUE, quiet = TRUE)
# - cpue_marea_*, NV_especies_cerco_* y eflalo: tablas por marea o especie, sin posición.

# =============================================================================
# PARTE A. GRILLA DE ESFUERZO Y CALADEROS PRINCIPALES
# =============================================================================

CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)

# --- Selección de artes ------------------------------------------------------
artes_sel <- c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS")
# artes_sel <- "DRB"
# artes_sel <- c("DRB", "HMD")

CV_NV <- CV_NV[LE_MET4 %in% artes_sel]

# --- Resolución de la grilla (grados) ----------------------------------------
# Valores admitidos por csquare.cod(): 1, 0.5, 0.1, 0.05, 0.01
# Con 0.05 se obtiene la misma grilla que en R/04 y en el ejercicio 06
res <- 0.05     # ~5 km
# res <- 0.1    # ~10 km
# res <- 0.01   # ~1 km

# =============================================================================
# FUNCIÓN C-SQUARE (copiada de R/04_effort_grid.R)
# Devuelve el código C-square (estándar ICES) de cada celda.
# No hace falta entenderla: basta con ejecutar el bloque para tenerla en memoria.
# =============================================================================
csquare.cod <- function(lon, lat, degrees) {
  if (length(lon) != length(lat))
    stop("length of longitude not equal to length of latitude")
  if (!degrees %in% c(10, 5, 1, 0.5, 0.1, 0.05, 0.01, 0.005, 0.001))
    stop("degrees not in range: c(10,5,1,0.5,0.1,0.05,0.01,0.005,0.001)")

  dims <- length(lon)
  quadrants <- array(NA,
    dim      = c(5, 6, dims),
    dimnames = list(
      c("globalQuadrant","intmQuadrant1","intmQuadrant2","intmQuadrant3","intmQuadrant4"),
      c("quadrantDigit","latDigit","lonDigit","latRemain","lonRemain","code"),
      seq_len(dims)
    )
  )

  quadrants["globalQuadrant","quadrantDigit",] <-
    4 - (((2 * floor(1 + (lon/200))) - 1) * ((2 * floor(1 + (lat/200))) + 1))
  quadrants["globalQuadrant","latDigit",] <- floor(abs(lat)/10)
  quadrants["globalQuadrant","lonDigit",] <- floor(abs(lon)/10)
  quadrants["globalQuadrant","latRemain",] <-
    round(abs(lat) - (quadrants["globalQuadrant","latDigit",] * 10), 7)
  quadrants["globalQuadrant","lonRemain",] <-
    round(abs(lon) - (quadrants["globalQuadrant","lonDigit",] * 10), 7)
  quadrants["globalQuadrant","code",] <-
    quadrants["globalQuadrant","quadrantDigit",] * 1000 +
    quadrants["globalQuadrant","latDigit",]      * 100  +
    quadrants["globalQuadrant","lonDigit",]

  for (q in 1:4) {
    prev <- if (q == 1) "globalQuadrant" else paste0("intmQuadrant", q-1)
    curr <- paste0("intmQuadrant", q)
    quadrants[curr,"quadrantDigit",] <-
      (2 * floor(quadrants[prev,"latRemain",] * 0.2)) +
      floor(quadrants[prev,"lonRemain",] * 0.2) + 1
    quadrants[curr,"latDigit",] <- floor(quadrants[prev,"latRemain",])
    quadrants[curr,"lonDigit",] <- floor(quadrants[prev,"lonRemain",])
    quadrants[curr,"latRemain",] <-
      round((quadrants[prev,"latRemain",] - quadrants[curr,"latDigit",]) * 10, 7)
    quadrants[curr,"lonRemain",] <-
      round((quadrants[prev,"lonRemain",] - quadrants[curr,"lonDigit",]) * 10, 7)
    quadrants[curr,"code",] <-
      quadrants[curr,"quadrantDigit",] * 100 +
      quadrants[curr,"latDigit",]      * 10  +
      quadrants[curr,"lonDigit",]
  }

  if (degrees == 10)
    return(quadrants["globalQuadrant","code",])
  if (degrees == 5)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","quadrantDigit",]))
  if (degrees == 1)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",]))
  if (degrees == 0.5)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","quadrantDigit",]))
  if (degrees == 0.1)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","code",]))
  if (degrees == 0.05)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","code",],":",
                  quadrants["intmQuadrant3","quadrantDigit",]))
  if (degrees == 0.01)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","code",],":",
                  quadrants["intmQuadrant3","code",]))
  if (degrees == 0.005)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","code",],":",
                  quadrants["intmQuadrant3","code",],":",
                  quadrants["intmQuadrant4","quadrantDigit",]))
  if (degrees == 0.001)
    return(paste0(quadrants["globalQuadrant","code",],":",
                  quadrants["intmQuadrant1","code",],":",
                  quadrants["intmQuadrant2","code",],":",
                  quadrants["intmQuadrant3","code",],":",
                  quadrants["intmQuadrant4","code",]))
}

# --- A1. Pings en estado de pesca (mismos límites que el script 04) ----------
limites <- data.table(
  LE_MET4 = c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"),
  v_min   = c(0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1),
  v_max   = c(1.0,   2.5,   3.0,   2.1,   2.1,   2.5,   2.5,    4.0,   2.0)
)

pesca <- CV_NV[limites, on = "LE_MET4", nomatch = NULL]
pesca <- pesca[SI_SPCA >= v_min & SI_SPCA <= v_max]
rm(CV_NV)

# Límite superior del intervalo entre pings (como en R/04)
dt_max_min <- 30
pesca <- pesca[SI_TDIFF <= dt_max_min * 60]

# --- A2. Celdas y código C-square a la resolución elegida --------------------
pesca[, lon_cel := floor(SI_LONG / res) * res + res / 2]
pesca[, lat_cel := floor(SI_LATI / res) * res + res / 2]

centroides <- unique(pesca[, .(lon_cel, lat_cel)])
centroides[, csq := csquare.cod(lon_cel, lat_cel, degrees = res)]
pesca[centroides, csq := i.csq, on = .(lon_cel, lat_cel)]

message(sprintf("Resolución %s°: %s celdas con pesca", res, nrow(centroides)))

# --- A3. Esfuerzo por celda × año × arte -------------------------------------
esfuerzo <- pesca[, .(horas_pesca = sum(SI_TDIFF, na.rm = TRUE) / 3600,
                      n_barcos    = uniqueN(VE_REF)),
                  by = .(lon_cel, lat_cel, csq, ANYO, LE_MET4)]
esfuerzo[, area_km2 := (res * 111.32) * (res * 111.32 * cos(lat_cel * pi / 180))]

# --- A4. Caladeros principales (CFG) acumulados 2021-2024 --------------------
# Misma lógica que 06_caladeros_principales.R, a la resolución elegida
# core_75 / core_90 = 1: la celda forma parte del caladero principal
cfg <- esfuerzo[, .(horas_pesca = sum(horas_pesca)),
                by = .(lon_cel, lat_cel, csq, LE_MET4, area_km2)]
setorder(cfg, LE_MET4, -horas_pesca)
cfg[, cum_prop := cumsum(horas_pesca) / sum(horas_pesca), by = LE_MET4]
cfg[, core_75 := as.integer(shift(cum_prop, 1, fill = 0) < 0.75), by = LE_MET4]
cfg[, core_90 := as.integer(shift(cum_prop, 1, fill = 0) < 0.90), by = LE_MET4]

cfg[, .(celdas = .N, celdas_75 = sum(core_75), celdas_90 = sum(core_90)), by = LE_MET4]

# --- A5. Caladeros principales por año ---------------------------------------
cfg_anual <- copy(esfuerzo[, .(lon_cel, lat_cel, csq, ANYO, LE_MET4, area_km2, horas_pesca)])
setorder(cfg_anual, LE_MET4, ANYO, -horas_pesca)
cfg_anual[, cum_prop := cumsum(horas_pesca) / sum(horas_pesca), by = .(LE_MET4, ANYO)]
cfg_anual[, core_75 := as.integer(shift(cum_prop, 1, fill = 0) < 0.75), by = .(LE_MET4, ANYO)]
cfg_anual[, core_90 := as.integer(shift(cum_prop, 1, fill = 0) < 0.90), by = .(LE_MET4, ANYO)]

# --- A6. Polígonos de celda --------------------------------------------------
# Cada centroide se convierte en un cuadrado de res × res grados.
# Nombres de columna de 10 caracteres como máximo
setnames(esfuerzo,  c("lon_cel", "lat_cel", "horas_pesca"), c("lon", "lat", "hrs_pesca"))
setnames(cfg,       c("lon_cel", "lat_cel", "horas_pesca"), c("lon", "lat", "hrs_pesca"))
setnames(cfg_anual, c("lon_cel", "lat_cel", "horas_pesca"), c("lon", "lat", "hrs_pesca"))

esf_sf <- st_as_sf(esfuerzo, coords = c("lon", "lat"), crs = crs, remove = FALSE)
esf_sf <- st_buffer(esf_sf, dist = res / 2, endCapStyle = "SQUARE")

cfg_sf <- st_as_sf(cfg, coords = c("lon", "lat"), crs = crs, remove = FALSE)
cfg_sf <- st_buffer(cfg_sf, dist = res / 2, endCapStyle = "SQUARE")

cfg_anual_sf <- st_as_sf(cfg_anual, coords = c("lon", "lat"), crs = crs, remove = FALSE)
cfg_anual_sf <- st_buffer(cfg_anual_sf, dist = res / 2, endCapStyle = "SQUARE")

# Comprobación visual: un arte, último año
ggplot() +
  geom_sf(data = esf_sf[esf_sf$LE_MET4 == artes_sel[1] & esf_sf$ANYO == max(esf_sf$ANYO), ],
          aes(fill = hrs_pesca), colour = NA) +
  scale_fill_viridis_c(trans = "log10") +
  labs(title = paste(artes_sel[1], "- resolución", res, "°")) +
  theme_bw()

# --- A7. Exportar a shapefile ------------------------------------------------
# La resolución va en el nombre del fichero, para no sobrescribir al cambiarla
st_write(esf_sf,       paste0("outputs/shp/esfuerzo_res", res, "_2021_2024.shp"),
         delete_dsn = TRUE, quiet = TRUE)
st_write(cfg_sf,       paste0("outputs/shp/cfg_res", res, "_2021_2024.shp"),
         delete_dsn = TRUE, quiet = TRUE)
st_write(cfg_anual_sf, paste0("outputs/shp/cfg_anual_res", res, "_2021_2024.shp"),
         delete_dsn = TRUE, quiet = TRUE)

# Opcional: solo las celdas del caladero principal (CFG 90 %)
# st_write(cfg_sf[cfg_sf$core_90 == 1, ], paste0("outputs/shp/cfg90_res", res, "_2021_2024.shp"),
#          delete_dsn = TRUE, quiet = TRUE)

# Alternativa: GeoPackage (un solo fichero con varias capas, sin el límite de
# 10 caracteres ni de 2 GB; QGIS y ArcGIS lo abren directamente)
# dir.create("outputs/gpkg", showWarnings = FALSE)
# gpkg <- paste0("outputs/gpkg/esfuerzo_res", res, "_2021_2024.gpkg")
# st_write(esf_sf, dsn = gpkg, layer = "esfuerzo", delete_layer = TRUE, quiet = TRUE)
# st_write(cfg_sf, dsn = gpkg, layer = "cfg",      delete_layer = TRUE, quiet = TRUE)
# st_layers(gpkg)

# =============================================================================
# PARTE B. OBJETOS GUARDADOS POR OTROS EJERCICIOS
# =============================================================================

# --- B1. Centro de gravedad por arte y año (07) ------------------------------
# Puntos, no celdas
cog <- read_fst("outputs/cog_2021_2024.fst", as.data.table = TRUE)
setnames(cog, "horas_pesca", "hrs_pesca")

cog_sf <- st_as_sf(cog, coords = c("lon_cog", "lat_cog"), crs = crs, remove = FALSE)

st_write(cog_sf, "outputs/shp/cog_2021_2024.shp", delete_dsn = TRUE, quiet = TRUE)

# --- B2. CPUE por celda de un arte y una o varias especies (05) -------------
# El 05 guarda un fichero por arte y especies elegidas (celdas de 0.05°);
# con varias especies, la columna FAO indica a cuál corresponde cada fila
list.files("outputs", pattern = "^cpue_celda_")

arte_sel    <- "OTB"
especie_sel <- "HKE"              # las mismas que en el 05
# especie_sel <- c("HKE", "DPS")
esp_tag     <- paste(especie_sel, collapse = "-")
res_cpue    <- 0.05   # resolución usada en el 05

cpue_celda <- read_fst(paste0("outputs/cpue_celda_", arte_sel, "_", esp_tag, "_2021_2024.fst"),
                       as.data.table = TRUE)
setnames(cpue_celda, c("lon_cel", "lat_cel", "horas_pesca"), c("lon", "lat", "hrs_pesca"))

cpue_sf <- st_as_sf(cpue_celda, coords = c("lon", "lat"), crs = crs, remove = FALSE)
cpue_sf <- st_buffer(cpue_sf, dist = res_cpue / 2, endCapStyle = "SQUARE")

st_write(cpue_sf, paste0("outputs/shp/cpue_celda_", arte_sel, "_", esp_tag, "_2021_2024.shp"),
         delete_dsn = TRUE, quiet = TRUE)

# =============================================================================
# COMPROBACIÓN
# =============================================================================
list.files("outputs/shp", pattern = "\\.shp$")

# Leer uno de vuelta y ver nombres de columna y CRS
prueba <- st_read(paste0("outputs/shp/esfuerzo_res", res, "_2021_2024.shp"), quiet = TRUE)
names(prueba)
st_crs(prueba)$epsg
