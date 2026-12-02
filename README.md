# Taller: esfuerzo pesquero con cajas verdes y notas de venta en R

Material del taller de una mañana sobre el flujo de trabajo en R para calcular esfuerzo pesquero a partir de **cajas verdes** (VMS GPS-GPRS) y **notas de venta** (primera venta), con los mismos scripts que se usan con los datos reales del Golfo de Cádiz.

Instituto Español de Oceanografía (IEO-CSIC), Centro Oceanográfico de Cádiz.

> **Los datos del taller son simulados y no están en el repositorio.** Cada participante los genera con `data/simular_datos.R`, con el mismo formato que los ficheros de la Junta de Andalucía. Ningún barco, identificador, posición ni venta es real. Los datos reales son confidenciales y no se distribuyen.

## Requisitos

- R ≥ 4.3 y RStudio Desktop ≥ 2023.06
- Paquetes: `R/00_paquetes.R` instala solo los que faltan (incluido `rnaturalearthhires`, desde rOpenSci) y luego los carga todos
- Ordenador con al menos 8 GB de RAM y ~1 GB libre en disco

## Cómo empezar

1. Clona el repositorio y abre `Taller_Cajas_Verdes_2026.Rproj`.
2. Instala y carga los paquetes:

```r
source("R/00_paquetes.R")
```

3. Genera los datos simulados (~5 min, ~140 MB en `data/raw/`):

```r
source("data/simular_datos.R")
```

4. Corre el flujo en orden. El 01 y el 02 en la misma sesión: el 02 usa `CV_all` en memoria.

```r
source("R/01_load_CV.R")      # lectura de todos los CSV y recorte espacial
source("R/02_format_CV.R")    # pings en puerto (shp de puertos), CFR, timestamp, velocidad, rumbo, marea (FT_REF)
source("R/03_join_CV_NV.R")   # notas de venta, arte dominante, LE_MET4
source("R/04_effort_grid.R")  # selección de artes, estado de pesca, grilla 0.05°, C-square
```

| Script | Salida |
|---|---|
| 01 | `outputs/CV_2021_2024_ZE.fst` |
| 02 | `outputs/CV_2021_2024_ZE_fmt.fst` (y `.rds`) |
| 03 | `outputs/CV_NV_2021_2024_ZE.fst` |
| 04 | `outputs/esfuerzo_2021_2024.fst` |

5. Ejercicios. Ninguno depende de otro ejercicio; cada uno se corre después del paso del flujo cuyo fichero lee:

| Ejercicio | Correr después de | Qué hace |
|---|---|---|
| `01_exploratorio_notas_venta.R` | cualquier momento | Artes declarados, especies, kg, euros y precios |
| `02_exploratorio_cajas_verdes.R` | 02 | Pings, barcos y mareas por año, pings en puerto, Δt y velocidad |
| `03_exploratorio_cruce.R` | 03 | Qué se pierde en el cruce; barcos, mareas, captura, duración y velocidad por arte |
| `04_mapas_esfuerzo.R` | 04 | Tracks de mareas y esfuerzo por arte y año |
| `05_cpue_nominal.R` | 03 | CPUE nominal (kg/h) por marea y por celda |
| `06_caladeros_principales.R` | 04 | Caladeros principales (CFG 75 % y 90 %), acumulado y por año |
| `07_centro_gravedad.R` | 04 | Centro de gravedad del esfuerzo por arte y año |
| `08_especies_cerco.R` | 03 | Composición de la captura del cerco y especies acompañantes; guarda `outputs/NV_especies_cerco_2021_2024.fst` |
| `09_esquema_lance_cerco.R` | independiente | Esquema de un lance de cerco y algoritmo de identificación (giro, velocidad y duración) sobre una marea de ejemplo |
| `10_exportar_shp.R` | 03, 05 y 07 | Exporta a shapefile la grilla de esfuerzo y los caladeros principales (a la resolución elegida, con C-square), el centro de gravedad y la CPUE por celda |

