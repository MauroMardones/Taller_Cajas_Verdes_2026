# =============================================================================
# 02_exploratorio_cajas_verdes.R
# Análisis exploratorio de las cajas verdes (antes del cruce con notas de venta)
# Correr después de R/02_format_CV.R
# =============================================================================

library(data.table)
library(fst)
library(ggplot2)
library(sf)
library(rnaturalearth)

CV <- read_fst("outputs/CV_2021_2024_ZE_fmt.fst", as.data.table = TRUE)

# --- 0. Formato ICES (tacsat) ------------------------------------------------
# El 02 guarda además una copia con los códigos ICES (tacsat):
#   VE_REF, SI_LATI, SI_LONG, SI_DATE (DD/MM/YYYY), SI_TIME (HH:MM, UTC), SI_SP, SI_HE
tacsat <- read_fst("outputs/tacsat_ICES_2021_2024.fst", as.data.table = TRUE)
names(tacsat)
head(tacsat)
str(tacsat)

# Equivalencia con el flujo del taller: misma fila, hora local frente a UTC
# (diferencia de 1 h en invierno y 2 h en verano)
cbind(CV[1:5, .(VE_REF, hora_local = format(SI_TIMESTAMP, "%d/%m/%Y %H:%M"))],
      tacsat[1:5, .(SI_DATE, SI_TIME_UTC = SI_TIME)])
rm(tacsat)

# --- 1. Estructura -----------------------------------------------------------
dim(CV)
str(CV)
head(CV)
CV[, .(desde = min(SI_TIMESTAMP), hasta = max(SI_TIMESTAMP))]

# --- 2. Pings, barcos y mareas por año ---------------------------------------
CV[, .(pings  = .N,
       barcos = uniqueN(VE_REF),
       mareas = uniqueN(FT_REF)),
   by = ANYO][order(ANYO)]

# --- 3. Pings y mareas por barco ---------------------------------------------
por_barco <- CV[, .(pings = .N, mareas = uniqueN(FT_REF)), by = VE_REF][order(-mareas)]
por_barco
summary(por_barco$mareas)

ggplot(por_barco, aes(mareas)) +
  geom_histogram(bins = 20) +
  labs(x = "Mareas por barco (2021-2024)", y = "Barcos") +
  theme_bw()

# --- 4. Pings por mes --------------------------------------------------------
CV[, MES := month(SI_TIMESTAMP)]
pings_mes <- CV[, .(pings = .N), by = .(ANYO, MES)]
dcast(pings_mes, MES ~ ANYO, value.var = "pings")

ggplot(pings_mes, aes(MES, pings, colour = factor(ANYO))) +
  geom_line() +
  geom_point() +
  scale_x_continuous(breaks = 1:12) +
  labs(x = "Mes", y = "Pings", colour = "Año") +
  theme_bw()

# Barcos operando por mes (barcos distintos con al menos un ping fuera de puerto)
# Las cajas verdes no traen el arte: el recuento por arte se hace con las notas
# de venta (01_exploratorio_notas_venta.R) o tras el cruce (03_exploratorio_cruce.R)
barcos_mes <- CV[EN_PUERTO == 0, .(n_barcos = uniqueN(VE_REF)), by = .(ANYO, MES)]
dcast(barcos_mes, MES ~ ANYO, value.var = "n_barcos", fill = 0)

ggplot(barcos_mes, aes(MES, n_barcos, colour = factor(ANYO))) +
  geom_line() +
  geom_point() +
  scale_x_continuous(breaks = 1:12) +
  labs(x = "Mes", y = "Barcos operando", colour = "Año") +
  theme_bw()

# --- 5. Pings en puerto ------------------------------------------------------
CV[, .N, by = EN_PUERTO]
CV[, .(pct_puerto = round(100 * mean(EN_PUERTO == 1), 1)), by = ANYO][order(ANYO)]

# --- 6. Intervalo entre pings (SI_TDIFF, segundos) ---------------------------
# Pings sin intervalo o sin velocidad calculada (deberían ser 0 tras el paso 8 del 02)
CV[, .(na_tdiff = sum(is.na(SI_TDIFF)), na_spca = sum(is.na(SI_SPCA)),
       na_cog = sum(is.na(SI_COG)), na_time = sum(is.na(SI_TIMESTAMP)))]

CV[, quantile(SI_TDIFF, c(0.05, 0.25, 0.5, 0.75, 0.95), na.rm = TRUE)]
CV[, .(pct_menor_1min  = round(100 * mean(SI_TDIFF < 60, na.rm = TRUE), 2),
       pct_mayor_10min = round(100 * mean(SI_TDIFF > 600, na.rm = TRUE), 2))]

ggplot(CV[SI_TDIFF < 450], aes(SI_TDIFF)) +
  geom_histogram(binwidth = 5) +
  scale_y_log10() +
  labs(x = "SI_TDIFF (s)", y = "Pings (escala log)") +
  theme_bw()

# --- 7. Velocidad reportada (SI_SP) y calculada (SI_SPCA) --------------------
CV[, .(SI_SP   = round(quantile(SI_SP,   c(0.5, 0.95, 0.99), na.rm = TRUE), 2),
       SI_SPCA = round(quantile(SI_SPCA, c(0.5, 0.95, 0.99), na.rm = TRUE), 2))]

# Pings con velocidad calculada irreal: ¿qué intervalo tienen?
CV[SI_SPCA > 15, .N]
CV[SI_SPCA > 15][order(-SI_SPCA)][1:10, .(VE_REF, SI_TIMESTAMP, SI_SP, SI_SPCA, SI_TDIFF)]

ggplot(CV[EN_PUERTO == 0 & SI_SPCA < 14], aes(SI_SPCA)) +
  geom_histogram(binwidth = 0.25) +
  labs(x = "SI_SPCA (nudos)", y = "Pings fuera de puerto") +
  theme_bw()

# --- 8. Posiciones de un día cualquiera --------------------------------------
dia <- as.Date("2023-03-15")

pos_dia <- CV[as.Date(SI_TIMESTAMP, tz = "Europe/Madrid") == dia]

# Línea de costa (scale = "large" requiere rnaturalearthhires, ver R/00_paquetes.R)
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

ggplot() +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  geom_point(data = pos_dia, aes(SI_LONG, SI_LATI, colour = VE_REF), size = 0.3) +
  coord_sf(xlim = range(pos_dia$SI_LONG) + c(-0.1, 0.1),
           ylim = range(pos_dia$SI_LATI) + c(-0.1, 0.1)) +
  labs(title = dia, x = NULL, y = NULL) +
  theme_bw() +
  theme(legend.position = "none")

