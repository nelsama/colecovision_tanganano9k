# Simulación y depuración

Con la placa no se ve el interior del core, así que casi todo se verifica antes en simulación.

## Herramientas

| Qué se prueba | Comando | Herramienta |
|---|---|---|
| VDP solo (Graphics I, sprites, bloqueo al raster) | `bash sim/vdp/run.sh` | GHDL; deja `build/vdp/frame.png` |
| UART (13 comprobaciones) | `bash sim/uart/run.sh` | Verilator; debe terminar con «ALL OK» |
| Sistema completo | `bash sim/run_sys.sh <cuadros> <mando@desde-hasta> ...` | netlist de Gowin convertido a C++ |
| HDMI | `bash sim/hdmi/run.sh` | GHDL y Node (`receptor.js` decodifica la salida) |

El sistema completo se sintetiza con Gowin (`tools/build.sh syn`), `sim/netlist2cpp.py` convierte el netlist a
C++ y `sim/sim_sys.cpp` lo ejecuta con una SD y dos PSRAM simuladas. Es el mismo diseño que va a la placa. Un
cuadro tarda de 3 a 9 s, así que 300 cuadros son de 15 a 45 minutos.

### Imagen de SD de prueba

```
py -I sim/mkimg.py build/sim/sd.img juego.col carpeta::otro.col
SDIMG=<ruta absoluta> bash sim/run_sys.sh 100 10@30-31
```

`carpeta::archivo` lo pone en una subcarpeta. La ruta de `SDIMG` debe ser absoluta (la simulación corre desde
`build/sim`).

### Variables de entorno de `sim_sys`

| Variable | Efecto |
|---|---|
| `SDIMG` | imagen FAT32 |
| `SHOT=35,60` | guarda además esos cuadros (`build/sim/fNNN.ppm`; `sim/vdp/topng.py` los convierte a PNG) |
| `KEY1="D@100-110,D@200-210"` | tecla del teclado numérico del mando 1 (código en hexadecimal) en esos cuadros |
| `IOTRACE=1`, `IOFROM=n` | cuenta los accesos a puertos y los flancos de INT desde el cuadro `n` |

Los mandos son los argumentos `valor@desde-hasta`: `01` arriba, `02` abajo, `04` izquierda, `08` derecha,
`10` botón 1, `20` botón 2 (en hexadecimal, se suman). `SKIP_SYN=1` reutiliza el netlist. Atención: también se salta
la recompilación de C++, así que no lo uses tras cambiar `sim_sys.cpp`.

### Cartuchos de prueba

En `rom/`: `testcart.s` (cartucho mínimo), `keytest.s` (muestra el código de la tecla como color de fondo) y
`mirrortest.s` (comprueba el espejo de cartuchos de 8 KB). Se ensamblan con `tools/z80asm.py`.

## Casos que se depuraron

**Menú colgado tras unos 22 cuadros.** Con la CPU enganchada al raster, una lectura del estado del VDP podía
borrar el flag de fin de cuadro recién activado y el menú esperaba para siempre. Arreglo: instantánea del estado
al empezar la lectura (`vdp18_cpuio.vhd`).

**Defender no aceptaba el 1 ni el 2.** Se cargó el juego en la simulación del sistema y se contaron los accesos a
puertos. Primero parecía que no leía el teclado, pero era un bucle de retardo de unos 4,7 s con el logo de Atari.
Con el retardo acortado en una copia de la ROM (de solo depuración, no se publica) se vio que lee `FC` y `FF` en
modo teclado y compara con `$7D` / `$77`. El core devolvía `$FD` / `$F7`: el bit 7 debe ser 0. Arreglo en
`coleco_sys.v`.

**Defender con trozos de sprites en el radar.** El juego escribe unas 900 veces por cuadro en el VDP, repartidas
por toda la pantalla: multiplexa los sprites a mitad de cuadro y lo sincroniza contando ciclos. La consola
real inserta una espera en cada ciclo M1 y otras 32 tras cada escritura al PSG; el core no, y el Z80 iba más
rápido. Se añadieron las esperas (solo en modo juego).

Lo que enseñan: antes de culpar al juego o al VDP, mira qué puertos lee y con qué valor; y un juego sensible a
los ciclos puede fallar solo por ir demasiado rápido.

## Notas de entorno (Windows)

- Python se llama con `py -I`, no `python`. Escribe siempre los archivos con `encoding='utf-8'`.
- Verilator se usa con `verilator_bin` y `VERILATOR_ROOT=C:/msys64/ucrt64/share/verilator`; no uses `cygpath` para esa
  ruta (apunta al ucrt64 de Git).
- Compilar `netlist.h` con g++ tarda más de un minuto.
- Los scripts que lanzan procesos largos desde un terminal con tiempo límite deben ir en segundo plano.
