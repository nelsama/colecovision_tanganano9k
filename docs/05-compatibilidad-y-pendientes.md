# Compatibilidad y pendientes

## Qué está probado

| Cosa | Dónde | Resultado |
|---|---|---|
| Arranque, BIOS, menú con carpetas y nombres largos | placa y simulación | funciona |
| Mando Genesis, teclado en pantalla y ayuda del menú (1.0.0) | placa | funciona |
| Defender: teclado 1/2 | placa y simulación | funciona tras poner el bit 7 a 0 |
| Defender: sprites del radar | simulación, y el autor reporta que ya funciona en la placa | tras añadir las esperas del Z80; en la simulación quedaban rayitas pequeñas ocasionales |
| Espejo de cartuchos pequeños | simulación | verificado con `rom/mirrortest.s` |
| Juegos de 8 y 16 KB (Q-bert, Donkey Kong y otros) | placa | el autor reporta que funcionan bien; no se anotó juego por juego |
| Ruido del PSG de TI | simulación (el periodo es 32767) | no se ha comparado con una consola real |

Los problemas de «Casos que se depuraron» en [04-simulacion-y-depuracion.md](04-simulacion-y-depuracion.md) se
encontraron en la placa y se reprodujeron después en la simulación para localizar la causa.

## Límites conocidos

- Cartuchos de más de 32 KB y de cambio de banco: no soportados.
- Spinner (Turbo, Super Action Baseball/Football) y volante: no hay entrada para ellos. Arrancan, pero no se
  pueden jugar bien.
- Un cartucho de 12 KB o 24 KB repite desde el principio el resto del área; una ROM real puede dejar esa zona
  distinta.
- Solo se usa una de las dos PSRAM de la placa.
- No se ha probado el segundo mando con juegos de dos jugadores en la placa, ni abrir carpetas anidadas muy
  profundas.

## Juegos para probar

Los más sensibles al comportamiento del VDP y a los tiempos del Z80:

| Juego | Qué prueba |
|---|---|
| Defender | multiplexado de sprites, lectura completa del byte del controlador |
| Time Pilot, Galaxian, Gorf, Zaxxon, Front Line | muchos sprites y desplazamiento |
| Pitfall II, Spy Hunter, BurgerTime | movimiento y música a la vez |
| Donkey Kong, Mr. Do!, Smurf, Looping | pedir 1 o 2 en el menú del juego |
| Q-bert, Super Cobra, Jukebox | 8 KB, para el espejo y el sonido |

## Trabajo futuro

- Cambio de banco y cartuchos de más de 32 KB.
- Entrada de spinner y volante (por ejemplo, dos pines).
- Verificar y ajustar el sonido en más juegos.
- Un `project_process_config.json` para el IDE de Gowin (el `.gprj` solo trae la lista de archivos).
