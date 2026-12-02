# =============================================================================
# 00_paquetes.py
# Instala los paquetes de Python que faltan y descarga la costa (Natural Earth)
# Correr una vez al empezar. Equivale a R/00_paquetes.R
# =============================================================================

import importlib.util
import subprocess
import sys
import os
import urllib.request

# Nombre para importar : nombre para instalar con pip
paquetes = {
    "pandas":     "pandas",
    "numpy":      "numpy",
    "pyarrow":    "pyarrow",      # lectura y escritura de parquet
    "openpyxl":   "openpyxl",     # lectura de xlsx con pandas
    "geopandas":  "geopandas",    # equivalente a sf
    "shapely":    "shapely",
    "pyproj":     "pyproj",       # rumbo geodésico (como geosphere::bearing)
    "matplotlib": "matplotlib",
    "certifi":    "certifi",      # certificados para descargar por https
    "tzdata":     "tzdata",       # husos horarios (Windows no los trae; Europe/Madrid)
}

# Instalar solo los que no están (en el Python que está usando RStudio)
faltan = [pip for mod, pip in paquetes.items() if importlib.util.find_spec(mod) is None]
print("Faltan:", faltan)
if faltan:
    subprocess.check_call([sys.executable, "-m", "pip", "install", *faltan])

# Costa a escala 1:10 M (la misma que rnaturalearthhires), se descarga una vez.
# Se usan los certificados del paquete certifi: el Python de python.org en Mac
# no trae certificados instalados y la descarga falla con CERTIFICATE_VERIFY_FAILED
import ssl
import certifi

os.makedirs("data/naturalearth", exist_ok=True)
costa_fichero = "data/naturalearth/ne_10m_admin_0_countries.geojson"
costa_url = ("https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/"
             "ne_10m_admin_0_countries.geojson")

if not os.path.exists(costa_fichero):
    contexto = ssl.create_default_context(cafile=certifi.where())
    with urllib.request.urlopen(costa_url, context=contexto) as r, open(costa_fichero, "wb") as out:
        out.write(r.read())

print("Costa:", costa_fichero, os.path.getsize(costa_fichero) // 1e6, "MB")

# Comprobar que todo carga
import pandas as pd
import numpy as np
import geopandas as gpd
import matplotlib.pyplot as plt

print("pandas", pd.__version__, "| geopandas", gpd.__version__)
print("Python en uso:", sys.executable)
