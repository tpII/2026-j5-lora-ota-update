// Inline styles for the names of the protocol, shared by the report and its appendices.
// Change the style of every console command or message name here.

#let col-comando = rgb("#2f6b2f")
#let col-mensaje = rgb("#a3262a")

// Console command of a node, for example #cmd("load_image").
#let cmd(nombre) = text(fill: col-comando, raw(nombre, lang: none))

// Name of a LoRa message, for example #msg("HELLO").
#let msg(nombre) = text(fill: col-mensaje, raw(nombre, lang: none))
