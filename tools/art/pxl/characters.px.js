// (Reemplazado por tools/art/bosses15.py: sólo referencia.) 15.4: retratos de los personajes de las decisiones (data/dilemmas.json) y
// del rival final. Mismo estilo que los avatares (avatars.px.js): busto sobre
// un disco de color, luz desde arriba a la izquierda, contorno oscuro.
// Salen a assets/iconos/story/<id>.png (32x32) con tools/art/pxl/build.py.
include("palette.px.js")

const DISC = [16, 16, 15]
function disc(c, ramp) {
  const [dk, md, lt] = ramp
  c.circ(16, 16, 15, md)
  c.clip(DISC, () => { c.dither(0, 0, 32, 10, lt, md, 0.5); c.rect(0, 0, 32, 5, lt); c.dither(0, 24, 32, 8, md, dk, 0.5) })
}
function ring(c) { c.ring(16, 16, 15, "o") }

function head(c, sk, opts = {}) {
  const [sd, md, lt] = sk
  c.rect(13, 21, 6, 4, sd)
  c.ellipse(16, 14, 7, 8, md)
  c.ellipse(8, 15, 1, 2, md); c.ellipse(24, 15, 1, 2, sd)
  c.clip([19, 6, 6, 18], () => c.recolor({ [md]: sd }, (x, y) => (x - 16) * (x - 16) / 49 + (y - 14) * (y - 14) / 64 > 0.45))
  c.px(11, 10, lt); c.hline(12, 9, 3, lt)
  c.ellipse(16, 14, 7, 8, "o", true)
  c.px(8, 13, "o"); c.px(24, 13, "o")
  const ey = opts.eyeY || 14
  if (!opts.noEyes) for (const ex of [12, 19]) { c.rect(ex, ey, 2, 2, "o"); c.px(ex, ey, "W") }
  c.hline(11, ey - 2, 3, opts.brow || "m"); c.hline(19, ey - 2, 3, opts.brow || "m")
  if (opts.angry) { c.px(13, ey - 1, opts.brow || "m"); c.px(19, ey - 1, opts.brow || "m") }
  c.px(16, ey + 2, sd); c.px(17, ey + 3, sd)
  if (opts.smile !== false) { c.hline(14, ey + 5, 4, "R"); c.px(13, ey + 4, "R"); c.px(18, ey + 4, "R") }
  if (!opts.noCheeks) { c.px(11, ey + 3, "p"); c.px(21, ey + 3, "p") }
}
function body(c, col, opts = {}) {
  c.clip(DISC, () => {
    c.ellipse(16, 31, 13, 7, col[1]); c.rect(3, 29, 26, 4, col[1])
    c.clip([17, 24, 14, 9], () => c.recolor({ [col[1]]: col[0] }))
    c.hline(6, 26, 6, col[2])
    c.ellipse(16, 31, 13, 7, "o", true)
  })
  if (opts.collar) { c.poly([13, 24, 16, 28, 19, 24], opts.collar); c.line(13, 24, 16, 28, "o"); c.line(19, 24, 16, 28, "o") }
}

// Ramón: productor santiagueño, sombrero de paja, bigote, camisa a cuadros.
sprite("pj_ramon", { w: 32, h: 32 }, (c) => {
  disc(c, ["G", "n", "N"])
  body(c, ["R", "r", "p"], { collar: "r" })
  c.clip(DISC, () => { for (const x of [7, 11, 21, 25]) c.vline(x, 26, 6, "R"); c.hline(4, 29, 24, "R") })
  head(c, ["m", "S", "s"], { smile: false })
  c.hline(12, 19, 9, "m"); c.px(11, 20, "m"); c.px(21, 20, "m"); c.hline(15, 21, 3, "R")
  c.ellipse(16, 8, 7, 4, "T"); c.rect(9, 6, 15, 3, "T")
  c.rect(3, 9, 26, 2, "E"); c.hline(3, 9, 26, "e"); c.hline(9, 8, 15, "r")
  c.px(12, 5, "e"); c.hline(13, 4, 4, "e")
  c.box(9, 3, 15, 7, "o"); c.hline(3, 11, 26, "o"); c.px(2, 10, "o"); c.px(29, 10, "o")
  ring(c)
})