Es mejor abrirlos y correrlos por bloques. Casi todos empiezan con `artes_sel` para elegir uno o varios artes; en los mapas, el arte o la especie se cambian en una variable al principio de cada bloque.

6. Documentos (`docs/`):
   - `taller.Rmd`: presentación (ioslides). Si no se ha corrido el flujo, la ejecuta al compilar.
   - `programa_taller.Rmd`: programa del taller en Word (usa `references.bib` y la plantilla `reference_tnr.docx`).

## Opción: el mismo flujo en Python

La carpeta `python/` tiene los pasos 00–04 traducidos a Python (pandas, geopandas, matplotlib), con la misma lógica, los mismos nombres de columna y los mismos umbrales que los scripts de R. Es opcional: el flujo en R no cambia.

- Lee los mismos datos que R: `data/raw/` (generados con `data/simular_datos.R`) y `data/shp_puertos/`.
- Escribe sus salidas en **`outputs/python/`**, en formato parquet. No sobrescribe nada de `outputs/`.

| Script | Salida |
|---|---|
| `python/01_load_CV.py` | `outputs/python/CV_2021_2024_ZE.parquet` |
| `python/02_format_CV.py` | `outputs/python/CV_2021_2024_ZE_fmt.parquet` |
| `python/03_join_CV_NV.py` | `outputs/python/CV_NV_2021_2024_ZE.parquet` y `eflalo_ICES_2021_2024.parquet` |
| `python/04_effort_grid.py` | `outputs/python/esfuerzo_2021_2024.parquet` |

### Requisitos

- Python ≥ 3.9 (se recomienda 3.11), en un entorno virtual llamado `r-reticulate`.
- Paquetes: `pandas`, `numpy`, `pyarrow`, `openpyxl`, `geopandas`, `shapely`, `pyproj`, `matplotlib`, `certifi` y `tzdata`. `python/00_paquetes.py` instala los que faltan y descarga la costa de Natural Earth (escala 1:10 M) en `data/naturalearth/`.
- En Windows, el proyecto en una ruta sin tildes, sin espacios y fuera de OneDrive (por ejemplo `C:/taller/Taller_Cajas_Verdes_2026`). Las rutas con tildes o sincronizadas con OneDrive suelen dar problemas con pip.

### Instalar Python desde RStudio (Windows y Mac)

Una sola vez, desde la consola de R:

```r
install.packages("reticulate")
reticulate::install_python(version = "3.11")
reticulate::virtualenv_create("r-reticulate", version = "3.11")
reticulate::py_config()   # comprobar: "python" debe apuntar a .../r-reticulate/...
```

Si el entorno se llama `r-reticulate`, `reticulate` lo encuentra solo y no hace falta configurar nada más. Si `py_config()` muestra otro Python (pasa en Windows con Anaconda instalado o con el acceso directo `python.exe` de la Microsoft Store), hay dos formas de fijarlo:

- *Tools → Global Options → Python → Select…* y elegir el intérprete de `r-reticulate`. Se guarda para las siguientes sesiones.
- O al empezar cada sesión: `reticulate::use_virtualenv("r-reticulate", required = TRUE)`.

Alternativa si `install_python()` falla (por ejemplo, por permisos en un ordenador corporativo): `reticulate::install_miniconda()` y `reticulate::use_condaenv("r-reticulate", required = TRUE)`. Si hay un virtualenv y un entorno conda con el mismo nombre, se indica cuál con `use_virtualenv()` o `use_condaenv()`.

### Correrlo desde RStudio

1. **Abrir el proyecto** `Taller_Cajas_Verdes_2026.Rproj`. Los scripts usan rutas relativas a la raíz del proyecto (`data/...`, `outputs/...`), igual que los de R.

