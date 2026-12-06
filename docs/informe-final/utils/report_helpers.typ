// Macros, colours and diagram helpers shared by main.typ and the chapters in capitulos/.
// A chapter starts with: #import "../utils/report_helpers.typ": *

#import "@preview/cetz:0.3.4"
#import "@preview/fletcher:0.5.8" as fletcher: diagram, edge, node
#import "@preview/lilaq:0.5.0" as lq
#import "@preview/zero:0.7.0"
#import zero: num, quan, zi
#import "text_styles.typ": cmd, msg

// Marcador para todo lo que falta completar o averiguar antes de la entrega.
// Buscar "pend[" en capitulos/ para encontrarlos todos.
#let pend(body) = highlight(fill: yellow.lighten(30%))[*Pendiente:* #body]
#let lolo(body) = highlight(fill: purple.lighten(40%))[*Lolo dice:* #body]

#let tabla(..args) = {
  set text(size: 9pt)
  table(stroke: none, ..args)
}
#let hl = table.hline()

// Colores de los esquemas: uno por tipo de componente y de bus.
#let col-mcu = (fill: rgb("#dbe7f5"), stroke: rgb("#2b5797"))
#let col-radio = (fill: rgb("#fde2c8"), stroke: rgb("#c25a00"))
#let col-rf = (fill: rgb("#fbcfa6"), stroke: rgb("#9a3d00"))
#let col-oled = (fill: rgb("#dcecd8"), stroke: rgb("#2f6b2f"))
#let col-power = (fill: rgb("#fff3c4"), stroke: rgb("#9a7300"))
#let col-usb = (fill: rgb("#e6e6ea"), stroke: rgb("#4b4b57"))
#let col-antena = (fill: rgb("#ece0f5"), stroke: rgb("#6a3d99"))
#let col-panel = (fill: rgb("#d6f0ef"), stroke: rgb("#0f6e6a"))
#let bus-spi = rgb("#c25a00")
#let bus-i2c = rgb("#2f6b2f")
#let bus-power = rgb("#9a7300")
#let bus-usb = rgb("#4b4b57")
#let bus-rf = rgb("#6a3d99")
#let bus-control = rgb("#b3261e")
// De quién es cada función en el gráfico de procesos y funciones.
#let col-propio = (fill: rgb("#dbe7f5"), stroke: rgb("#2b5797"))
#let col-terceros = (fill: rgb("#fde2c8"), stroke: rgb("#c25a00"))
#let col-plataforma = (fill: rgb("#f1f1f4"), stroke: rgb("#4b4b57"))

// Sequence diagrams with an operator, nodes, a USB cable and radio links.

#let icono-operador = cetz.canvas(length: 1pt, {
  import cetz.draw: *
  let trazo = 0.7pt + col-terceros.stroke
  rect((2.5, 3.2), (15.5, 12), radius: 1, stroke: trazo, fill: white)
  rect((4.3, 4.8), (13.7, 10.4), stroke: none, fill: col-terceros.fill)
  line((0, 0.6), (2.5, 3.2), (15.5, 3.2), (18, 0.6), close: true, stroke: trazo, fill: col-terceros.stroke)
})

#let icono-nodo = cetz.canvas(length: 1pt, {
  import cetz.draw: *
  let trazo = 0.7pt + col-propio.stroke
  // Antenna
  line((2, 4), (2, 15), stroke: (paint: col-propio.stroke, thickness: 2pt, cap: "round"))
  line((2, 3.5), (5, 3.5), stroke: 1.2pt + col-propio.stroke)
  // Board and display
  rect((5, 0), (20, 8.5), radius: 1.2, stroke: trazo, fill: col-propio.stroke)
  rect((8, 2), (17.5, 6.5), radius: 0.6, stroke: none, fill: white)
})

// Number of a step of a sequence, in a green circle centred on the capital letters of the text around it.
// The box takes the baseline of the digit, which is smaller than the text, so it is raised slightly.
#let paso(numero) = box(
  baseline: -0.07em,
  circle(
    radius: 0.55em,
    inset: 0pt,
    stroke: 0.5pt + col-oled.stroke,
    fill: white,
    align(center + horizon, text(
      size: 0.8em,
      weight: "bold",
      fill: col-oled.stroke,
      top-edge: "cap-height",
      bottom-edge: "baseline",
      str(numero),
    )),
  ),
)
#let operador(id, nombre, detalle: none) = (id: id, tipo: "operador", nombre: nombre, detalle: detalle)
#let nodo(id, nombre, detalle: none) = (id: id, tipo: "nodo", nombre: nombre, detalle: detalle)
#let mensaje(desde, hasta, texto, punteado: false) = (
  tipo: "mensaje",
  desde: desde,
  hasta: hasta,
  texto: texto,
  punteado: punteado,
)
#let evento(desde, hasta, texto) = mensaje(desde, hasta, texto, punteado: true)
#let accion(en, texto) = (tipo: "accion", en: en, texto: texto)
#let etapa(texto) = (tipo: "etapa", texto: texto)