// Inspector Gómez: traje gris, anteojos, peinado a la gomina, corbata.
sprite("pj_gomez", { w: 32, h: 32 }, (c) => {
  disc(c, ["d", "g", "l"])
  body(c, ["u", "x", "d"], { collar: "W" })
  c.vline(16, 27, 4, "A"); c.px(16, 26, "B")
  head(c, ["S", "s", "f"], { smile: false, brow: "o" })
  c.hline(14, 20, 4, "R")
  c.box(11, 13, 4, 4, "x"); c.box(18, 13, 4, 4, "x"); c.hline(15, 14, 3, "x")
  c.ellipse(16, 8, 8, 3, "m"); c.rect(8, 8, 2, 4, "m"); c.rect(22, 8, 2, 4, "m")
  c.hline(10, 6, 12, "M"); c.hline(12, 5, 4, "t"); c.vline(19, 5, 4, "S")
  c.ellipse(16, 8, 8, 3, "o", true); c.hline(11, 10, 10, "m")
  ring(c)
})

// Marta Ledesma: intendenta, rodete, collar de perlas y banda celeste y blanca.
sprite("pj_marta", { w: 32, h: 32 }, (c) => {
  disc(c, ["A", "B", "C"])
  body(c, ["R", "r", "p"])
  c.clip(DISC, () => { c.line(8, 25, 22, 32, "C", 3); c.line(9, 25, 23, 32, "W") })
  for (const x of [12, 14, 16, 18, 20]) c.px(x, 24, "W")
  head(c, ["S", "s", "f"])
  c.ellipse(16, 9, 8, 4, "M"); c.rect(8, 9, 3, 7, "M"); c.rect(22, 9, 3, 7, "m")
  c.circ(16, 3, 3, "M"); c.px(15, 2, "t"); c.circ(16, 3, 3, "o", true)
  c.hline(11, 6, 6, "t")
  c.ellipse(16, 9, 8, 4, "o", true); c.hline(11, 11, 10, "M")
  c.px(8, 18, "Z"); c.px(24, 18, "Z")
  ring(c)
})

// Beto Funes: delegado del sindicato, barba, pelo enrulado y pañuelo rojo.
sprite("pj_beto", { w: 32, h: 32 }, (c) => {
  disc(c, ["R", "r", "p"])
  body(c, ["A", "B", "C"])
  c.clip(DISC, () => { c.poly([11, 24, 21, 24, 16, 29], "r"); c.line(11, 24, 16, 29, "o"); c.line(21, 24, 16, 29, "o") })
  head(c, ["S", "s", "f"], { brow: "o", angry: true, smile: false })
  c.ellipse(16, 20, 7, 4, "m"); c.clip([0, 17, 32, 15], () => c.ellipse(16, 20, 7, 4, "o", true))
  c.hline(14, 20, 4, "R")
  for (const [dx, dy] of [[-6, -4], [-3, -7], [1, -8], [5, -6], [7, -2], [-8, 0]]) { c.circ(16 + dx, 12 + dy, 3, "m"); c.px(15 + dx, 11 + dy, "M") }
  c.hline(11, 11, 10, "m")
  ring(c)
})

// Lola Ibarra: periodista de radio, auriculares, micrófono y cola de caballo.
sprite("pj_lola", { w: 32, h: 32 }, (c) => {
  disc(c, ["Y", "y", "Z"])
  body(c, ["V", "v", "p"])
  head(c, ["S", "s", "f"])
  c.ellipse(16, 9, 8, 4, "q"); c.rect(8, 9, 3, 7, "q"); c.rect(22, 9, 3, 5, "Y")
  c.ellipse(26, 14, 2, 5, "q"); c.ellipse(26, 14, 2, 5, "o", true)
  c.ellipse(16, 9, 8, 4, "o", true); c.hline(11, 11, 10, "q"); c.hline(11, 6, 5, "Z")
  c.line(8, 12, 16, 3, "o"); c.line(16, 3, 24, 12, "o")
  c.rect(6, 12, 3, 5, "u"); c.rect(23, 12, 3, 5, "u"); c.px(6, 12, "x"); c.px(23, 12, "x")
  c.line(8, 17, 12, 21, "o"); c.rect(11, 20, 3, 3, "u"); c.px(11, 20, "g")
  ring(c)
})

