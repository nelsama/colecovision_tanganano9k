# ColecoVision para la Tang Nano 9K (en desarrollo)

Núcleo de ColecoVision para la Sipeed Tang Nano 9K, con cartuchos desde la SD, HDMI 480p con audio,
mando Sega Genesis de 6 botones y teclado numérico en pantalla. Versión 1.0.0. Parte del proyecto SMS_tanganano9k (mismo Z80 T80, PSG,
HDMI, PSRAM y cargador SD).

## Estado

| Fase | Estado |
|---|---|
| 1. Esqueleto: Z80, mapa de memoria Coleco, puertos, PSG, mandos, HDMI, SD/PSRAM | compila, 0 violaciones de tiempo |
| 2. VDP TMS9918A (vdp18 de Arnim Laeuger, `src/vdp18/`, envuelto en `src/coleco/coleco_vdp.vhd`) | simulado con GHDL (`bash sim/vdp/run.sh`): Graphics I, sprites y bloqueo al raster HDMI bien |
| 3. BIOS en el bitstream y cartucho en PSRAM | simulado: la BIOS arranca y ejecuta un cartucho |
| 4. Menú con carpetas y carga desde la SD (`menu/`, C con SDCC, 6,4 KB) | simulado con una imagen FAT32: lista con carpetas y nombres largos, selección con el mando, carga de Zaxxon (la BIOS muestra su título) |
| 5. Mando Genesis y teclado numérico en pantalla (`src/board/coleco_pad.v`) | simulado y probado en la placa |
| 6. Pulido: ruido del PSG de TI, esperas del Z80 como la consola real, espejo de cartuchos < 32 KB | simulado (espejo comprobado con un cartucho de prueba, `rom/mirrortest.s`); pendiente: bancos > 32 KB, spinner |

Las fases 1 a 5 cargan y funcionan en la placa (probado por el autor). El control por teclado desde el PC (UART) se quitó en la 1.0.0.

## Compilar

```
bash menu/build.sh      # menú de la SD + BIOS -> rom/rom.hex y src/board/rom_cfg.vh
bash tools/build.sh     # bitstream: build/pnr/impl/pnr/coleco_top.fs
```

Requisitos: Gowin EDA 1.9.12.03, SDCC, Python (`py`), y para las pruebas MSYS2 con GHDL y g++.

`tools/build.sh` es la forma soportada de compilar. El `COLECO_TN9K.gprj` solo trae la lista de archivos; si abres el
proyecto en el IDE de Gowin, configura en *Project > Configuration*: dispositivo GW1NR-LV9QN88PC6/I5 (versión C),
módulo superior `coleco_top`, estándar Verilog SystemVerilog 2017, ruta de includes `src/board`, *Place Option* 1,
*Route Option* 1, *Timing Driven* activo, y SSPI y MSPI como GPIO (los pines de la SD los usan).

## Menú

Muestra carpetas (con `/` delante) y archivos `.col`, `.rom` y `.bin` de una SD FAT32 (MBR o sin particiones),
16 por pantalla, con nombres largos.

| Mando | Acción |
|---|---|
| arriba / abajo | mueve el cursor (se repite al mantener) |
| izquierda / derecha | página anterior / siguiente |
| **B** o **Start** | abre la carpeta o carga el juego |
| **C** | vuelve a la carpeta anterior |

Límites: cartuchos de 1 KB a 32 KB (con o sin cabecera de copiador de 512 bytes), 6 niveles de carpetas.
Los cartuchos con cambio de banco y los de más de 32 KB no están soportados. Si el cartucho es menor de
32 KB, se repite sobre el resto del área (espejo, como el cartucho real).

`MENU_CFLAGS=-DDEBUG bash menu/build.sh` muestra en pantalla el estado del mando y un contador de cuadros.

## Documentación

En [docs/](docs/README.md): arquitectura, pines, menú y cargador, simulación y depuración, compatibilidad.

## Mando y teclado en pantalla

Mando Sega Genesis de 6 botones (DB9; SELECT, el pin 7, va al pin 41) o joystick de Atari.

