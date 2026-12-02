# =============================================================================
# 02_format_CV.py
# Formateo de datos CV 2021-2024
# - Eliminar pings en puerto (polígonos de puertos, shp)
# - Código CFR desde CFPO
# - Timestamp
# - Velocidad recalculada (Haversine)
# - Rumbo COG
# - Columnas auxiliares estandarizadas
# Equivale a R/02_format_CV.R. Salida en outputs/python/ (parquet)
# =============================================================================

import numpy as np
import pandas as pd
import geopandas as gpd
import matplotlib.pyplot as plt
from pyproj import Geod

CV_all = pd.read_parquet("outputs/python/CV_2021_2024_ZE.parquet")

# --- 1. Renombrar columna con caracteres especiales -------------------------
# (el 01 ya la renombra; esto cubre ficheros con otra variante del nombre)
en_puerto_col = [c for c in CV_all.columns if "PUERTO" in c.upper()]
if en_puerto_col:
    CV_all = CV_all.rename(columns={en_puerto_col[0]: "EN_PUERTO"})

# --- 1b. Eliminar pings en puerto con los polígonos de puertos (shp) ---------
# Capas de puertos (Puertos del Estado y APPA) en data/shp_puertos/, en ETRS89 UTM 30N.
# Cada puerto se convierte en su envolvente convexa, que incluye la dársena.
puertos_estado = gpd.read_file("data/shp_puertos/PuertosInteresEstado_ETRS89.shp")
puertos_appa   = gpd.read_file("data/shp_puertos/PuertosAPPA_ETRS89.shp")
print(puertos_estado.crs, puertos_appa.crs)

puertos = pd.concat([puertos_appa[["Nombre", "geometry"]],
                     puertos_estado[["Nombre", "geometry"]]], ignore_index=True)
puertos = puertos.to_crs(4258)       # ETRS89 geográficas, como las cajas verdes
del puertos_estado, puertos_appa

puertos = puertos.dissolve(by="Nombre").reset_index()   # une los polígonos de cada puerto
puertos["geometry"] = puertos.convex_hull                # envolvente convexa

# Comprobar un puerto
puertos[puertos["Nombre"] == "Puerto de Isla Cristina"].plot(color="black")
plt.show()

# Pings como puntos (solo las coordenadas, para no duplicar toda la tabla)
pts = gpd.GeoDataFrame(geometry=gpd.points_from_xy(CV_all["LONGITUD"], CV_all["LATITUD"]),
                       crs=4258, index=CV_all.index)
dentro = gpd.sjoin(pts, puertos[["geometry"]], how="inner", predicate="within")
CV_all["EN_PUERTO_SHP"] = CV_all.index.isin(dentro.index)
del pts, dentro

# Comparación con la columna de la caja (EN_PUERTO)
print(pd.crosstab(CV_all["EN_PUERTO"], CV_all["EN_PUERTO_SHP"]))

print(f"Filas iniciales: {len(CV_all):,}")
CV_all = CV_all[~CV_all["EN_PUERTO_SHP"]].drop(columns="EN_PUERTO_SHP")
print(f"Pings en puerto eliminados, quedan: {len(CV_all):,}")

# --- 2. Eliminar duplicados --------------------------------------------------
print("Eliminando duplicados...")
n_antes = len(CV_all)
CV_all = CV_all.drop_duplicates()
print(f"  Filas eliminadas: {n_antes - len(CV_all):,}")

# --- 3. Código CFR desde CFPO -----------------------------------------------
# Formato: "ESP" + ceros hasta 9 dígitos + CFPO → 12 caracteres
print("Creando VE_REF (CFR)...")
CV_all["VE_REF"] = "ESP" + CV_all["CFPO"].astype(str).str.zfill(9)
CV_all = CV_all.drop(columns="CFPO")

# --- 4. Timestamp ------------------------------------------------------------
print("Creando SI_TIMESTAMP...")
# Hora local de Madrid. Las horas que no existen (cambio de hora de marzo)
# quedan como NaT, igual que en R; en las repetidas (octubre) se toma la de verano
CV_all["SI_TIMESTAMP"] = (
    pd.to_datetime(CV_all["FECHA"] + " " + CV_all["HORA"], format="%d/%m/%Y %H:%M:%S")
      .dt.tz_localize("Europe/Madrid", nonexistent="NaT", ambiguous=True)
)
CV_all = CV_all.drop(columns=["FECHA", "HORA"])

# Ordenar por barco y timestamp (necesario para el desfase correcto)
print("Ordenando por VE_REF y timestamp...")
CV_all = CV_all.sort_values(["VE_REF", "SI_TIMESTAMP"]).reset_index(drop=True)

# --- 5. Velocidad Haversine y TDIFF -----------------------------------------
# Agrupa por barco + día para no conectar registros entre días distintos
print("Calculando SI_SPCA y SI_TDIFF...")
CV_all["fecha_dia"] = CV_all["SI_TIMESTAMP"].dt.date
grupo = CV_all.groupby(["VE_REF", "fecha_dia"], sort=False)

# Posición del ping anterior dentro del mismo barco-día (NaN en el primero)
lat_ant = grupo["LATITUD"].shift()
lon_ant = grupo["LONGITUD"].shift()

