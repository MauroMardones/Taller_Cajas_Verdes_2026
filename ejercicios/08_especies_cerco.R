# =============================================================================
# 08_especies_cerco.R
# Composición de la captura del cerco (PS) y distribución espacio-temporal
# de las especies acompañantes (todo lo que no es sardina)
# Correr después de R/04_effort_grid.R
# =============================================================================

library(data.table)
library(fst)
library(readxl)
library(ggplot2)
library(sf)
library(rnaturalearth)

dir.create("figs", showWarnings = FALSE)

# --- 1. Notas de venta: una fila por especie y marea -------------------------
# ¿Por qué se vuelven a leer los xlsx?
# El script 03 lee las notas de venta con una fila por especie y marea (NV_all),
# pero las colapsa a una fila por marea (arte dominante, kilos y euros totales)
# antes del cruce. Lo que guarda es CV_NV, sin las columnas FAO ni NOMBRE_ESPECIE.
# Aquí necesitamos las especies, así que se leen de nuevo las notas brutas.
# Las cajas verdes NO se releen: los pings salen de CV_NV_2021_2024_ZE.fst (03).
# Se leen todos los .xlsx de la carpeta, sin importar cómo se llamen
ficheros_nv <- list.files("data/raw/notas_venta", pattern = "^[^~].*\\.xlsx$", full.names = TRUE)
ficheros_nv

lista_nv <- vector("list", length(ficheros_nv))
for (i in seq_along(ficheros_nv)) {
  lista_nv[[i]] <- as.data.table(read_xlsx(ficheros_nv[i]))
}
NV <- rbindlist(lista_nv, use.names = TRUE, fill = TRUE)

setnames(NV, "ID_UDPROD", "VE_REF")
NV[, FECHAVENTA := as.Date(FECHAVENTA)]
NV[, FT_REF := paste0(VE_REF, "_", format(FECHAVENTA, "%Y_%m_%d"))]

# --- 2. Mareas de cerco ------------------------------------------------------
# Mareas asignadas a PS en el script 03 (arte dominante por kilos)
CV_NV <- read_fst("outputs/CV_NV_2021_2024_ZE.fst", as.data.table = TRUE)

mareas_ps <- unique(CV_NV[LE_MET4 == "PS", FT_REF])
NV_ps     <- NV[FT_REF %in% mareas_ps]

NV_ps[, ANYO := year(FECHAVENTA)]
NV_ps[, MES  := month(FECHAVENTA)]
NV_ps[, tipo := fifelse(FAO == "PIL", "sardina", "acompañante")]

# Base de notas de venta del cerco (una fila por especie y marea)
write_fst(NV_ps, "outputs/NV_especies_cerco_2021_2024.fst", compress = 75)

length(mareas_ps)
NV_ps[, .(kg = sum(TOTAL_KILOS), mareas = uniqueN(FT_REF)), by = .(FAO, NOMBRE_ESPECIE, tipo)]

# --- 3. Composición de la captura --------------------------------------------
# Por año
comp_anual <- NV_ps[, .(kg = sum(TOTAL_KILOS)), by = .(ANYO, NOMBRE_ESPECIE)]
comp_anual[, pct := round(100 * kg / sum(kg), 1), by = ANYO]
dcast(comp_anual, NOMBRE_ESPECIE ~ ANYO, value.var = "pct")

# Resumen por especie y año: toneladas, miles de euros, precio medio y mareas
NV_ps[, .(toneladas = round(sum(TOTAL_KILOS) / 1000, 1),
          miles_eur = round(sum(TOTAL_EUROS) / 1000, 1),
          eur_kg    = round(sum(TOTAL_EUROS) / sum(TOTAL_KILOS), 2),
          mareas    = uniqueN(FT_REF)),
      by = .(NOMBRE_ESPECIE, ANYO)][order(NOMBRE_ESPECIE, ANYO)]

ggplot(comp_anual, aes(factor(ANYO), kg / 1000, fill = NOMBRE_ESPECIE)) +
  geom_col() +
  labs(x = "Año", y = "Toneladas", fill = "Especie") +
  theme_bw()