| Genesis | En el juego | Con el teclado abierto |
|---|---|---|
| Cruceta | joystick | elegir tecla |
| **B** | disparo 1 | pulsar la tecla (al soltar se cierra) |
| **C** | disparo 2 | cerrar |
| **Start** | tecla **1** | — |
| **A** | abrir el teclado | cerrar |
| **X** (0,4 s) | menú de juegos | menú de juegos |
| **Y + Z** (2 s) | salir del núcleo | salir del núcleo |

El teclado en pantalla tiene las 12 teclas del mando de ColecoVision (`1`-`9`, `*`, `0`, `#`). Pin 85 = tecla 1,
S2 o pin 86 = menú (2 s: salir). Salir del núcleo baja `RECONFIG_N` (pin 9) y la placa vuelve a cargar la flash
interna. Solo hay un mando.

## BIOS

La BIOS va **dentro del bitstream** (BSRAM). Pon `coleco.rom` (8192 bytes) en `bios/` (o usa
`COLECO_BIOS=ruta`) y ejecuta `bash menu/build.sh`. **El `.fs` que sale contiene la BIOS de ColecoVision:
es privado, no lo publiques ni lo compartas.** `bios/` está en `.gitignore`.

El array de 16 KB es {programa de menú, BIOS}: en modo menú el Z80 ve el programa en `$0000-$1FFF`, en
modo juego ve la BIOS. El programa de menú puede medir hasta 8 KB.

## Pantalla de prueba sin menú

`bash rom/build.sh` (en vez de `menu/build.sh`) deja `rom/bringup.s`: bloques, una bola que se mueve con el
joystick y el fondo que cambia de color. Botón 1 copia un cartucho mínimo a la PSRAM y arranca la BIOS
(pantalla amarilla = la BIOS lo ejecutó); botón 2 arranca la BIOS sin cartucho. S2 o pin 86 vuelven.

## Simulación

- `bash sim/vdp/run.sh`: el VDP solo, con GHDL; deja `build/vdp/frame.png`.
- Sistema completo desde el netlist de Gowin:
  `py -I sim/mkimg.py build/sim/sd.img a.col carpeta::b.col`, luego
  `SDIMG=<ruta absoluta> bash sim/run_sys.sh <cuadros> 02@30-31 10@45-46`
  (mando: 01 arriba, 02 abajo, 04 izquierda, 08 derecha, 10 botón 1, 20 botón 2). Un cuadro tarda unos
  3 s. `SHOT=35,60` guarda además esos cuadros.

## Notas de diseño

- Los puertos de controlador devuelven el bit 7 a 0 (señal del spinner en reposo), como la consola real: la tecla 1
  lee `$7D` y la 2 `$77`. Defender compara el byte completo y con el bit 7 a 1 no aceptaba el teclado.
- En modo juego el Z80 lleva las esperas de la consola: un estado extra en cada ciclo M1 y 32 ciclos tras cada
  escritura al PSG. Defender multiplexa los sprites a mitad de cuadro contando ciclos; sin las esperas el Z80 iba
  más rápido que el real y salían trozos de sprites sueltos en el radar. El menú corre sin esperas.
- Los cartuchos de menos de 32 KB se repiten sobre el resto del área `$8000-$FFFF` (el cartucho real no decodifica
  las líneas altas de dirección).
- El ruido del PSG es el del SN76489A (LFSR de 15 bits, realimentación bit0 xor bit1, inicio `$4000`).

- El raster HDMI manda: el VDP y la CPU avanzan una línea por tick (`coleco_vdp.vhd`).
- vdp18 se modificó para no perder el flag de fin de cuadro: con la CPU enganchada al raster, una lectura
  de estado podía borrar el flag recién activado y el menú se quedaba esperando (ver `THIRD_PARTY_NOTICES.md`).
- Códigos del teclado numérico (lo que lee el puerto): 0=A 1=D 2=7 3=C 4=2 5=3 6=E 7=5 8=1 9=B *=6 #=9, ninguna=F.