#let secuencia(participantes, pasos, pesos: auto, pie: true) = layout(size => {
  let cm(largo) = largo / 1cm
  let ancho-total = cm(size.width)
  let cantidad = participantes.len()
  let pesos = if pesos == auto { (1,) * (cantidad - 1) } else { pesos }

  let cuerpo(participante) = {
    let icono = if participante.tipo == "operador" { icono-operador } else { icono-nodo }
    let nombre = grid(
      columns: 2,
      column-gutter: 4pt,
      align: horizon,
      icono, participante.nombre,
    )
    if participante.detalle == none {
      nombre
    } else {
      grid(
        columns: 1,
        row-gutter: 3pt,
        align: center,
        nombre,
        emph(participante.detalle),
      )
    }
  }
  let alto-cuerpo = calc.max(..participantes.map(p => measure(cuerpo(p)).height))
  let etiqueta(participante) = {
    let color = if participante.tipo == "operador" { col-terceros } else { col-propio }
    box(
      fill: color.fill,
      stroke: 0.6pt + color.stroke,
      radius: 2pt,
      inset: (x: 5pt, y: 4pt),
      height: alto-cuerpo + 8pt,
      align(horizon, cuerpo(participante)),
    )
  }
  let etiquetas = participantes.map(etiqueta)
  let anchos = etiquetas.map(e => cm(measure(e).width))
  let alto-etiqueta = calc.max(..etiquetas.map(e => cm(measure(e).height)))

  // Lifeline positions: the first and last labels touch the edges of the diagram.
  let inicio = anchos.first() / 2
  let fin = ancho-total - anchos.last() / 2
  let suma = pesos.sum()
  let x = (inicio,)
  for peso in pesos {
    x.push(x.last() + (fin - inicio) * peso / suma)
  }
  let posicion = (:)
  for (indice, participante) in participantes.enumerate() {
    posicion.insert(participante.id, x.at(indice))
  }

  let gris = luma(110)
  let margen = 0.12
  cetz.canvas(length: 1cm, {
    import cetz.draw: *

    let cabecera(y, enlaces) = {
      for (indice, e) in etiquetas.enumerate() {
        content((x.at(indice), y), e, anchor: "north")
      }
      if not enlaces { return }
      let medio = y - alto-etiqueta / 2
      for indice in range(cantidad - 1) {
        let izquierda = x.at(indice) + anchos.at(indice) / 2
        let derecha = x.at(indice + 1) - anchos.at(indice + 1) / 2
        let centro = (izquierda + derecha) / 2
        if participantes.at(indice).tipo == "operador" or participantes.at(indice + 1).tipo == "operador" {
          // USB cable with a plug at each end.
          let enchufe = 0.2
          line((izquierda + enchufe, medio), (derecha - enchufe, medio), stroke: 1.1pt + luma(70))
          rect(
            (izquierda, medio - 0.075),
            (izquierda + enchufe, medio + 0.075),
            stroke: 0.5pt + luma(70),
            fill: luma(215),
          )
          rect((derecha - enchufe, medio - 0.075), (derecha, medio + 0.075), stroke: 0.5pt + luma(70), fill: luma(215))
          content((centro, medio + 0.08), text(size: 6pt, fill: luma(70))[USB Serial], anchor: "south")
        } else {
          // Radio link: its name between three waves on each side.
          let nombre = text(size: 6pt, weight: "bold", fill: col-propio.stroke)[LoRa]
          let mitad = cm(measure(nombre).width) / 2 + 0.03
          content((centro, medio), nombre)
          for radio in (0.09, 0.17, 0.25) {
            arc(
              (centro + mitad, medio),
              start: -45deg,
              stop: 45deg,
              radius: radio,
              anchor: "origin",
              stroke: 0.8pt + col-propio.stroke,
            )
            arc(
              (centro - mitad, medio),
              start: 135deg,
              stop: 225deg,
              radius: radio,
              anchor: "origin",
              stroke: 0.8pt + col-propio.stroke,
            )
          }
        }
      }
    }

    cabecera(0, true)
    let y = -alto-etiqueta - 0.25
    let dibujos = ()
    for paso in pasos {
      if paso.tipo == "mensaje" {
        let (a, b) = (posicion.at(paso.desde), posicion.at(paso.hasta))
        let ancho = calc.abs(b - a) - 2 * margen
        let texto = block(width: ancho * 1cm, {
          set par(justify: false, leading: 0.45em)
          set text(hyphenate: false)
          align(center, paso.texto)
        })
        let alto = cm(measure(texto).height)
        y -= alto + 0.13
        content(((a + b) / 2, y + 0.07), texto, anchor: "south")
        line(
          (a, y),
          (b, y),
          stroke: (paint: black, thickness: 0.6pt, dash: if paso.punteado { "dashed" } else { none }),
          mark: (end: "stealth", fill: black, scale: 0.9),
        )
        y -= 0.24
      } else if paso.tipo == "accion" {
        let centro = posicion.at(paso.en)
        let texto = box(
          fill: white,
          stroke: 0.5pt + gris,
          radius: 2pt,
          inset: (x: 4pt, y: 3pt),
          paso.texto,
        )
        let medida = measure(texto)
        let (ancho, alto) = (cm(medida.width), cm(medida.height))
        let izquierda = calc.max(0, calc.min(centro - ancho / 2, ancho-total - ancho))
        dibujos.push((izquierda + ancho / 2, y - alto / 2, texto))
        y -= alto + 0.24
      } else {
        y -= 0.06
        let texto = box(
          fill: white,
          stroke: 0.5pt + black,
          inset: (x: 6pt, y: 3pt),
          text(weight: "bold", paso.texto),
        )
        let alto = cm(measure(texto).height)
        dibujos.push((ancho-total / 2, y - alto / 2, texto, true))
        y -= alto + 0.24
      }
    }
    y -= 0.05

    // Lifelines go behind the actions and the stage titles.
    on-layer(-1, {
      for centro in x {
        line((centro, -alto-etiqueta), (centro, y), stroke: (paint: gris, thickness: 0.5pt, dash: "dashed"))
      }
    })
    for dibujo in dibujos {
      if dibujo.len() == 4 {
        for desvio in (-0.035, 0.035) {
          line((0, dibujo.at(1) + desvio), (ancho-total, dibujo.at(1) + desvio), stroke: 0.5pt + black)
        }
      }
      content((dibujo.at(0), dibujo.at(1)), dibujo.at(2))
    }
    if pie { cabecera(y, true) }
  })
})
