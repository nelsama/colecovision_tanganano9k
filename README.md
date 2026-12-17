# ColecoVision para la Tang Nano 9K (en desarrollo)

Núcleo de ColecoVision para la Sipeed Tang Nano 9K, con cartuchos desde la SD, HDMI 480p con audio,
mando por pines y teclado numérico por UART. Parte del proyecto SMS_tanganano9k (mismo Z80 T80, PSG,
HDMI, PSRAM y cargador SD).

## Estado

| Fase | Estado |
|---|---|
| 1. Esqueleto: Z80, mapa de memoria Coleco, puertos, PSG, mandos, HDMI, SD/PSRAM | compila, 0 violaciones de tiempo |
| 2. VDP TMS9918A (vdp18 de Arnim Laeuger, `src/vdp18/`, envuelto en `src/coleco/coleco_vdp.vhd`) | simulado con GHDL (`bash sim/vdp/run.sh`): Graphics I, sprites y bloqueo al raster HDMI bien |
| 3. BIOS en el bitstream y cartucho en PSRAM | simulado: la BIOS arranca y ejecuta un cartucho |
| 4. Menú con carpetas y carga desde la SD (`menu/`, C con SDCC, 6,4 KB) | simulado con una imagen FAT32: lista con carpetas y nombres largos, selección con el mando, carga de Zaxxon (la BIOS muestra su título) |
| 5. Teclado por UART (teclado numérico, botones, segundo mando) y pin 85 = tecla 1 | probado con Verilator (`bash sim/uart/run.sh`) |
| 6. Pulido: ruido del PSG de TI, esperas del Z80 como la consola real, espejo de cartuchos < 32 KB | simulado (espejo comprobado con un cartucho de prueba, `rom/mirrortest.s`); pendiente: bancos > 32 KB, spinner |

Las fases 1 a 4 cargan y se ven bien en la placa (probado por el autor). De la fase 5, el UART y el teclado funcionan en placa (Defender arranca con 1/2). El sonido y la fase 6 no están probados en placa.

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
| botón 1 | abre la carpeta o carga el juego |
| botón 2 | vuelve a la carpeta anterior |
| S2 o pin 86 | vuelve al menú desde un juego |

Límites: cartuchos de 1 KB a 32 KB (con o sin cabecera de copiador de 512 bytes), 6 niveles de carpetas.
Los cartuchos con cambio de banco y los de más de 32 KB no están soportados. Si el cartucho es menor de
32 KB, se repite sobre el resto del área (espejo, como el cartucho real).

`MENU_CFLAGS=-DDEBUG bash menu/build.sh` muestra en pantalla el estado del mando y un contador de cuadros.

## Documentación

En [docs/](docs/README.md): arquitectura, pines, menú y cargador, simulación y depuración, compatibilidad.

## Teclado por UART

El USB de la placa es un puerto serie, 115200 8N1 (pines 17 TX y 18 RX; en Windows por ejemplo `COM3`). Al
arrancar, la placa manda una ayuda; `?` la repite. Solo un programa puede tener el puerto abierto.

| Tecla | Efecto |
|---|---|
| `0`-`9`, `*`, `#` | teclado numérico |
| `w a s d` o flechas | arriba, izquierda, abajo, derecha |
| espacio, `z`, Enter | botón 1 (en el menú: abrir) |
| `x`, Backspace, Del | botón 2 (en el menú: atrás) |
| `c` | a qué mando van las teclas: 1, 2 o ambos (el menú siempre vuelve al 1) |
| `m` | volver al menú |
| `?` | repetir la ayuda |

Cada carácter mantiene su tecla 100 ms (teclado numérico: 300 ms); la repetición del terminal la mantiene apretada. Las teclas se suman
a las del mando por pines (que es el mando 1). Pin 85 = tecla 1 del teclado numérico, pin 86 = volver al menú.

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
