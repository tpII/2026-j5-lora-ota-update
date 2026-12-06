// Data of the October measurements and the helpers that format it, shared by the
// measurements appendix and the data appendix.

#let campo = csv("../field_test_2026-10-11.csv", row-type: dictionary)
#let capacidad = csv("../capacity_test_2026-10-11.csv", row-type: dictionary)

#let coma(texto) = if texto == "" { "—" } else { texto.replace(".", ",") }
#let porcentaje(texto) = if texto == "" { "—" } else { str(calc.round(float(texto) * 100)) + " %" }
#let porcentaje1(texto) = coma(str(calc.round(float(texto) * 100, digits: 1))) + " %"