// El Tano: proveedor "sin factura", anteojos negros, cadenita de oro.
sprite("pj_tano", { w: 32, h: 32 }, (c) => {
  disc(c, ["q", "y", "Z"])
  body(c, ["o", "u", "x"], { collar: "u" })
  c.clip(DISC, () => { c.line(11, 24, 16, 28, "y"); c.line(21, 24, 16, 28, "y"); c.px(16, 28, "Z") })
  head(c, ["S", "s", "f"], { noEyes: true, smile: false })
  c.rect(10, 13, 5, 3, "o"); c.rect(18, 13, 5, 3, "o"); c.hline(15, 13, 3, "o")
  c.px(11, 13, "d"); c.px(19, 13, "d")
  c.hline(14, 20, 4, "R"); c.px(18, 19, "R")
  c.ellipse(16, 8, 8, 3, "m"); c.rect(8, 8, 2, 3, "m"); c.rect(22, 8, 3, 5, "m")
  c.hline(11, 6, 8, "M"); c.hline(12, 5, 5, "t"); c.px(20, 7, "T")
  c.ellipse(16, 8, 8, 3, "o", true); c.hline(11, 10, 10, "m")
  ring(c)
})

// Don Aníbal: meteorólogo del pueblo, boina, barba blanca y una nube.
sprite("pj_anibal", { w: 32, h: 32 }, (c) => {
  disc(c, ["B", "C", "c"])
  c.circ(6, 7, 3, "W"); c.circ(9, 6, 3, "W"); c.circ(25, 6, 2, "w")
  body(c, ["G", "n", "N"])
  head(c, ["S", "s", "f"], { smile: false })
  c.ellipse(16, 20, 7, 5, "W"); c.clip([0, 17, 32, 15], () => c.ellipse(16, 20, 7, 5, "l", true))
  c.hline(13, 18, 7, "W"); c.hline(14, 20, 4, "R")
  c.rect(8, 10, 2, 5, "l"); c.rect(23, 10, 2, 5, "l")
  c.ellipse(16, 7, 9, 3, "u"); c.px(16, 3, "u"); c.hline(10, 6, 5, "x")
  c.ellipse(16, 7, 9, 3, "o", true)
  ring(c)
})

// Ignacio Varela: presidente del Holding del Plata. Traje oscuro, canas
// peinadas hacia atrás, sonrisa torcida y prendedor de oro. Disco violeta.
sprite("pj_varela", { w: 32, h: 32 }, (c) => {
  disc(c, ["V", "v", "p"])
  body(c, ["o", "u", "x"], { collar: "W" })
  c.vline(16, 27, 4, "V"); c.px(16, 26, "v"); c.px(21, 27, "Z")
  head(c, ["S", "s", "f"], { smile: false, brow: "o", angry: true })
  c.hline(14, 20, 5, "R"); c.px(19, 19, "R")
  c.ellipse(16, 8, 8, 3, "d"); c.rect(8, 8, 2, 6, "g"); c.rect(22, 8, 2, 6, "d")
  c.hline(11, 6, 8, "g"); c.hline(12, 5, 4, "l"); c.line(18, 6, 22, 8, "x")
  c.ellipse(16, 8, 8, 3, "o", true); c.hline(10, 10, 12, "d")
  ring(c)
})

// ---- 15.4 Magnates regionales (data/magnates.json) ----

// Clotilde «La Dama del Azúcar» Aráoz: señora mayor, rodete canoso alto,
// collar de perlas, chal bordó y anteojos de marco dorado. Disco amarillo caña.
sprite("pj_araoz", { w: 32, h: 32 }, (c) => {
  disc(c, ["Y", "y", "z"])
  body(c, ["R", "r", "p"])
  c.clip(DISC, () => { c.hline(6, 26, 20, "w"); for (const x of [8, 12, 20, 24]) c.px(x, 28, "W") })
  for (const x of [12, 14, 16, 18, 20]) c.px(x, 24, "W")
  head(c, ["S", "s", "f"], { smile: false })
  c.hline(14, 20, 4, "R")
  c.box(11, 13, 4, 4, "y"); c.box(18, 13, 4, 4, "y"); c.hline(15, 14, 3, "y")
  c.ellipse(16, 9, 8, 4, "l"); c.rect(8, 9, 3, 6, "l"); c.rect(22, 9, 3, 6, "g")
  c.ellipse(16, 4, 4, 3, "l"); c.px(14, 3, "W"); c.ellipse(16, 4, 4, 3, "o", true)
  c.hline(11, 7, 6, "W")
  c.ellipse(16, 9, 8, 4, "o", true); c.hline(11, 11, 10, "l")
  c.px(8, 18, "Z"); c.px(24, 18, "Z")
  ring(c)
})

