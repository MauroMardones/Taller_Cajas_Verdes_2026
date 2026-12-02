# =============================================================================
# 01_load_CV.py
# Lectura y recorte espacial de datos de Cajas Verdes 2021-2024 (simulados)
# Golfo de Cádiz - Demarcación Sudatlántica
# Equivale a R/01_load_CV.R. Salida en outputs/python/ (parquet)
# =============================================================================

import glob
import os
import pandas as pd

# --- Crear carpetas si no existen --------------------------------------------
os.makedirs("outputs/python", exist_ok=True)

# --- Zona de estudio (bounding box) ------------------------------------------
lat_min, lat_max = 34, 38
lon_min, lon_max = -8, -5

# --- Ficheros de entrada -----------------------------------------------------
# Se leen TODOS los .csv de la carpeta, sin importar cómo se llamen.
# Lo que importa es el contenido: separador ";" y estas columnas:
#   FECHA;HORA;CFPO;VELOCIDAD;LATITUD;LONGITUD;RUMBO;¿EN PUERTO?
# El año se obtiene de la columna FECHA, no del nombre del fichero.
path_cv = "data/raw/cajas_verdes"
anyos = range(2021, 2025)

ficheros_cv = sorted(glob.glob(os.path.join(path_cv, "*.csv")))
print(ficheros_cv)                            # comprobar qué se va a leer

# Si los ficheros vienen en .txt (mismo contenido), usa esta línea en su lugar:
# ficheros_cv = sorted(glob.glob(os.path.join(path_cv, "*.txt")))
# y en read_csv() ajusta el separador si hace falta: sep=";" o sep="\t" (tabulador)

# --- Lectura con filtro espacial inmediato ------------------------------------
print("Leyendo Cajas Verdes...")

lista_cv = []
for f in ficheros_cv:
    # encoding "utf-8-sig" quita el BOM del principio del fichero (FECHA)
    dt = pd.read_csv(f, sep=";", decimal=".", encoding="utf-8-sig")

    # Renombrar la columna con caracteres especiales
    dt = dt.rename(columns={"¿EN PUERTO?": "EN_PUERTO"})

    # Filtro espacial inmediato para reducir memoria
    dt = dt[dt["LATITUD"].between(lat_min, lat_max) &
            dt["LONGITUD"].between(lon_min, lon_max)]

    print(f"  {os.path.basename(f)}: {len(dt):,} filas tras filtro ZE")
    lista_cv.append(dt)

# --- Unir todos los ficheros -------------------------------------------------
CV_all = pd.concat(lista_cv, ignore_index=True)
del lista_cv

# --- Año desde la fecha del ping (FECHA = dd/mm/aaaa) -------------------------
CV_all["ANYO"] = CV_all["FECHA"].str[6:10].astype(int)
CV_all = CV_all[CV_all["ANYO"].isin(anyos)]

print(f"\nTotal filas CV: {len(CV_all):,}")
print(CV_all.groupby("ANYO").size())
print("Columnas:", ", ".join(CV_all.columns))

# --- Guardar como parquet para relectura rápida -------------------------------
CV_all.to_parquet("outputs/python/CV_2021_2024_ZE.parquet", index=False)
