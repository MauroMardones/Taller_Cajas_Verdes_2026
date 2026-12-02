# =============================================================================
# 03_join_CV_NV.py
# Lectura de Notas de Venta 2021-2024, cruce con CV_all y asignación LE_MET4
# Equivale a R/03_join_CV_NV.R. Salida en outputs/python/ (parquet)
# =============================================================================

import glob
import os
import numpy as np
import pandas as pd

CV_all = pd.read_parquet("outputs/python/CV_2021_2024_ZE_fmt.parquet")

# --- Ficheros de entrada -----------------------------------------------------
# Se leen TODOS los .xlsx de la carpeta, sin importar cómo se llamen.
# Columnas necesarias: ID_UDPROD, FECHAVENTA, ARTE, TOTAL_KILOS, TOTAL_EUROS
# El año se obtiene de FECHAVENTA, no del nombre del fichero.
path_nv = "data/raw/notas_venta"
years_nv = range(2021, 2025)

# Se excluyen los ficheros temporales que crea Excel con el libro abierto (~$...)
ficheros_nv = sorted(f for f in glob.glob(os.path.join(path_nv, "*.xlsx"))
                     if not os.path.basename(f).startswith("~"))
print(ficheros_nv)                            # comprobar qué se va a leer

# Si las notas vienen en .txt (mismo contenido), usa esta línea en su lugar:
# ficheros_nv = sorted(glob.glob(os.path.join(path_nv, "*.txt")))
# y dentro del bucle cambia read_excel() por read_csv() (ajusta sep y decimal):
#   lista_nv.append(pd.read_csv(f, sep=";", decimal=".", encoding="utf-8"))

# --- 1. Lectura NV -------------------------------------------------------------
print("Leyendo Notas de Venta...")
lista_nv = []
for f in ficheros_nv:
    nv = pd.read_excel(f)
    print(f"  {os.path.basename(f)}: {len(nv):,} filas")
    lista_nv.append(nv)

NV_all = pd.concat(lista_nv, ignore_index=True)
del lista_nv

# Con .txt, FECHAVENTA llega como texto: conviértela según su formato, p. ej. dd/mm/aaaa
# NV_all["FECHAVENTA"] = pd.to_datetime(NV_all["FECHAVENTA"], format="%d/%m/%Y")

# Año desde la fecha de venta
NV_all["FECHAVENTA"] = pd.to_datetime(NV_all["FECHAVENTA"])
NV_all["ANYO_NV"] = NV_all["FECHAVENTA"].dt.year
NV_all = NV_all[NV_all["ANYO_NV"].isin(years_nv)]

print(f"Total NV: {len(NV_all):,} filas")
print(NV_all.groupby("ANYO_NV").size())

# --- 2. Estandarizar NV ------------------------------------------------------
NV_all = NV_all.rename(columns={"ID_UDPROD": "VE_REF"})

# Crear FT_REF (clave de unión: barco + día)
NV_all["FT_REF"] = NV_all["VE_REF"] + "_" + NV_all["FECHAVENTA"].dt.strftime("%Y_%m_%d")

# --- 3. Colapsar NV a una fila por FT_REF ------------------------------------
# Cada marea tiene varias especies vendidas → cruce cartesiano si no se colapsa.
# Estrategia: arte dominante = el que acumula más kilos en esa marea.
print("Colapsando NV a una fila por FT_REF...")

# Arte dominante por FT_REF
arte_dominante = (NV_all.groupby(["FT_REF", "ARTE"], as_index=False)["TOTAL_KILOS"].sum()
                        .sort_values(["FT_REF", "TOTAL_KILOS"], ascending=[True, False])
                        .drop_duplicates("FT_REF"))          # primer arte = mayor captura

# Totales por FT_REF
nv_totales = NV_all.groupby("FT_REF", as_index=False).agg(
    VE_REF      =("VE_REF", "first"),
    FECHAVENTA  =("FECHAVENTA", "first"),
    ANYO_NV     =("ANYO_NV", "first"),
    TOTAL_KILOS =("TOTAL_KILOS", "sum"),
    TOTAL_EUROS =("TOTAL_EUROS", "sum"),
    N_ESPECIES  =("FT_REF", "size"),
)

# Unir arte dominante con totales
NV_key = nv_totales.merge(arte_dominante[["FT_REF", "ARTE"]], on="FT_REF")
print(f"NV colapsada: {len(NV_key):,} mareas únicas")

# Para la versión ICES (eflalo, al final del script): capturas por especie en
# columnas (LE_KG_<FAO>, LE_EURO_<FAO>) y puerto de descarga, una fila por marea.
nv_kg = NV_all.pivot_table(index="FT_REF", columns="FAO", values="TOTAL_KILOS",
                           aggfunc="sum", fill_value=0).add_prefix("LE_KG_").reset_index()
nv_eur = NV_all.pivot_table(index="FT_REF", columns="FAO", values="TOTAL_EUROS",
                            aggfunc="sum", fill_value=0).add_prefix("LE_EURO_").reset_index()
if "PUERTO_DESCARGA" in NV_all.columns:
    nv_lhar = NV_all.groupby("FT_REF", as_index=False).agg(FT_LHAR=("PUERTO_DESCARGA", "first"))
else:
    nv_lhar = pd.DataFrame({"FT_REF": NV_all["FT_REF"].unique(), "FT_LHAR": None})