2. **Correr los scripts en orden**, de dos formas:
   - **Línea a línea o por bloques:** abrir el `.py` y pulsar `Ctrl + Enter` (`Cmd + Enter` en Mac). RStudio abre la consola de Python dentro de la consola (el prompt cambia de `>` a `>>>`). Los gráficos de matplotlib salen en el panel *Plots*.
   - **El script entero, desde la consola de R:**

   ```r
   reticulate::py_run_file("python/00_paquetes.py")
   reticulate::py_run_file("python/01_load_CV.py")
   reticulate::py_run_file("python/02_format_CV.py")
   reticulate::py_run_file("python/03_join_CV_NV.py")
   reticulate::py_run_file("python/04_effort_grid.py")
   ```

   Después se puede inspeccionar desde R cualquier objeto creado en Python, por ejemplo `reticulate::py$esfuerzo`.

3. **R y Python en la misma sesión.** RStudio cambia de consola solo según el script desde el que se ejecuta: `Ctrl + Enter` en un `.py` abre la consola de Python (`>>>`) y `Ctrl + Enter` en un `.R` vuelve a la de R (`>`). Los objetos de los dos lenguajes se conservan al cambiar. Solo al escribir directamente en la consola hay que fijarse en cuál está activa: para salir de la de Python a mano se escribe `exit`.

4. **Comparar con R.** El 04 imprime al final las horas de pesca por arte y año, que deben coincidir (salvo redondeo) con `esfuerzo[, sum(horas_pesca), by = .(LE_MET4, ANYO)]` del flujo en R. Desde R se pueden leer las salidas de Python con `arrow::read_parquet("outputs/python/esfuerzo_2021_2024.parquet")`.

## Con datos reales

Los scripts 01 y 03 leen **todos los ficheros** de su carpeta, se llamen como se llamen. El año se obtiene de las fechas, no del nombre del fichero. Basta con copiar los ficheros en:

| Carpeta | Ficheros | Formato necesario |
|---|---|---|
| `data/raw/cajas_verdes/` | `.csv` (uno o varios por año) | separador `;`, columnas `FECHA; HORA; CFPO; VELOCIDAD; LATITUD; LONGITUD; RUMBO; ¿EN PUERTO?`, fecha `dd/mm/aaaa` |
| `data/raw/notas_venta/` | `.xlsx` (uno o varios por año) | columnas `ID_UDPROD, FECHAVENTA, ARTE, TOTAL_KILOS, TOTAL_EUROS` (y `FAO`, `NOMBRE_ESPECIE` para `08_especies_cerco.R`) |

y ajustar los años en `anyos` (01) y `years_nv` (03). Si los ficheros vienen en `.txt`, el 01 y el 03 tienen líneas comentadas para leerlos.

El filtro de pings en puerto del 02 usa los polígonos de `data/shp_puertos/` (Puertos del Estado y APPA). Como alternativa, el 02 tiene comentado el filtro por la columna `¿EN PUERTO?` de la caja.

## Estructura

```
Taller_Cajas_Verdes_2026/
├── Taller_Cajas_Verdes_2026.Rproj
├── README.md
├── LICENSE
├── data/
│   ├── simular_datos.R          # genera los datos simulados
│   ├── flota_simulada.csv       # (generado) barcos simulados y su arte
│   ├── shp_puertos/             # polígonos de puertos (Puertos del Estado y APPA)
│   └── raw/                     # (generado) no se versiona
│       ├── cajas_verdes/
│       └── notas_venta/
├── R/
│   ├── 00_paquetes.R
│   ├── 01_load_CV.R
│   ├── 02_format_CV.R
│   ├── 03_join_CV_NV.R
│   └── 04_effort_grid.R
├── ejercicios/
│   ├── 01_exploratorio_notas_venta.R
│   ├── 02_exploratorio_cajas_verdes.R
│   ├── 03_exploratorio_cruce.R
│   ├── 04_mapas_esfuerzo.R
│   ├── 05_cpue_nominal.R
│   ├── 06_caladeros_principales.R
│   ├── 07_centro_gravedad.R
│   ├── 08_especies_cerco.R
│   ├── 09_esquema_lance_cerco.R
│   └── 10_exportar_shp.R
├── python/                      # opcional: flujo 00-04 en Python
│   ├── 00_paquetes.py
│   ├── 01_load_CV.py
│   ├── 02_format_CV.py
│   ├── 03_join_CV_NV.py
│   └── 04_effort_grid.py
├── docs/
│   ├── taller.Rmd               # presentación
│   ├── programa_taller.Rmd      # programa (Word)
│   ├── references.bib
│   └── reference_tnr.docx       # plantilla de Word
├── outputs/                     # (generado) no se versiona; outputs/python/ para el flujo en Python
└── figs/                        # (generado) no se versiona
```