# Distancia Haversine en metros (radio 6378137 m, como geosphere::distHaversine)
la1, lo1 = np.radians(lat_ant), np.radians(lon_ant)
la2, lo2 = np.radians(CV_all["LATITUD"]), np.radians(CV_all["LONGITUD"])
a = np.sin((la2 - la1) / 2) ** 2 + np.cos(la1) * np.cos(la2) * np.sin((lo2 - lo1) / 2) ** 2
CV_all["SI_DISTANCECA"] = 2 * 6378137 * np.arcsin(np.sqrt(a))

CV_all["SI_TDIFF"] = grupo["SI_TIMESTAMP"].diff().dt.total_seconds()

# Velocidad en nudos (m/s → nudos: × 1.94384)
CV_all["SI_SPCA"] = (CV_all["SI_DISTANCECA"] / CV_all["SI_TDIFF"]) * 1.94384

# --- 6. Rumbo COG -----------------------------------------------------------
# Rumbo inicial sobre el elipsoide WGS84, como geosphere::bearing
print("Calculando SI_COG...")
geod = Geod(ellps="WGS84")
hay_ant = lat_ant.notna()
cog = np.full(len(CV_all), np.nan)
az, _, _ = geod.inv(lon_ant[hay_ant].values, lat_ant[hay_ant].values,
                    CV_all.loc[hay_ant, "LONGITUD"].values, CV_all.loc[hay_ant, "LATITUD"].values)
cog[hay_ant.values] = np.where(az < 0, az + 360, az)
CV_all["SI_COG"] = cog

CV_all = CV_all.drop(columns="fecha_dia")
del grupo, lat_ant, lon_ant, la1, lo1, la2, lo2, a, cog, az, hay_ant

# --- 7. Código de marea FT_REF ----------------------------------------------
CV_all["FT_REF"] = CV_all["VE_REF"] + "_" + CV_all["SI_TIMESTAMP"].dt.strftime("%Y_%m_%d")

# --- 8. Eliminar NAs (primera fila de cada grupo) ---------------------------
CV_all = CV_all.dropna(subset=["SI_SPCA", "SI_COG"])
print(f"Filas tras dropna: {len(CV_all):,}")

# --- 8b. (Opcional) Eliminar pings en puerto con la columna de la caja --------
# Alternativa al paso 1b si no se dispone de los shp de puertos.
# EN_PUERTO = 1 marca los pings que la propia caja verde registra en puerto.
# Se hace después de calcular SI_TDIFF y SI_SPCA para no alterar el intervalo
# entre pings de los que quedan. Descomenta para aplicarlo:
# print(f"Pings en puerto eliminados: {(CV_all['EN_PUERTO'] == 1).sum():,}")
# CV_all = CV_all[CV_all["EN_PUERTO"] == 0]

# --- 9. Renombrar columnas al estándar --------------------------------------
CV_all = CV_all.rename(columns={"LATITUD": "SI_LATI", "LONGITUD": "SI_LONG",
                                "VELOCIDAD": "SI_SP", "RUMBO": "SI_HE"})

# --- 10. Columnas auxiliares vacías -----------------------------------------
for col in ["LE_MET4", "LE_MET6", "SI_FSTATUS", "SI_FOPER", "SU_ISOB", "SI_OGT"]:
    CV_all[col] = None

# --- 11. Selección y orden de columnas --------------------------------------
CV_all = CV_all[[
    "VE_REF", "FT_REF", "ANYO", "SI_TIMESTAMP",
    "SI_LATI", "SI_LONG", "SI_SP", "SI_SPCA", "SI_HE", "SI_COG",
    "SI_DISTANCECA", "SI_TDIFF",
    "EN_PUERTO",
    "LE_MET4", "LE_MET6", "SI_FSTATUS", "SI_FOPER", "SU_ISOB", "SI_OGT",
]]

print("Formato completado.")
print(f"Dimensiones finales: {CV_all.shape[0]:,} filas x {CV_all.shape[1]} columnas")

# --- Guardar -----------------------------------------------------------------
CV_all.to_parquet("outputs/python/CV_2021_2024_ZE_fmt.parquet", index=False)

# =============================================================================
# 12. VERSIÓN EN FORMATO ICES (tacsat)
# Copia aparte con los códigos ICES; no modifica CV_all ni el fichero anterior.
#   SI_DATE (DD/MM/YYYY) y SI_TIME (HH:MM) en UTC, como pide ICES
#   (en el flujo del taller se trabaja en hora local, Europe/Madrid)
# =============================================================================
ts_utc = CV_all["SI_TIMESTAMP"].dt.tz_convert("UTC")
tacsat = pd.DataFrame({
    "VE_REF":  CV_all["VE_REF"],
    "SI_LATI": CV_all["SI_LATI"],
    "SI_LONG": CV_all["SI_LONG"],
    "SI_DATE": ts_utc.dt.strftime("%d/%m/%Y"),
    "SI_TIME": ts_utc.dt.strftime("%H:%M"),
    "SI_SP":   CV_all["SI_SP"],
    "SI_HE":   CV_all["SI_HE"],
})

# tacsat.to_parquet("outputs/python/tacsat_ICES_2021_2024.parquet", index=False)
# Para entregar o abrir en otro programa, también en CSV:
# tacsat.to_csv("outputs/python/tacsat_ICES_2021_2024.csv", index=False)
del tacsat, ts_utc