# Por mes (todos los años juntos)
comp_mes <- NV_ps[, .(kg = sum(TOTAL_KILOS)), by = .(MES, NOMBRE_ESPECIE)]
comp_mes[, pct := 100 * kg / sum(kg), by = MES]

ggplot(comp_mes, aes(factor(MES), pct, fill = NOMBRE_ESPECIE)) +
  geom_col() +
  labs(x = "Mes", y = "% de la captura (kg)", fill = "Especie") +
  theme_bw()

# --- 4. Frecuencia de aparición de las acompañantes --------------------------
# % de mareas de cerco en que aparece cada especie acompañante
mareas_anio <- NV_ps[, .(n_mareas = uniqueN(FT_REF)), by = ANYO]

frec <- NV_ps[tipo == "acompañante", .(mareas = uniqueN(FT_REF)), by = .(ANYO, NOMBRE_ESPECIE)]
frec <- merge(frec, mareas_anio, by = "ANYO")
frec[, pct_mareas := round(100 * mareas / n_mareas, 1)]
dcast(frec, NOMBRE_ESPECIE ~ ANYO, value.var = "pct_mareas")

# --- 5. Reparto de la captura y del valor entre los pings de pesca -----------
# Los kg y los euros de cada especie en una marea se reparten entre los pings
# en estado de pesca de esa marea
pings_ps <- CV_NV[LE_MET4 == "PS" & SI_SPCA >= 0.1 & SI_SPCA <= 2.0]

# a) Proporcional al tiempo de pesca de cada ping (SI_TDIFF)
pings_ps[, peso := SI_TDIFF / sum(SI_TDIFF), by = FT_REF]

# b) A partes iguales entre los pings de pesca (splitAmongPings de VMStools)
# pings_ps[, peso := 1 / .N, by = FT_REF]

res <- 0.05
pings_ps[, lon_cel := floor(SI_LONG / res) * res + res / 2]
pings_ps[, lat_cel := floor(SI_LATI / res) * res + res / 2]

# kg y euros por marea y especie, en una sola tabla
venta_marea <- NV_ps[, .(kg = sum(TOTAL_KILOS), euros = sum(TOTAL_EUROS)),
                     by = .(FT_REF, NOMBRE_ESPECIE, tipo)]

pings_venta <- merge(pings_ps[, .(FT_REF, ANYO, lon_cel, lat_cel, peso)],
                     venta_marea, by = "FT_REF", allow.cartesian = TRUE)
pings_venta[, `:=`(kg_ping = kg * peso, euros_ping = euros * peso)]

# Comprobación: kg y euros repartidos frente a vendidos
# (la diferencia son mareas sin ningún ping en estado de pesca)
data.table(variable   = c("kg", "euros"),
           vendidos   = c(sum(NV_ps$TOTAL_KILOS), sum(NV_ps$TOTAL_EUROS)),
           repartidos = c(sum(pings_venta$kg_ping), sum(pings_venta$euros_ping)))

# Por celda, año y especie. El precio medio (€/kg) es euros / kg de la celda,
# es decir, la media de los precios de las mareas ponderada por los kg
captura_celda <- pings_venta[, .(kg = sum(kg_ping), euros = sum(euros_ping)),
                             by = .(lon_cel, lat_cel, ANYO, NOMBRE_ESPECIE, tipo)]
captura_celda[, precio := euros / kg]

# Resumen espacial por especie y año: celdas con captura, toneladas repartidas,
# toneladas en la mejor celda y rango del precio medio por celda (€/kg)
captura_celda[, .(celdas      = .N,
                  toneladas   = round(sum(kg) / 1000, 1),
                  t_celda_max = round(max(kg) / 1000, 1),
                  precio_min  = round(min(precio), 2),
                  precio_med  = round(sum(euros) / sum(kg), 2),
                  precio_max  = round(max(precio), 2)),
              by = .(NOMBRE_ESPECIE, ANYO)][order(NOMBRE_ESPECIE, ANYO)]