// Atilio «El Colorado» Kunz: colorado, cara roja, tirantes y sombrero de
// fieltro. Disco de tierra colorada.
sprite("pj_kunz", { w: 32, h: 32 }, (c) => {
  disc(c, ["R", "q", "p"])
  body(c, ["c", "w", "W"], { collar: "w" })
  c.vline(11, 25, 7, "M"); c.vline(21, 25, 7, "M")
  head(c, ["s", "f", "W"], { smile: false, brow: "q" })
  c.px(11, 17, "p"); c.px(12, 17, "p"); c.px(20, 17, "p"); c.px(21, 17, "p")
  c.hline(12, 19, 9, "q"); c.hline(14, 20, 4, "R")
  c.rect(8, 9, 2, 6, "q"); c.rect(22, 9, 2, 6, "q")
  c.ellipse(16, 7, 7, 3, "G"); c.rect(9, 5, 15, 3, "G"); c.hline(9, 7, 15, "R")
  c.rect(5, 9, 22, 2, "G"); c.hline(5, 9, 22, "n")
  c.box(9, 3, 15, 6, "o"); c.hline(5, 11, 22, "o")
  ring(c)
})

// Valentina «La Condesa» Bressan: pelo negro largo, saco color vino, aros de
// oro y una copa. Disco violeta oscuro.
sprite("pj_bressan", { w: 32, h: 32 }, (c) => {
  disc(c, ["V", "v", "p"])
  c.rect(7, 10, 4, 15, "o"); c.rect(21, 10, 4, 15, "o")
  body(c, ["R", "r", "p"], { collar: "o" })
  head(c, ["S", "s", "f"], { smile: false })
  c.hline(14, 20, 4, "r"); c.px(13, 19, "r")
  c.ellipse(16, 8, 8, 4, "o"); c.rect(8, 8, 3, 8, "o"); c.rect(21, 8, 3, 8, "o")
  c.line(13, 5, 19, 9, "u"); c.hline(12, 5, 3, "x")
  c.px(8, 18, "Z"); c.px(24, 18, "Z")
  c.vline(26, 23, 5, "l"); c.ellipse(26, 21, 2, 2, "r"); c.px(25, 20, "W")
  ring(c)
})

// Graciela «La Tormenta» Lofredo: pelo corto plateado, campera polar con
// capucha de piel, mirada dura. Disco celeste glaciar.
sprite("pj_lofredo", { w: 32, h: 32 }, (c) => {
  disc(c, ["A", "C", "c"])
  c.circ(6, 6, 1, "W"); c.circ(26, 9, 1, "W"); c.px(10, 3, "W")
  body(c, ["A", "B", "C"])
  c.clip(DISC, () => { c.ellipse(16, 25, 12, 3, "w"); c.ellipse(16, 25, 12, 3, "l", true) })
  head(c, ["S", "s", "f"], { smile: false, brow: "x", angry: true })
  c.hline(14, 20, 4, "R")
  c.ellipse(16, 8, 8, 3, "l"); c.rect(8, 8, 2, 4, "l"); c.rect(22, 8, 2, 4, "g")
  c.line(10, 6, 15, 10, "g"); c.hline(12, 5, 4, "W")
  c.ellipse(16, 8, 8, 3, "o", true); c.hline(10, 10, 6, "l")
  ring(c)
})

// Facundo «El Toro» Irigoyen: estanciero corpulento, sombrero de ala ancha
// oscuro, bigote espeso y poncho rojo. Disco verde pampa.
sprite("pj_irigoyen", { w: 32, h: 32 }, (c) => {
  disc(c, ["G", "n", "N"])
  body(c, ["R", "r", "p"])
  c.clip(DISC, () => { c.hline(4, 28, 24, "o"); c.hline(4, 29, 24, "y"); c.hline(4, 30, 24, "o") })
  head(c, ["m", "S", "s"], { smile: false, brow: "o", angry: true })
  c.rect(11, 18, 11, 2, "o"); c.px(10, 19, "o"); c.px(22, 19, "o"); c.hline(14, 21, 4, "R")
  c.ellipse(16, 6, 7, 3, "m"); c.rect(9, 4, 15, 4, "m"); c.hline(9, 7, 15, "o")
  c.rect(3, 8, 26, 2, "m"); c.hline(3, 8, 26, "M")
  c.box(9, 2, 15, 6, "o"); c.hline(3, 10, 26, "o")
  ring(c)
})
