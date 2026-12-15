# Código de terceros

| Parte | Origen | Licencia |
|---|---|---|
| `src/vdp18/` (TMS9918A) | vdp18 de Arnim Laeuger, copiado de ColecoVision_MiSTer (MiSTer-devel). Cambios: salidas `dbg_*` en `vdp18_core.vhd`, instancias con `entity work.`, y en `vdp18_cpuio.vhd` la lectura de estado usa una copia tomada al empezar la lectura y solo borra esos flags (evita perder el flag de fin de cuadro); nada más | tipo BSD (ver el encabezado de cada archivo y `src/vdp18/COPYING`: se debe conservar el aviso de copyright) |
| `src/cpu/` (Z80, T80) | Daniel Wallner, vía SMS_tanganano9k | ver el encabezado de cada archivo |
| `src/coleco/sn76489.v` | SMS_tanganano9k | Apache 2.0 (`LICENSE-APACHE-2.0.txt`) |
| `src/board/hdmi/`, `src/memory/psram_chan.vhd` | fpga-6502-16k / SMS_tanganano9k | Apache 2.0 |

La BIOS (`coleco.rom`) y las ROMs de juegos no se distribuyen.
