# =============================================================================
# 04_effort_grid.py
# Filtro por velocidad de pesca y agregación del esfuerzo en celdas
# Incluye código C-square (estándar ICES) por celda
# Equivale a R/04_effort_grid.R. Salida en outputs/python/ (parquet)
# =============================================================================

import numpy as np
import pandas as pd

CV_NV = pd.read_parquet("outputs/python/CV_NV_2021_2024_ZE.parquet")

# --- Selección de artes ------------------------------------------------------
# Artes disponibles:
print(CV_NV["LE_MET4"].value_counts())

# Edita esta lista para trabajar con uno o varios artes
artes_sel = ["DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"]
# artes_sel = ["DRB"]
# artes_sel = ["DRB", "HMD"]

CV_NV = CV_NV[CV_NV["LE_MET4"].isin(artes_sel)]

# =============================================================================
# FUNCIÓN C-SQUARE (estándar ICES)
# Devuelve el código C-square de cada celda (traducción de la función de R).
# No hace falta entenderla: basta con ejecutar el bloque para tenerla en memoria.
# Fuente: Eastwood et al. (2003)
# =============================================================================
def csquare_cod(lon, lat, degrees):
    lon = np.asarray(lon, dtype=float)
    lat = np.asarray(lat, dtype=float)
    if degrees not in (10, 5, 1, 0.5, 0.1, 0.05, 0.01, 0.005, 0.001):
        raise ValueError("degrees not in range: 10, 5, 1, 0.5, 0.1, 0.05, 0.01, 0.005, 0.001")

    # Cuadrante global
    g_quad = 4 - (((2 * np.floor(1 + lon / 200)) - 1) * ((2 * np.floor(1 + lat / 200)) + 1))
    g_lat = np.floor(np.abs(lat) / 10)
    g_lon = np.floor(np.abs(lon) / 10)
    lat_rem = np.round(np.abs(lat) - g_lat * 10, 7)
    lon_rem = np.round(np.abs(lon) - g_lon * 10, 7)
    g_code = (g_quad * 1000 + g_lat * 100 + g_lon).astype(int).astype(str)

    # Cuadrantes intermedios 1 a 4
    q_digit, q_code = [], []
    for q in range(4):
        quad = (2 * np.floor(lat_rem * 0.2)) + np.floor(lon_rem * 0.2) + 1
        lat_d = np.floor(lat_rem)
        lon_d = np.floor(lon_rem)
        lat_rem = np.round((lat_rem - lat_d) * 10, 7)
        lon_rem = np.round((lon_rem - lon_d) * 10, 7)
        q_digit.append(quad.astype(int).astype(str))
        q_code.append((quad * 100 + lat_d * 10 + lon_d).astype(int).astype(str))

    g = pd.Series(g_code)
    if degrees == 10:
        return g
    if degrees == 5:
        return g + ":" + q_digit[0]
    if degrees == 1:
        return g + ":" + q_code[0]
    if degrees == 0.5:
        return g + ":" + q_code[0] + ":" + q_digit[1]
    if degrees == 0.1:
        return g + ":" + q_code[0] + ":" + q_code[1]
    if degrees == 0.05:
        return g + ":" + q_code[0] + ":" + q_code[1] + ":" + q_digit[2]
    if degrees == 0.01:
        return g + ":" + q_code[0] + ":" + q_code[1] + ":" + q_code[2]
    if degrees == 0.005:
        return g + ":" + q_code[0] + ":" + q_code[1] + ":" + q_code[2] + ":" + q_digit[3]
    return g + ":" + q_code[0] + ":" + q_code[1] + ":" + q_code[2] + ":" + q_code[3]

# =============================================================================
# 1. FILTRO POR VELOCIDAD DE PESCA POR ARTE
# =============================================================================
print("Filtrando por velocidad de pesca...")

# Límites de velocidad (nudos) por arte, los mismos que en R/04_effort_grid.R
# OTB y PS: umbrales preliminares y arbitrarios
limites = pd.DataFrame({
    "LE_MET4": ["DRB", "HMD", "FPO", "GNS", "GTR", "LLS", "LLSX", "OTB", "PS"],
    "v_min":   [0.1,   1.5,   0.1,   0.1,   0.1,   0.1,   0.1,    2.0,   0.1],
    "v_max":   [1.0,   2.5,   3.0,   2.1,   2.1,   2.5,   2.5,    4.0,   2.0],
})
# Comentados en R: GN 0.1-4.5, GTN 0.1-2.0, LL 0.1-2.5, LHP 0.1-1.5

