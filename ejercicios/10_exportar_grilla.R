# =============================================================================
# 10_exportar_grilla.R
# Construye la grilla de esfuerzo a la resolución que se elija, con código
# C-square, calcula los caladeros principales (CFG 75 % y 90 %) y exporta
# todo a GeoPackage, para QGIS o entrega en formato WGSFD
# Independiente del script 04: parte de los pings con arte del script 03
# Correr después de R/03_join_CV_NV.R
# Basado en HUMUH/R/04_effort_grid.R y HUMUH/R/09_export_shp.R
# =============================================================================

library(data.table)
library(fst)
library(sf)
library(ggplot2)

CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)

# --- Selección de artes ------------------------------------------------------
artes_sel <- c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS")
# artes_sel <- "DRB"
# artes_sel <- c("DRB", "HMD")

CV_NV <- CV_NV[LE_MET4 %in% artes_sel]

# --- Resolución de la grilla (grados) ----------------------------------------
# Valores admitidos por csquare.cod(): 1, 0.5, 0.1, 0.05, 0.01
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

# --- 1. Pings en estado de pesca (mismos límites que el script 04) -----------
limites <- data.table(
  LE_MET4 = c("DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"),
  v_min   = c(0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1),
  v_max   = c(1.0,   2.5,   0.3,   2.1,   2.1,   2.5,   2.5,    4.5,   1.6)
)

pesca <- CV_NV[limites, on = "LE_MET4", nomatch = NULL]
pesca <- pesca[SI_SPCA >= v_min & SI_SPCA <= v_max]

# --- 2. Celdas y código C-square a la resolución elegida ---------------------
pesca[, lon_cel := floor(SI_LONG / res) * res + res / 2]
pesca[, lat_cel := floor(SI_LATI / res) * res + res / 2]

centroides <- unique(pesca[, .(lon_cel, lat_cel)])
centroides[, csq := csquare.cod(lon_cel, lat_cel, degrees = res)]
pesca[centroides, csq := i.csq, on = .(lon_cel, lat_cel)]

message(sprintf("Resolución %s°: %s celdas con pesca", res, nrow(centroides)))

# --- 3. Esfuerzo por celda × año × arte --------------------------------------
esfuerzo <- pesca[, .(horas_pesca = sum(SI_TDIFF, na.rm = TRUE) / 3600,
                      n_barcos    = uniqueN(VE_REF)),
                  by = .(lon_cel, lat_cel, csq, ANYO, LE_MET4)]
esfuerzo[, res_grados := res]

# --- 4. Caladeros principales (CFG) acumulados 2021-2024 ---------------------
# Misma lógica que 06_caladeros_principales.R, a la resolución elegida
cfg <- esfuerzo[, .(horas_pesca = sum(horas_pesca)),
                by = .(lon_cel, lat_cel, csq, LE_MET4)]
setorder(cfg, LE_MET4, -horas_pesca)
cfg[, cum_prop := cumsum(horas_pesca) / sum(horas_pesca), by = LE_MET4]
cfg[, core_75 := as.integer(shift(cum_prop, 1, fill = 0) < 0.75), by = LE_MET4]
cfg[, core_90 := as.integer(shift(cum_prop, 1, fill = 0) < 0.90), by = LE_MET4]
cfg[, res_grados := res]

cfg[, .(celdas = .N, celdas_75 = sum(core_75), celdas_90 = sum(core_90)), by = LE_MET4]

# --- 5. Polígonos de celda ---------------------------------------------------
# Cada centroide se convierte en un cuadrado de res × res grados
sf_use_s2(FALSE)   # cuadrados en grados (geometría plana)

esf_sf <- st_as_sf(esfuerzo, coords = c("lon_cel", "lat_cel"), crs = 4326, remove = FALSE)
esf_sf <- st_buffer(esf_sf, dist = res / 2, endCapStyle = "SQUARE")

cfg_sf <- st_as_sf(cfg, coords = c("lon_cel", "lat_cel"), crs = 4326, remove = FALSE)
cfg_sf <- st_buffer(cfg_sf, dist = res / 2, endCapStyle = "SQUARE")

# Comprobación visual: un arte, último año
ggplot() +
  geom_sf(data = esf_sf[esf_sf$LE_MET4 == artes_sel[1] & esf_sf$ANYO == max(esf_sf$ANYO), ],
          aes(fill = horas_pesca), colour = NA) +
  scale_fill_viridis_c(trans = "log10") +
  labs(title = paste(artes_sel[1], "- resolución", res, "°")) +
  theme_bw()

# --- 6. Exportar a GeoPackage ------------------------------------------------
# Un fichero por resolución, con dos capas: esfuerzo (celda × año × arte) y cfg
dir.create("outputs/gpkg", showWarnings = FALSE, recursive = TRUE)
gpkg <- paste0("outputs/gpkg/esfuerzo_res", res, "_2021_2024.gpkg")

st_write(esf_sf, dsn = gpkg, layer = "esfuerzo", delete_layer = TRUE, quiet = TRUE)
st_write(cfg_sf, dsn = gpkg, layer = "cfg",      delete_layer = TRUE, quiet = TRUE)

st_layers(gpkg)

# --- 7. (Opcional) Exportar a shapefile --------------------------------------
# En shapefile los nombres de columna se cortan a 10 caracteres
# (horas_pesca → horas_pesc). Descomenta para exportar:
# st_write(esf_sf, paste0("outputs/gpkg/esfuerzo_res", res, "_2021_2024.shp"), delete_dsn = TRUE, quiet = TRUE)
# st_write(cfg_sf, paste0("outputs/gpkg/cfg_res", res, "_2021_2024.shp"),      delete_dsn = TRUE, quiet = TRUE)
