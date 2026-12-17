# Menú y cargador de la SD

El menú es un programa en C (SDCC) que corre en el propio Z80 del core, en modo menú. Lee la SD, muestra la
lista, copia el cartucho elegido a la PSRAM y reinicia en modo juego. No hay un procesador aparte.

## Archivos

| Archivo | Qué hace |
|---|---|
| `menu/menu.c` | interfaz: lista, cursor, páginas, carpetas, lectura del mando, SPI de la SD |
| `menu/fat.c`, `fat.h` | FAT32: MBR o sin particiones, nombres largos, carpetas, carga del cartucho |
| `menu/crt0.s` | arranque, `launch()` |
| `menu/make_font.py`, `font.s` | tipografía; los caracteres 128-223 son la versión invertida para la selección |
| `menu/build.sh` | compila y genera `rom/rom.hex` y `src/board/rom_cfg.vh` |

El programa debe caber en 8 KB (ahora ocupa unos 6,5 KB). El menú usa el modo Graphics I del VDP y los puertos de
controlador como cualquier juego.

## Puertos del cargador (solo en modo menú)

| Puerto | Escritura | Lectura |
|---|---|---|
| `$10` | enviar un byte por SPI | último byte recibido |
| `$11` | bit 0 = CS (1 = alto), bit 1 = reloj rápido | bit 7 = SPI o DMA ocupados |
| `$12`, `$13`, `$14` | dirección de byte de la PSRAM, baja, media, alta | |
| `$15` | copiar 512 bytes de la SPI a la PSRAM (la dirección avanza) | |
| `$17` | | último byte, y envía `$FF` (para `INIR`) |
| `$18` | salir del menú: reinicia y ejecuta el juego | |

La copia (`sd_dma` en `menu.c`) lee un sector de la SD directamente a la PSRAM sin pasar por el Z80.

## Carga de un juego

1. Se localiza el archivo en la FAT y se comprueba el tamaño: de 1 KB a 32 KB. Si el tamaño es múltiplo de 512
   más 512, se salta la cabecera de copiador de 512 bytes.
2. Se copian los sectores a la PSRAM desde `$8000` con `sd_dma`.
3. Si el juego mide menos de 32 KB, se repite desde el principio sobre el resto del área (`$8000-$FFFF`). Es
   un espejo: el cartucho real no decodifica las líneas altas de dirección. Para un archivo de 8 KB queda
   repetido 4 veces, para 16 KB 2 veces. Con tamaños que no son potencia de dos (12 KB, 24 KB) el resto repite
   desde el principio del archivo.
4. `launch()` escribe el registro 1 del VDP en `$80` y hace `out ($18),a`: el sistema reinicia en modo juego y la
   BIOS arranca el cartucho.

## Límites

- Cartuchos de 1 KB a 32 KB. No hay soporte para los de más de 32 KB ni para los de cambio de banco.
- 6 niveles de carpetas y 16 entradas por pantalla; el filtro es `.COL`, `.ROM` y `.BIN`.
- FAT32 solamente.

## Compilar

```
bash menu/build.sh
```

Necesita SDCC, Python (`py`) y la BIOS en `bios/coleco.rom` (8192 bytes, o la ruta en `COLECO_BIOS`). Deja
`rom/rom.hex` y `src/board/rom_cfg.vh`, que el bitstream lee al sintetizar. **No encadenes la salida del script con
tuberías como `head`: lo cortan con SIGPIPE y el menú puede quedar a medias.** Con
`MENU_CFLAGS=-DDEBUG bash menu/build.sh` se muestra el estado del mando y un contador de cuadros.

`rom/build.sh` hace lo mismo pero con `rom/bringup.s` en lugar del menú (pantalla de prueba); no lo ejecutes
después de `menu/build.sh` si quieres conservar el menú en el bitstream.
