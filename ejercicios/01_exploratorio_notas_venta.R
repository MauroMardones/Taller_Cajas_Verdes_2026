# =============================================================================
# 01_exploratorio_notas_venta.R
# Análisis exploratorio de las notas de venta (antes del cruce)
# Lee los xlsx de data/raw/notas_venta/: se puede correr en cualquier momento
# =============================================================================

library(data.table)
library(readxl)
library(ggplot2)
library(fst)

# --- 0. Formato ICES (eflalo) ------------------------------------------------
# El 03 guarda además una copia con los códigos ICES (eflalo), una fila por marea:
#   VE_REF, FT_REF (VE_REF + aammdd), FT_LHAR, FT_LDAT, LE_GEAR, LE_MET,
#   LE_KG_<FAO>, LE_EURO_<FAO> (capturas y valor por especie en columnas)
# Requiere haber corrido R/03_join_CV_NV.R; el resto del script no lo necesita.
if (file.exists("outputs/eflalo_ICES_2021_2024.fst")) {
  eflalo <- read_fst("outputs/eflalo_ICES_2021_2024.fst", as.data.table = TRUE)
  print(names(eflalo))
  print(head(eflalo[, 1:8]))
  print(range(nchar(eflalo$FT_REF)))                 # ICES: máximo 20 caracteres
  print(eflalo[, .N, by = LE_GEAR])                  # mareas por arte
  print(colSums(eflalo[, grep("^LE_KG_", names(eflalo)), with = FALSE]))   # kg por especie
  rm(eflalo)
} else {
  message("Falta outputs/eflalo_ICES_2021_2024.fst: corre antes R/03_join_CV_NV.R")
}

# --- 1. Lectura: todos los .xlsx de la carpeta -------------------------------
ficheros_nv <- list.files("data/raw/notas_venta", pattern = "^[^~].*\\.xlsx$", full.names = TRUE)
ficheros_nv

lista_nv <- vector("list", length(ficheros_nv))
for (i in seq_along(ficheros_nv)) {
  lista_nv[[i]] <- as.data.table(read_xlsx(ficheros_nv[i]))
}
NV <- rbindlist(lista_nv, use.names = TRUE, fill = TRUE)

NV[, FECHAVENTA := as.Date(FECHAVENTA)]
NV[, ANYO := year(FECHAVENTA)]
NV[, FT_REF := paste0(ID_UDPROD, "_", format(FECHAVENTA, "%Y_%m_%d"))]

# --- 2. Estructura -----------------------------------------------------------
dim(NV)
str(NV)
head(NV)
NV[, .(desde = min(FECHAVENTA), hasta = max(FECHAVENTA))]

# --- 3. Líneas, barcos y mareas por año --------------------------------------
NV[, .(lineas = .N,
       barcos = uniqueN(ID_UDPROD),
       mareas = uniqueN(FT_REF)),
   by = ANYO][order(ANYO)]

# Barcos (nombre) por año: nº de mareas con venta de cada barco en cada año
mareas_barco_anio <- NV[, .(mareas = uniqueN(FT_REF)), by = .(NOMBRE_UDPROD, ANYO)]
dcast(mareas_barco_anio, NOMBRE_UDPROD ~ ANYO, value.var = "mareas", fill = 0)

# Barcos (nombre) por mes: nº de mareas con venta de cada barco en cada mes
NV[, MES := month(FECHAVENTA)]
mareas_barco_mes <- NV[, .(mareas = uniqueN(FT_REF)), by = .(NOMBRE_UDPROD, MES)]
dcast(mareas_barco_mes, NOMBRE_UDPROD ~ MES, value.var = "mareas", fill = 0)   # todos los años juntos

# Un año concreto: cambia el año y vuelve a correr
anio <- 2024
dcast(NV[ANYO == anio, .(mareas = uniqueN(FT_REF)), by = .(NOMBRE_UDPROD, MES)],
      NOMBRE_UDPROD ~ MES, value.var = "mareas", fill = 0)

# Nº de barcos con venta por mes y año
dcast(NV[, .(barcos = uniqueN(ID_UDPROD)), by = .(ANYO, MES)],
      MES ~ ANYO, value.var = "barcos", fill = 0)

# Líneas (especies) por marea
NV[, .(n_lineas = .N), by = FT_REF][, .N, by = n_lineas][order(n_lineas)]

# --- 4. Artes declarados (texto de la Junta) ---------------------------------
NV[, .(lineas = .N, mareas = uniqueN(FT_REF), barcos = uniqueN(ID_UDPROD)),
   by = ARTE][order(-mareas)]

# Barcos operando por arte y año (uniqueN cuenta barcos distintos)
barcos_arte <- NV[, .(n_barcos = uniqueN(ID_UDPROD)), by = .(ANYO, ARTE)]
dcast(barcos_arte, ARTE ~ ANYO, value.var = "n_barcos", fill = 0)

ggplot(barcos_arte, aes(factor(ANYO), n_barcos, fill = ARTE)) +
  geom_col(position = "dodge") +
  labs(x = "Año", y = "Barcos operando", fill = "Arte") +
  theme_bw()

# Barcos con más de un arte declarado en el año
NV[, .(n_artes = uniqueN(ARTE)), by = .(ANYO, ID_UDPROD)][, .N, by = .(ANYO, n_artes)][order(ANYO, n_artes)]

# Mareas con más de un arte declarado
NV[, .(n_artes = uniqueN(ARTE)), by = FT_REF][, .N, by = n_artes]

# --- 5. Especies -------------------------------------------------------------
NV[, .(toneladas = round(sum(TOTAL_KILOS) / 1000, 1),
       mareas    = uniqueN(FT_REF)),
   by = .(FAO, NOMBRE_ESPECIE)][order(-toneladas)]

# Especies por arte
dcast(NV[, .(t = round(sum(TOTAL_KILOS) / 1000, 1)), by = .(ARTE, NOMBRE_ESPECIE)],
      NOMBRE_ESPECIE ~ ARTE, value.var = "t", fill = 0)

# --- 6. Kilos y euros por año y arte -----------------------------------------
kg_arte <- NV[, .(toneladas   = sum(TOTAL_KILOS) / 1000,
                  miles_euros = sum(TOTAL_EUROS) / 1000),
              by = .(ANYO, ARTE)]
kg_arte[order(ARTE, ANYO)]

ggplot(kg_arte, aes(factor(ANYO), miles_euros, fill = ARTE)) +
  geom_col() +
  labs(x = "Año", y = "Miles de euros", fill = "Arte") +
  theme_bw()

# --- 7. Precio medio por especie (€/kg) --------------------------------------
NV[, .(precio_medio = round(sum(TOTAL_EUROS) / sum(TOTAL_KILOS), 2)),
   by = .(NOMBRE_ESPECIE, ANYO)][order(NOMBRE_ESPECIE, ANYO)]



# --- 8. Ventas por mes -------------------------------------------------------
NV[, MES := month(FECHAVENTA)]
mareas_mes <- NV[, .(mareas = uniqueN(FT_REF)), by = .(ANYO, MES)]

ggplot(mareas_mes, aes(MES, mareas, colour = factor(ANYO))) +
  geom_line() +
  geom_point() +
  scale_x_continuous(breaks = 1:12) +
  labs(x = "Mes", y = "Mareas con venta", colour = "Año") +
  theme_bw()