# --- 6. Mapas de captura, valor y precio por especie --------------------------
# scale = "large" (1:10 M) es la más fina; requiere rnaturalearthhires
costa <- ne_countries(scale = "large", country = c("Spain", "Portugal"),
                      returnclass = "sf")

lim_lon <- range(captura_celda$lon_cel) + c(-0.1, 0.1)
lim_lat <- range(captura_celda$lat_cel) + c(-0.1, 0.1)

# Cambia la especie y vuelve a correr el bloque
unique(captura_celda$NOMBRE_ESPECIE)
especie <- "BOQUERON"

# kg y euros por celda tienen colas muy largas: se representan en escala log10
hist(captura_celda[NOMBRE_ESPECIE == especie, kg], breaks = 50,
     main = especie, xlab = "kg por celda y año")

# Captura (kg)
p_kg <- ggplot() +
  geom_tile(data = captura_celda[NOMBRE_ESPECIE == especie],
            aes(lon_cel, lat_cel, fill = kg),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "kg") +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("Cerco -", especie, "- captura"), x = NULL, y = NULL) +
  theme_bw()
p_kg

ggsave(paste0("figs/cerco_kg_", especie, ".png"), p_kg, width = 10, height = 8, dpi = 200)

# Valor de la venta (euros)
p_euros <- ggplot() +
  geom_tile(data = captura_celda[NOMBRE_ESPECIE == especie],
            aes(lon_cel, lat_cel, fill = euros),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(trans = "log10", name = "€") +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("Cerco -", especie, "- valor de la venta"), x = NULL, y = NULL) +
  theme_bw()
p_euros

ggsave(paste0("figs/cerco_euros_", especie, ".png"), p_euros, width = 10, height = 8, dpi = 200)

# Precio medio (€/kg): escala lineal, el rango es estrecho
p_precio <- ggplot() +
  geom_tile(data = captura_celda[NOMBRE_ESPECIE == especie],
            aes(lon_cel, lat_cel, fill = precio),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(name = "€/kg") +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = paste("Cerco -", especie, "- precio medio"), x = NULL, y = NULL) +
  theme_bw()
p_precio

ggsave(paste0("figs/cerco_precio_", especie, ".png"), p_precio, width = 10, height = 8, dpi = 200)

# --- 7. Proporción de acompañantes por celda ---------------------------------
prop_celda <- captura_celda[, .(kg_total = sum(kg),
                                kg_acomp = sum(kg[tipo == "acompañante"])),
                            by = .(lon_cel, lat_cel, ANYO)]
prop_celda[, pct_acomp := 100 * kg_acomp / kg_total]

p_prop <- ggplot() +
  geom_tile(data = prop_celda, aes(lon_cel, lat_cel, fill = pct_acomp),
            width = res, height = res) +
  geom_sf(data = costa, fill = "grey85", colour = "grey50") +
  scale_fill_viridis_c(name = "% acompañantes", limits = c(0, 100)) +
  facet_wrap(~ ANYO) +
  coord_sf(xlim = lim_lon, ylim = lim_lat) +
  labs(title = "Cerco - % de especies acompañantes (kg)", x = NULL, y = NULL) +
  theme_bw()
p_prop

ggsave("figs/cerco_pct_acompanantes.png", p_prop, width = 10, height = 8, dpi = 200)

# --- 8. Serie mensual de las acompañantes ------------------------------------
serie <- NV_ps[, .(kg = sum(TOTAL_KILOS)), by = .(ANYO, MES, NOMBRE_ESPECIE, tipo)]
serie[, pct := 100 * kg / sum(kg), by = .(ANYO, MES)]
serie[, fecha := as.Date(paste(ANYO, MES, 1, sep = "-"))]

ggplot(serie[tipo == "acompañante"], aes(fecha, pct, colour = NOMBRE_ESPECIE)) +
  geom_line() +
  geom_point(size = 1) +
  labs(x = NULL, y = "% de la captura mensual (kg)", colour = "Especie") +
  theme_bw()



