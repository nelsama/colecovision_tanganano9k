# Hardware y pines

Placa: Sipeed Tang Nano 9K (Gowin GW1NR-LV9QN88PC6/I5). Los pines están en
`src/board/coleco_tn9k.cst`, y son los mismos que usan otros proyectos de la placa (SMS, PC Engine).

## Pines

| Señal | Pin | Notas |
|---|---|---|
| `clk27` | 52 | reloj de la placa |
| `btn_s1_n` | 4 | S1: reinicio (a nivel bajo) |
| `btn_s2_n` | 3 | S2: volver al menú |
| `btn_credit` | 86 | volver al menú (a nivel bajo, se combina con S2) |
| `btn_start1` | 85 | tecla 1 del teclado numérico (a nivel bajo) |
| `joy_up` | 30 | mando 1: arriba |
| `joy_down` | 33 | abajo |
| `joy_left` | 34 | izquierda |
| `joy_right` | 40 | derecha |
| `joy_fire` | 35 | botón 1 |
| `joy_btn2` | 29 | botón 2 |
| `sd_sck` | 36 | SD: reloj |
| `sd_cmd` | 37 | SD: MOSI |
| `sd_cs` | 38 | SD: selección |
| `sd_dat0` | 39 | SD: MISO |
| `uart_tx` | 17 | UART hacia el PC (el USB de la placa) |
| `uart_rx` | 18 | UART desde el PC |
| `audio_l`, `audio_r` | 77, 76 | PWM (sigma-delta); el mismo audio sale por el HDMI |
| `tmds_*` | 68-75 | HDMI |
| `led_n[0..5]` | 10, 11, 13, 14, 15, 16 | LEDs de la placa |

Todas las entradas llevan pull-up y se leen a nivel bajo: el joystick es un conjunto de contactos a masa.
Direcciones opuestas a la vez se ignoran. Los pines de la SD son los de la ranura de la propia placa y por eso
el proyecto usa SSPI y MSPI como GPIO (`use_sspi_as_gpio`, `use_mspi_as_gpio`).

## UART

El USB de la placa (el chip BL702) ofrece un puerto serie a 115200 8N1. En Windows aparece como «USB Serial
Port» (por ejemplo `COM3`); búscalo en el Administrador de dispositivos. Solo un programa puede tener el puerto
abierto a la vez.

## LEDs

Son activos a nivel bajo; encendido significa:

| LED | Significa |
|---|---|
| 0 | PLL enganchado |
| 1 | latido (parpadea) |
| 2 | algún botón o dirección pulsados |
| 3 | modo menú |
| 4 | acceso a la SD |
| 5 | apagado |

## Tarjeta SD

FAT32 (con MBR o sin particiones), nombres largos y carpetas. Es la que va en la ranura de la placa.

## Cargar el bitstream

```
programmer_cli.exe --device GW1NR-9C --operation_index 2 --fsFile build/pnr/impl/pnr/coleco_top.fs
```

(`programmer_cli.exe` está en `Gowin\Programmer\bin`; la operación 2 es la que se ha usado en este proyecto).
Recuerda que el `.fs` contiene la BIOS: no lo compartas.
