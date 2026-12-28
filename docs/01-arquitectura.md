# Arquitectura

## Bloques

```
                +---------------------------- coleco_sys ----------------------------+
 mando    -->  | controladores                                                       |
                |                                                                     |
                |  Z80 (T80sed) <--> mapa de memoria <--> BSRAM: BIOS/menú, RAM       |
                |        |                          \--> PSRAM: cartucho (die 0)      |
                |        +--> VDP TMS9918A (vdp18) --> pixeles --> coleco2hdmi        |
                |        +--> PSG SN76489 (sn76489.v) --> muestra --> HDMI + PWM      |
                |        +--> SPI (SD) y DMA a PSRAM (solo en modo menú)              |
                +---------------------------------------------------------------------+
```

| Bloque | Archivo | Origen |
|---|---|---|
| Z80 | `src/cpu/T80*.vhd` | T80 (VHDL) |
| VDP TMS9918A | `src/vdp18/`, envoltorio `src/coleco/coleco_vdp.vhd` | vdp18 de Arnim Laeuger, tomado de ColecoVision_MiSTer |
| PSG | `src/coleco/sn76489.v` | SN76489A, ruido de TI (ver abajo) |
| Sistema | `src/board/coleco_sys.v` | propio |
| Pines, reloj, HDMI, audio, mando | `src/board/coleco_top.v`, `hdmi/`, `coleco2hdmi.v`, `hdmi_audio.v`, `coleco_pad.v`, `genesis_pad.v` | propio, HDMI de otro proyecto de la placa |
| PSRAM | `src/memory/psram_chan.vhd` | canal de acceso a las dos memorias de la placa (solo se usa la primera) |

Los avisos de terceros están en [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## Relojes

| Reloj | Frecuencia | Para qué |
|---|---|---|
| `clk27` | 27 MHz | entrada de la placa |
| `memclk` | 86,4 MHz | PSRAM |
| `clk` | 21,6 MHz | todo el sistema: el punto del VDP es `clk/4` (5,4 MHz) y el Z80 va a `clk/6` (3,6 MHz, el real es 3,58) |
| `clk_pix` | 27 MHz | HDMI 720x480p |

Los cruces entre dominios están declarados en `src/board/coleco_tn9k.sdc`.

## El raster HDMI manda

El monitor necesita un cuadro de 59,94 Hz exacto, así que el HDMI es el reloj maestro. Cada dos líneas HDMI
llega un *tick*; la máquina (Z80 y VDP juntos) ejecuta una línea del VDP (1368 ciclos de `clk`) y espera el
siguiente tick con `run = 0`. Son 262 líneas por cuadro. Así el VDP y el Z80 avanzan siempre al mismo ritmo y no
hace falta un búfer de cuadro: el VDP escribe los píxeles de la línea justo cuando el HDMI los consume.

`coleco_vdp.vhd` implementa esto: detiene el VDP en el punto `-32` de cada línea hasta que llega `line_go`
(y en la línea `-25`, hasta `frame_go`). La ventana visible va de la línea `-24` a la `215` (240 líneas) y 256
píxeles de ancho (el modo texto añade 8 de margen). El color sale como un índice de 4 bits y `coleco2hdmi.v`
lo convierte con la paleta del TMS9918A.

El PSG y el puerto SD no se detienen con `run`.

## Mapa de memoria

**Modo juego** (el de la consola):

| Dirección | Qué |
|---|---|
| `$0000-$1FFF` | BIOS, dentro del bitstream (BSRAM) |
| `$6000-$7FFF` | 1 KB de RAM repetido (BSRAM) |
| `$8000-$FFFF` | cartucho, en PSRAM (dirección de byte de la PSRAM = dirección del Z80) |
| el resto | lee `$FF` |

**Modo menú** (al encender, con S2 o con el pin 86): `$0000-$1FFF` es el programa del menú, `$8000-$BFFF` es el
área de cartucho (el Z80 puede escribirla en la PSRAM), `$C000-$FFFF` es RAM de trabajo de 8 KB.

El array de BSRAM de 16 KB es `{programa de menú, BIOS}` con el índice `{!menu, a[12:0]}`.

## Puertos de E/S

La consola decodifica solo `a[7:5]`:

| a[7:5] | Escritura | Lectura |
|---|---|---|
| `100` | modo teclado (`$80`) | |
| `101` | VDP (a0 = 0 datos, a0 = 1 control) | VDP (datos o estado) |
| `110` | modo joystick (`$C0`) | |
| `111` | PSG | controlador (a1 = 0 el 1, a1 = 1 el 2) |

La interrupción del VDP es la NMI del Z80.

**Lectura de controlador** (activa a nivel bajo):

| Modo | Bits |
|---|---|
| joystick | `{0, !botón1, 1, 1, !izquierda, !abajo, !derecha, !arriba}` |
| teclado | `{0, !botón2, 1, 1, código de tecla}` |

El bit 7 vale 0 (es la señal de cuadratura del spinner en reposo, como en la consola real): la tecla 1 lee `$7D`
y la 2 `$77`. Defender compara el byte completo, por eso importa.

Códigos del teclado numérico: `0=A 1=D 2=7 3=C 4=2 5=3 6=E 7=5 8=1 9=B *=6 #=9`, ninguna tecla `=F`.

## Esperas del Z80

En modo juego el Z80 lleva las esperas de la consola real:

- un estado de espera en cada ciclo M1 (el biestable U8A de la consola);
- 32 ciclos de CPU de espera tras cada escritura al PSG.

Sin ellas el Z80 va un 15-20 % más rápido que el real. Los juegos que cuentan ciclos contra el raster (Defender
multiplexa los sprites a mitad de cuadro) dejan de funcionar bien. El menú corre sin esperas.

## VDP

El vdp18 original es el de ColecoVision_MiSTer. Dos cambios, descritos en `THIRD_PARTY_NOTICES.md`:

- `vdp18_cpuio.vhd` toma una instantánea del estado al empezar la lectura del registro de estado y solo borra los
  flags que había en ese momento. Con la CPU enganchada al raster, una lectura podía borrar el flag de fin de
  cuadro recién activado y el menú se quedaba esperando para siempre.
- `vdp18_core.vhd` saca cuatro señales de depuración (`dbg_*`) usadas por las simulaciones y usa `entity work.`
  en las instancias (lo exige GHDL).

## PSG

SN76489A: tres tonos y un canal de ruido. El ruido es el del chip de TI (registro de 15 bits, realimentación
bit 0 xor bit 1, valor inicial `$4000`; el periodo es de 32767). La salida va al HDMI como audio de 48 kHz y a
los pines 76 y 77 mediante un convertidor sigma-delta de primer orden.