del NV_all, arte_dominante, nv_totales

# --- 4. Cruce CV × NV --------------------------------------------------------
# how="inner": solo pings con nota de venta asociada
print("Cruzando CV con NV...")
CV_NV = CV_all.merge(NV_key.drop(columns="VE_REF"), on="FT_REF", how="inner")
print(f"CV_NV: {len(CV_NV):,} filas")

# --- 5. Asignación LE_MET4 desde ARTE ----------------------------------------
# Búsqueda de patrones de texto, sin distinguir mayúsculas (como grepl en R)
# El orden importa: se asigna el primer patrón que coincide
patrones = [
    ("RASTRA",                                     "DRB"),
    ("DRAGAS|HIDRA|HIDR.ULIC",                     "HMD"),
    ("MANO.*MANUAL|MANUAL.*MANO",                  "LHP"),
    ("MANO.*MECAN|MECAN.*MANO",                    "LHP"),
    ("ANZUELOS",                                   "LHP"),
    ("ENMALLE DE FONDO|ENMALLE.*FONDO",            "GNS"),
    ("ENMALLE.*SIN ESPECIF",                       "GN"),
    ("COMBINADA.*TRASMALLO|TRASMALLO.*COMBINADA",  "GTN"),
    ("^TRASMALLOS$",                               "GTR"),
    ("NASAS",                                      "FPO"),
    ("TRAMPAS",                                    "FPO"),
    ("PALANGRES CALADOS",                          "LLS"),
    ("PALANGRES.*SIN ESPECIF",                     "LLSX"),
    ("ARRASTRE",                                   "OTB"),
    ("CERCO",                                      "PS"),
]
condiciones = [CV_NV["ARTE"].str.contains(p, case=False, regex=True) for p, _ in patrones]
codigos     = [c for _, c in patrones]
CV_NV["LE_MET4"] = np.select(condiciones, codigos, default=None)

# Distribución de registros por métier
print("Registros por LE_MET4:")
print(CV_NV["LE_MET4"].value_counts(dropna=False))

# Artes sin código asignado
sin_codigo = CV_NV.loc[CV_NV["LE_MET4"].isna(), "ARTE"].value_counts()
if len(sin_codigo) > 0:
    print("Artes sin LE_MET4 asignado:")
    print(sin_codigo)

# --- 6. Eliminar artes no objetivo --------------------------------------------
n_antes = len(CV_NV)
CV_NV = CV_NV[CV_NV["LE_MET4"].notna()]
print(f"Filas eliminadas (sin código): {n_antes - len(CV_NV):,}")
print(f"CV_NV final: {len(CV_NV):,} filas")

# --- 7. Guardar --------------------------------------------------------------
CV_NV.to_parquet("outputs/python/CV_NV_2021_2024_ZE.parquet", index=False)
print(CV_NV.groupby(["ARTE", "LE_MET4"]).size())

# =============================================================================
# 8. VERSIÓN EN FORMATO ICES (eflalo)
# Copia aparte con los códigos ICES, una fila por marea con nota de venta;
# no modifica CV_NV ni el fichero anterior.
#   FT_REF  : VE_REF + aammdd (18 caracteres; ICES admite hasta 20)
#   FT_LHAR : puerto de descarga en texto (ICES pide código UN/LOCODE)
#   FT_LDAT : fecha de venta, tomada como fecha de desembarque (DD/MM/YYYY)
#   LE_GEAR : código DCF nivel 4 del arte dominante (= LE_MET4 del flujo)
#   LE_MET  : métier nivel 6 (no se asigna en el taller: queda vacío)
#   LE_KG_<FAO>, LE_EURO_<FAO> : capturas y valor por especie en columnas
# =============================================================================
mapa_arte = CV_NV[["ARTE", "LE_MET4"]].drop_duplicates().rename(columns={"LE_MET4": "LE_GEAR"})

eflalo = NV_key[["FT_REF", "VE_REF", "FECHAVENTA", "ARTE"]].merge(mapa_arte, on="ARTE", how="left")
eflalo = eflalo.merge(nv_lhar, on="FT_REF").merge(nv_kg, on="FT_REF").merge(nv_eur, on="FT_REF")

eflalo["FT_REF"]  = eflalo["VE_REF"] + eflalo["FECHAVENTA"].dt.strftime("%y%m%d")
eflalo["FT_LDAT"] = eflalo["FECHAVENTA"].dt.strftime("%d/%m/%Y")
eflalo["LE_MET"]  = None

col_kg  = [c for c in eflalo.columns if c.startswith("LE_KG_")]
col_eur = [c for c in eflalo.columns if c.startswith("LE_EURO_")]
eflalo = eflalo[["VE_REF", "FT_REF", "FT_LHAR", "FT_LDAT", "LE_GEAR", "LE_MET"] + col_kg + col_eur]

print(f"eflalo ICES: {len(eflalo):,} mareas, {len(col_kg)} especies")

eflalo.to_parquet("outputs/python/eflalo_ICES_2021_2024.parquet", index=False)
# Para entregar o abrir en otro programa, también en CSV:
# eflalo.to_csv("outputs/python/eflalo_ICES_2021_2024.csv", index=False)
del eflalo, mapa_arte, nv_kg, nv_eur, nv_lhar, col_kg, col_eur
