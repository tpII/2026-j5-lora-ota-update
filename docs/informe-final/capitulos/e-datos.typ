#import "../utils/report_helpers.typ": *
#import "../utils/measurement_data.typ": campo, capacidad, coma, porcentaje, porcentaje1

= Datos de las mediciones <apendice-datos>

== Prueba de comunicación de octubre

#figure(
  caption: [Series de ecos de la campaña de campo, en orden cronológico. PDR de ida y vuelta: respuestas sobre pedidos; «servidos»: pedidos que llegaron al nodo fijo. RSSI en dBm y SNR en dB, promedio de la serie, ida y vuelta.],
  {
    set text(size: 7.5pt)
    table(
      columns: (auto, auto, auto, auto, auto, auto, auto, auto, auto, auto),
      align: (right, left, left, right, right, right, right, right, right, right),
      stroke: none,
      inset: (x: 4pt, y: 2.5pt),
      hl,
      table.header(
        [*m*],
        [*Emisor*],
        [*SF · CR*],
        [*dBm*],
        [*Resp./ped.*],
        [*PDR*],
        [*Servidos*],
        [*RSSI ida / vuelta*],
        [*SNR ida / vuelta*],
        [*RTT (ms)*],
      ),
      hl,
      ..for r in campo {
        (
          [#r.distance_m],
          [#r.requester (#r.requester_model)],
          [SF#r.sf · 4/#r.cr],
          [#r.power_dbm],
          [#if r.requested == "" { "—" } else { r.answered + "/" + r.requested }],
          [#porcentaje(r.pdr_round_trip)],
          [#if r.served_at_responder == "" { "—" } else { r.served_at_responder }],
          [#coma(r.forward_rssi_avg) / #coma(r.reverse_rssi_avg)],
          [#coma(r.forward_snr_avg) / #coma(r.reverse_snr_avg)],
          [#coma(r.rtt_avg_ms)],
        )
      },
      hl,
    )
  },
) <tabla-campo>

== Prueba de capacidad de octubre

#figure(
  caption: [Prueba de capacidad: 300 paquetes de 239 bytes por punto, a 500 kHz y CR 4/5. La cota es la de Semtech para tramas sin separación; la separación es el tiempo entre el fin de una trama y el comienzo de la siguiente que agrega el firmware.],
  {
    set text(size: 7.5pt)
    table(
      columns: (auto, auto, auto, auto, auto, auto, auto, auto, auto, auto, auto),
      align: (left, right, right, right, right, right, right, right, right, right, right),
      stroke: none,
      inset: (x: 4pt, y: 2.5pt),
      hl,
      table.header(
        [*Sentido*],
        [*SF*],
        [*Recibidos*],
        [*PDR*],
        [*Goodput (bit/s)*],
        [*Cota (bit/s)*],
        [*Relación*],
        [*Separación (ms)*],
        [*Aire medido − calc. (µs)*],
        [*RSSI (dBm)*],
        [*SNR (dB)*],
      ),
      hl,
      ..for r in capacidad {
        (
          [#r.direction],
          [#r.sf],
          [#r.received/#r.count],
          [#porcentaje1(r.pdr)],
          [#coma(str(calc.round(float(r.goodput_bps))))],
          [#coma(str(calc.round(float(r.bound_bps))))],
          [#coma(str(calc.round(float(r.goodput_ratio) * 100, digits: 1))) %],
          [#coma(r.gap_per_packet_ms)],
          [#coma(str(calc.round(float(r.toa_avg_us) - float(r.toa_calc_us))))],
          [#coma(r.rssi_avg)],
          [#coma(r.snr_avg)],
        )
      },
      hl,
    )
  },
) <tabla-capacidad>