## Datos simulados

| | Cajas verdes | Notas de venta |
|---|---|---|
| Formato | CSV `;`, BOM UTF-8, CRLF, `dd/mm/aaaa` | xlsx, una fila por especie y marea |
| Columnas | `FECHA; HORA; CFPO; VELOCIDAD; LATITUD; LONGITUD; RUMBO; ¿EN PUERTO?` | `ID_UDPROD, NOMBRE_UDPROD, FECHAVENTA, FAO, NOMBRE_ESPECIE, ARTE, TOTAL_KILOS, TOTAL_EUROS` |
| Volumen | ~630 000 pings/año | ~5 800 líneas/año |

- 2021–2024, 45 barcos (5 por arte, CFPO inventados 999001–999045), 3 puertos
- 9 artes: DRB, HMD, FPO, GNS, GTR, LLS, LLSX, OTB y PS
- Dos caladeros fijos por barco, a la distancia de la costa propia de cada arte, sobre una línea de costa simplificada
- Intervalo entre pings ~151 s o ~191 s según la caja, con pings perdidos, transmisiones muy seguidas, duplicados exactos, pings con error de GPS fuera de la zona y error de posición de ~10 m
- Velocidad bimodal (pesca / navegación) ajustada a los límites de estado de pesca del script 04
- Días laborables, días de temporal comunes a toda la flota y veda de bivalvos (1 mayo–15 junio, solo para simular)
- Notas de venta por barco y día, con ~5 % de mareas sin nota, ~3 % de notas sin caja verde y algunas mareas con un arte secundario
- Las especies acompañantes del cerco (boquerón, caballa) se simulan sin estructura espacial ni estacional

## Estado de pesca (script 04)

| LE_MET4 | ARTE (notas de venta) | SI_SPCA (nudos) |
|---|---|---|
| DRB | RASTRA | 0.1–1.0 |
| HMD | DRAGAS MECANIZADAS (HIDRÁULICAS...) | 1.5–2.5 |
| FPO | NASAS, TRAMPAS | 0.1–3.0 |
| GNS | REDES DE ENMALLE DE FONDO (CALADAS) | 0.1–2.1 |
| GTR | TRASMALLOS | 0.1–2.1 |
| LLS | PALANGRES CALADOS | 0.1–2.5 |
| LLSX | PALANGRES (SIN ESPECIFICAR) | 0.1–2.5 |
| OTB | ARRASTRE | 2.0–4.0 (preliminar) |
| PS | CERCO | 0.1–2.0 (preliminar) |

Para trabajar con uno o varios artes, editar `artes_sel` al principio del 04.

## Origen del código

Los scripts `R/01–04` son los del proyecto HUMUH (análisis espacio-temporal del esfuerzo multi-flota en el Golfo de Cádiz), commit `80a0fe4`. Cambios:

- 01 y 03: leen todos los ficheros de la carpeta, sin depender del nombre; el año sale de la fecha
- 02: elimina los pings en puerto con los polígonos de puertos (paso 1b); opción comentada con la columna `¿EN PUERTO?` (paso 8b)
- Rutas a `data/raw/`, años 2021–2024 y nombres de salida `*_2021_2024_*`
- 03: `PALANGRES (SIN ESPECIFICAR)` → LLSX; arrastre → OTB y cerco → PS; se mantienen arrastre y cerco en el cálculo
- 04: selección de artes (`artes_sel`) y límites de velocidad de la tabla anterior

## Licencia

Código bajo licencia MIT (ver `LICENSE`).
