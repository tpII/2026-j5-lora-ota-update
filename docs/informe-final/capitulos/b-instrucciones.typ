#import "../utils/report_helpers.typ": *

= Conjunto de instrucciones de la micro VM <apendice-instrucciones>

#set raw(lang: "txt")

Este apéndice completa la descripción de la micro VM de la @sec-vm con la codificación y el efecto de cada instrucción, con la sintaxis del lenguaje ensamblador del panel y con las fallas que puede dar un programa al ejecutarse.

== Lenguaje ensamblador

El programa se escribe con una instrucción por línea y los operandos separados por comas o por espacios. Los registros se escriben de `R1` a `R4` y los enteros, en decimal o en hexadecimal con el prefijo `0x`. Los comentarios empiezan con `;;` y los mnemónicos no distinguen mayúsculas de minúsculas. Una etiqueta es un nombre seguido de dos puntos al comienzo de una línea y nombra la dirección de la instrucción que le sigue. Los saltos y las llamadas toman una etiqueta o una dirección numérica.

El programa de la @fig-vm-ensamblador cuenta de 1 a 5 con una subrutina que muestra el registro. Se ensambla en 29 bytes, que son los que viajan en la imagen. Otro ejemplo, con pines, está en la @sec-desarrollo-vm.

#figure(
  caption: [Programa de ejemplo y bytes que produce el ensamblador, en hexadecimal.],
  [
    ```txt
    ;; Counts from 1 to 5, then waits 10 s and counts again from 6
            LOAD R2, 5          ;; 02 02 05 00 00 00
    loop:   ADDI R1, 1          ;; 10 01 01 00 00 00
            CALL show           ;; 34 1A 00
            SUBI R2, 1          ;; 12 02 01 00 00 00
            JNZ R2, loop        ;; 32 02 06 00
            HALT                ;; 00
    show:   PRINT R1            ;; 01 01
            RET                 ;; 35
    ```
  ],
) <fig-vm-ensamblador>

== Codificación

Cada instrucción empieza con un byte de código de operación y tiene una de las siete formas de la @tabla-vm-formas. Los registros se codifican con un byte, de 1 a 4. Los inmediatos son enteros de 32 bits en _little-endian_, con signo salvo el de `SLEEP`, y las direcciones son absolutas, de 16 bits en _little-endian_.

#figure(
  caption: [Formas de una instrucción. `op` es el código de operación, `r` un registro, `n` un inmediato y `a` una dirección.],
  {
    tabla(
      columns: (auto, auto, auto, auto),
      align: (left, left, center, left),
      hl,
      table.header([*Forma*], [*Bytes*], [*Largo*], [*Ejemplo*]),
      hl,
      [Sin operandos],
      [`op`],
      [1],
      [`HALT`],
      [Un registro],
      [`op r`],
      [2],
      [`PRINT R1`],
      [Dos registros],
      [`op rd rs`],
      [3],
      [`ADDR R1, R2`],
      [Dirección],
      [`op a a`],
      [3],
      [`JMP loop`],
      [Registro y dirección],
      [`op r a a`],
      [4],
      [`JZ R1, end`],
      [Inmediato sin signo],
      [`op n n n n`],
      [5],
      [`SLEEP 500`],
      [Registro e inmediato],
      [`op rd n n n n`],
      [6],
      [`ADDI R1, 5`],
      hl,
    )
  },
) <tabla-vm-formas>

== Instrucciones

En la @tabla-vm-instrucciones, `rd` es el registro que recibe el resultado, `x` es el inmediato en la variante terminada en `I` o el registro fuente en la terminada en `R`, `a` es una dirección y `rp` es el registro que lleva el número del pin de la VM.

