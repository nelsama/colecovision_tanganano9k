# Documentación

Para quien quiera entender, compilar o ampliar el core de ColecoVision de la Tang Nano 9K. Para usarlo sin
más (menú, teclado por UART, BIOS) basta el [README](../README.md) de la raíz.

| Documento | Contenido |
|---|---|
| [01-arquitectura.md](01-arquitectura.md) | Bloques, relojes, bloqueo al raster HDMI, mapa de memoria, puertos, VDP, PSG, esperas del Z80 |
| [02-hardware-y-pines.md](02-hardware-y-pines.md) | Pines de la placa, cableado del joystick, la SD, el UART, el audio y los LEDs |
| [03-menu-y-cargador.md](03-menu-y-cargador.md) | Cómo funciona el menú de la SD, el cargador a PSRAM, límites y cómo se compila |
| [04-simulacion-y-depuracion.md](04-simulacion-y-depuracion.md) | Pruebas con GHDL, Verilator y el netlist de Gowin; cómo se depuró Defender |
| [05-compatibilidad-y-pendientes.md](05-compatibilidad-y-pendientes.md) | Qué está probado, qué no, límites conocidos y trabajo futuro |
| [09-HDMI-COMPLETO.md](09-HDMI-COMPLETO.md) | Guía para integrar el transmisor HDMI (imagen y audio) en otros proyectos |

**Privacidad.** El `.fs` que sale de la compilación lleva dentro la BIOS de ColecoVision. No se publica ni se
comparte, igual que la BIOS, las ROMs de juegos y `rom/rom.hex`. El `.gitignore` ya los excluye.