CV_fil = CV_NV.merge(limites, on="LE_MET4", how="inner")
CV_fil = CV_fil[(CV_fil["SI_SPCA"] >= CV_fil["v_min"]) & (CV_fil["SI_SPCA"] <= CV_fil["v_max"])]
CV_fil = CV_fil.drop(columns=["v_min", "v_max"])

print(f"Pings en estado de pesca: {len(CV_fil):,}")

# =============================================================================
# 1b. BORDE SUPERIOR DEL INTERVALO ENTRE PINGS (Δt)
# Un Δt muy largo (pérdida de señal GPRS) se sumaría entero como horas de pesca.
# Por encima de 30 min se asume que se perdió el registro o que el intervalo no
# es parte de la faena: esos pings no se cuentan como esfuerzo.
# =============================================================================
dt_max_min = 30   # minutos

largos = CV_fil["SI_TDIFF"] > dt_max_min * 60
print(f"Pings con Δt > {dt_max_min} min: {largos.sum():,} "
      f"({CV_fil.loc[largos, 'SI_TDIFF'].sum() / 3600:.1f} h que no se cuentan como esfuerzo)")

CV_fil = CV_fil[~largos]

# Alternativa: acotar en lugar de excluir (cada intervalo cuenta como máximo 30 min).
# Comenta la línea anterior y descomenta esta:
# CV_fil["SI_TDIFF"] = CV_fil["SI_TDIFF"].clip(upper=dt_max_min * 60)

# =============================================================================
# 2. ASIGNAR CELDA Y CÓDIGO C-SQUARE
# =============================================================================
print("Asignando celdas y códigos C-square...")

# --- Resolución de la grilla — descomenta UNA opción -------------------------
res = 0.05   # ~5 km (≈ 4.5 km E-O × 5.6 km N-S a 37°N)
# res = 0.01   # ~1 km (≈ 0.9 km E-O × 1.1 km N-S a 37°N)

CV_fil["lon_cel"] = np.floor(CV_fil["SI_LONG"] / res) * res + res / 2
CV_fil["lat_cel"] = np.floor(CV_fil["SI_LATI"] / res) * res + res / 2

centroides = CV_fil[["lon_cel", "lat_cel"]].drop_duplicates().reset_index(drop=True)
centroides["csq"] = csquare_cod(centroides["lon_cel"], centroides["lat_cel"], degrees=0.05)
centroides["area_km2"] = (res * 111.32) * (res * 111.32 * np.cos(np.radians(centroides["lat_cel"])))

CV_fil = CV_fil.merge(centroides, on=["lon_cel", "lat_cel"], how="left")

print(f"Celdas únicas: {len(centroides):,}")
print(f"Ejemplo C-square: {centroides['csq'].iloc[0]}")

# =============================================================================
# 3. AGREGAR ESFUERZO POR CELDA × AÑO × ARTE
# =============================================================================
print("Agregando esfuerzo...")

# Por arte
esfuerzo_arte = (CV_fil.groupby(["lon_cel", "lat_cel", "csq", "ANYO", "LE_MET4"], as_index=False)
                       .agg(horas_pesca=("SI_TDIFF", "sum"), n_barcos=("VE_REF", "nunique")))

# Total (todos los artes)
esfuerzo_total = (CV_fil.groupby(["lon_cel", "lat_cel", "csq", "ANYO"], as_index=False)
                        .agg(horas_pesca=("SI_TDIFF", "sum"), n_barcos=("VE_REF", "nunique")))
esfuerzo_total["LE_MET4"] = "TOTAL"

esfuerzo = pd.concat([esfuerzo_arte, esfuerzo_total], ignore_index=True)
esfuerzo["horas_pesca"] = esfuerzo["horas_pesca"] / 3600     # segundos → horas
del CV_fil, esfuerzo_arte, esfuerzo_total, centroides

print(f"Celdas × año × arte: {len(esfuerzo):,}")
print("Artes presentes:", ", ".join(sorted(esfuerzo["LE_MET4"].unique())))

# =============================================================================
# 4. GUARDAR
# =============================================================================
esfuerzo.to_parquet("outputs/python/esfuerzo_2021_2024.parquet", index=False)

# Horas de pesca por arte y año (para comparar con R)
print(esfuerzo.pivot_table(index="LE_MET4", columns="ANYO", values="horas_pesca",
                           aggfunc="sum").round(0))