#figure(caption: [Instrucciones de la micro VM.], {
  tabla(
    columns: (auto, auto, auto, 1fr),
    align: (left, left, center, left),
    hl,
    table.header([*Código*], [*Instrucción*], [*Bytes*], [*Efecto*]),
    hl,
    [`00`],
    [`HALT`],
    [1],
    [Detiene el programa, que vuelve a arrancar a los 10 s],
    [`01`],
    [`PRINT r`],
    [2],
    [Muestra el registro en el OLED y en la consola],
    [`02`],
    [`LOAD rd, n`],
    [6],
    [rd = n],
    [`03`],
    [`SLEEP` n],
    [5],
    [Espera n milisegundos y sigue en la instrucción siguiente],
    hl,
    [`10`, `11`],
    [`ADDI`, `ADDR`],
    [6, 3],
    [rd = rd + x],
    [`12`, `13`],
    [`SUBI`, `SUBR`],
    [6, 3],
    [rd = rd − x],
    [`14`, `15`],
    [`MULI`, `MULR`],
    [6, 3],
    [rd = rd × x],
    [`16`, `17`],
    [`DIVI`, `DIVR`],
    [6, 3],
    [rd = rd / x, truncado hacia cero],
    [`18`, `19`],
    [`MODI`, `MODR`],
    [6, 3],
    [rd = resto de rd / x, con el signo de rd],
    hl,
    [`20`, `21`],
    [`ANDI`, `ANDR`],
    [6, 3],
    [rd = rd AND x, bit a bit],
    [`22`, `23`],
    [`ORI`, `ORR`],
    [6, 3],
    [rd = rd OR x, bit a bit],
    [`24`, `25`],
    [`XORI`, `XORR`],
    [6, 3],
    [rd = rd XOR x, bit a bit],
    [`26`, `27`],
    [`SHLI`, `SHLR`],
    [6, 3],
    [Desplaza rd a la izquierda la cantidad de bits que indican los 5 bits bajos de x],
    [`28`, `29`],
    [`SHRI`, `SHRR`],
    [6, 3],
    [Desplaza rd a la derecha esa cantidad de bits, con extensión de signo],
    [`2A`],
    [`NOT rd`],
    [2],
    [Invierte todos los bits de rd],
    hl,
    [`30`],
    [`JMP a`],
    [3],
    [Salta a la dirección a],
    [`31`],
    [`JZ r, a`],
    [4],
    [Salta a la dirección a si r = 0],
    [`32`],
    [`JNZ r, a`],
    [4],
    [Salta a la dirección a si r ≠ 0],
    [`33`],
    [`JNEG r, a`],
    [4],
    [Salta a la dirección a si r < 0],
    [`34`],
    [`CALL a`],
    [3],
    [Guarda en la pila de retorno la dirección de la instrucción siguiente y salta a la dirección a],
    [`35`],
    [`RET`],
    [1],
    [Salta a la dirección que saca de la pila de retorno],
    hl,
    [`40`],
    [`PINM r, rp`],
    [3],
    [Configura el pin rp como entrada sin _pull_ si r = 0 y como salida si r ≠ 0],
    [`41`],
    [`PINR rd, rp`],
    [3],
    [rd = 1 si el pin rp está en alto y 0 si está en bajo],
    [`42`],
    [`PINW r, rp`],
    [3],
    [Pone el pin rp en alto si r ≠ 0 y en bajo si r = 0],
    hl,
  )
}) <tabla-vm-instrucciones>

Las sumas, las restas y los productos dan la vuelta en complemento a dos. El cociente o el resto con divisor 0 son una falla, y el caso de −2147483648 dividido −1 da −2147483648, con resto 0. Un pin de entrada sin nada conectado lee un valor indeterminado, porque es el circuito externo el que fija su nivel.

== Fallas de ejecución

Un programa que pasó la validación puede fallar al ejecutarse por alguna de las causas de la @tabla-vm-fallas. El evento `vm_fault` de la consola trae el nombre de la falla y la dirección de la instrucción que falló.

#figure(caption: [Fallas de un programa durante la ejecución.], {
  tabla(
    columns: (auto, 1fr),
    align: (left, left),
    hl,
    table.header([*Falla*], [*Causa*]),
    hl,
    [`division_by_zero`],
    [Cociente o resto con divisor 0],
    [`end_of_program`],
    [La ejecución llegó al final del programa sin pasar por `HALT`],
    [`stack_overflow`],
    [`CALL` con los 8 niveles de la pila de retorno ocupados],
    [`stack_underflow`],
    [`RET` con la pila de retorno vacía],
    [`invalid_pin`],
    [Instrucción de pines con un número de pin fuera de 0 a 2],
    [`pin_mode`],
    [`PINR` sobre un pin sin configurar, o `PINW` sobre un pin que no es salida],
    hl,
  )
}) <tabla-vm-fallas>

#set raw(lang: "cpp")
