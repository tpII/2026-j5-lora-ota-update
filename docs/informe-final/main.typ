#import "@preview/barcala:0.3.0": apendice, informe, nomenclatura
#import "@preview/zero:0.7.0"

#show: informe.with(
  unidad-academica: "informática",
  asignatura: "I118 Taller de Proyecto II",
  trabajo: "Informe final",
  equipo: "Grupo J5",
  autores: (
    (
      nombre: "Bermúdez, Lautaro Joaquín",
      email: "lautarojbermudez@gmail.com",
      legajo: "01399/0",
    ),
    (
      nombre: "Majoros, Lorenzo",
      email: "lorenzomajoros@alu.ing.unlp.edu.ar",
      legajo: "03296/1",
    ),
    (
      nombre: "Seery, Juan Martín",
      email: "juan.seery@alu.ing.unlp.edu.ar",
      legajo: "03471/9",
      notas: "Autor responsable del informe",
    ),
  ),

  titulo: [LoRa OTA Update],

  fecha: "2026-12-06",
)

// Enlaces de colores
#show cite: set text(blue)
#show link: set text(blue)
#show ref: set text(blue)

// Figures, tables and listings are numbered within their top-level section (2.3, or A.1 in
// an appendix). The function has no `context` of its own, so that a reference resolves it at
// the figure and not at the place of the reference.
#set figure(numbering: numero => {
  let secciones = query(heading.where(level: 1).before(here())).filter(seccion => seccion.numbering != none)
  if secciones.len() == 0 { return numbering("1", numero) }
  let seccion = secciones.last()
  let patron = if seccion.numbering.starts-with("A") { "A.1" } else { "1.1" }
  numbering(patron, counter(heading).at(seccion.location()).first(), numero)
})
#show heading.where(level: 1): it => {
  counter(figure.where(kind: image)).update(0)
  counter(figure.where(kind: table)).update(0)
  counter(figure.where(kind: raw)).update(0)
  it
}

#set raw(lang: "cpp")
#show raw.where(block: true): set text(size: 7.5pt)
#show raw.where(block: true): block.with(
  fill: luma(248),
  inset: 6pt,
  radius: 3pt,
  width: 100%,
  breakable: true,
)

// Configuración de `zero`
#zero.set-num(decimal-separator: ",")
#zero.set-group(size: 3, separator: ".", threshold: (integer: 5, fractional: calc.inf))
#zero.set-unit(fraction: "inline")

// Numbered lists use 1. unless a chapter sets another style.
#set enum(numbering: "1.")

#v(-1em)
#outline(depth: 3)

#nomenclatura(
  ([OTA], [(_Over-the-air_) Actualización de software distribuida por un enlace inalámbrico]),
  ([MCU], [(_Micro-controller unit_) Microcontrolador]),
  ([VM], [(_Virtual machine_) Intérprete de instrucciones]),
  ([LoRa], [(_Long Range_) Modulación de radio de largo alcance]),
  ([SF], [(_Spreading factor_) Factor de dispersión]),
  ([BW], [(_Bandwidth_) Ancho de banda del canal LoRa]),
  ([CR], [(_Coding rate_) Tasa de código de la corrección de errores]),
  ([PDR], [(_Packet delivery ratio_) Fracción de paquetes entregados]),
  ([RTT], [(_Round-trip time_) Tiempo de ida y vuelta]),
  ([RSSI], [Indicador de intensidad de señal recibida]),
  ([SNR], [Relación señal a ruido]),
  ([HMAC], [Código de autenticación de mensajes basado en una función de hash]),
  ([LNA], [(_Low-noise amplifier_) Amplificador de bajo ruido]),
  ([TCXO], [Oscilador a cristal compensado en temperatura]),
  ([GPIO], [(_General-purpose input/output_) Pin digital de uso general del microcontrolador]),
  ([PWA], [(_Progressive web app_) Aplicación web instalable que funciona sin conexión]),
  ([ADR], [(_Architecture decision record_) Registro de una decisión de arquitectura]),
  ([NVS], [(_Non-volatile storage_) Memoria no volátil del ESP32]),
)

#pagebreak()
#include "capitulos/1-introduccion.typ"

#pagebreak()
#include "capitulos/2-descripcion.typ"

#pagebreak()
#include "capitulos/3-documentacion.typ"

#pagebreak()
#include "capitulos/4-otros.typ"

#pagebreak()
#show bibliography: set text(size: 9pt)
#bibliography("bibliografia.bib")

#pagebreak()
#show: apendice
#set heading(supplement: [Apéndice])

#include "capitulos/a-materiales.typ"

#pagebreak()
#include "capitulos/b-instrucciones.typ"

#pagebreak()
#include "capitulos/c-funciones.typ"

#pagebreak()
#include "capitulos/d-mediciones.typ"

#pagebreak()
#include "capitulos/e-datos.typ"
