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
| `10_exportar_grilla.R` | 03 | Grilla a la resolución elegida con C-square y CFG, exportada a GeoPackage |

Es mejor abrirlos y correrlos por bloques. Casi todos empiezan con `artes_sel` para elegir uno o varios artes; en los mapas, el arte o la especie se cambian en una variable al principio de cada bloque.

6. Documentos (`docs/`):
   - `taller.Rmd`: presentación (ioslides). Si no se ha corrido el flujo, la ejecuta al compilar.
   - `programa_taller.Rmd`: programa del taller en Word (usa `references.bib` y la plantilla `reference_tnr.docx`).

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
│   └── 10_exportar_grilla.R
├── docs/
│   ├── taller.Rmd               # presentación
│   ├── programa_taller.Rmd      # programa (Word)
│   ├── references.bib
│   └── reference_tnr.docx       # plantilla de Word
├── outputs/                     # (generado) no se versiona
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
| FPO | NASAS, TRAMPAS | 0.1–0.3 |
| GNS | REDES DE ENMALLE DE FONDO (CALADAS) | 0.1–2.1 |
| GTR | TRASMALLOS | 0.1–2.1 |
| LLS | PALANGRES CALADOS | 0.1–2.5 |
| LLSX | PALANGRES (SIN ESPECIFICAR) | 0.1–2.5 |
| OTB | ARRASTRE | 2.0–4.5 (preliminar) |
| PS | CERCO | 0.1–1.6 (preliminar) |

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
