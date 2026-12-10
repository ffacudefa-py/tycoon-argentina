# Economía y balance

## Números

- Precios, costos y premios en **pesos enteros, int64**: sin errores de redondeo
  acumulados. Las fracciones (precios con centavos, multiplicadores) se acumulan en
  un `carry` por negocio y se acreditan al llegar a $1.
- **Tope: $999 mil T = 9,99e23** (`balance.max_money`, `Economy.MAX_MONEY`). No entra
  en un int64 (máx. ~9,2e18), así que desde 15.5 el **saldo y los acumulados**
  (`money`, `run_earned`, `lifetime_earned`, `run_spent`, ingresos/gastos por
  categoría) son float de doble precisión: exactos al peso hasta 9e15 y con error
  relativo ~1e-16 por encima. `earn()` satura en el tope; `spend()` nunca deja
  negativo. La compra más cara del contenido actual es ~$289 mil B (mejora de la
  panadería), muy por debajo.
- Guardado: los montos van como texto con todos los dígitos (`Economy.f2s`, "%.0f");
  `s2f` lee también los enteros-texto de partidas viejas. A Firestore (`money`,
  `lifetime`, que las reglas exigen int) van saturados con `Economy.clamp_int`.
- Formato: `$950`, `$12,5 mil`, `$3,4 M`, `$2,1 mil M`, `$7 B` (billón), `mil B`, `T`, `mil T`.
  Los saldos redondean hacia abajo y los precios hacia arriba.

## Ritmo de ganancias (0.7)

`balance.income_rate = 0.8`: precios de venta, costo de mercadería, sueldos de
candidatos nuevos y premios fijos (misiones, logros, tutorial) se multiplican por 0,8.
El margen de cada producto no cambia y la ganancia neta queda en 80 %, mientras que
los costos de niveles, mejoras, negocios, zonas y contrataciones y los umbrales de
etapa siguen igual: todo tarda ~25 % más (1 / 0,8). Los premios "X segundos de
ingreso" (diarios, anuncios, mates de amigos) acompañan solos. La migración v2→v3
baja también los sueldos de empleados y candidatos ya guardados.

## Fórmulas (todas parametrizadas en `data/`)

- Clientes por ciclo = nivel × (1 + mejoras de unidades).
- Ciclo = ciclo_base / (hitos × (1 + mejoras + empleados) × eventos), mínimo 0,1 s.
  Hitos: nivel 25 x2, 50 x2, 75 x1,5, 100 x2 (el 10 y el 50/100 suman puestos de empleado).
- Precio = base × (1 + mejoras + empleados + directores) × zona × eventos × prestigio × turbo × inflación × ritmo (0,8).
- Costo de mercadería = base × max(0,5; 1 − proveedores) × eventos × inflación × ritmo (0,8).
- Capacidad de stock = clientes × participación × max(25 ciclos; 40 s) × (1 + mejoras).
- Costo de nivel = base × crecimiento^(nivel−1) × (1 − contactos). Crecimiento 1,15 (puesto) a 1,10.
- Desbloqueos: kiosco $2.000, luego ×20 por negocio. Ganancia por nivel ×5 por negocio.
- Sueldos y contrataciones escalan con la "escala" del negocio (ganancia/s a nivel 10)
  y, desde la 15.0, con lo que el local gana hoy: se multiplican por
  (ganancia sin turbos/prestigio/eventos ÷ escala) ^ `salary_level_exp` (0,9; cada
  rol puede tener su `salary_exp`: el sobrino 0,3, el cadete y el vendedor estrella 1).
  El sueldo crece con el negocio y no se vuelve insignificante (bot: ~6-10 % de la
  ganancia de cada local durante todo el juego). Los efectos negativos de los roles
  no se multiplican por la eficiencia.
- Patrimonio = efectivo + 50 % de lo invertido por negocio + stock a costo + 50 % de zonas.

## Simulación automatizada (tests/progression/test_balance.gd)

Bot "jugador razonable" (mantiene apretado VENDER, repone, ahorra para contratar y abrir
negocios, compra lo de mejor retorno). Resultado de 3 h simuladas (0.7, ritmo 0,8;
entre paréntesis la 0.6):

| Hito | Tiempo del bot |
|---|---|
| Primera mejora / primer empleado | 44 s / 1 min 15 s (igual) |
| Kiosco / puesto de comida / lavadero | 1:34 / 2:34 / 4:09 (1:32 / 2:22 / 4:08) |
| Almacén / cafetería | 10 min 43 s / 40 min (8 min / 28 min) |
| Etapa 4 | 12 min 21 s (8 min 53 s) |
| Etapa 5 (prestigio disponible) | 1 h 43 min (1 h 18 min) |
| Restaurante | 2 h 45 min (1 h 59 min) |

Lo primero casi no cambia (los premios del tutorial y las primeras metas son
chicos); a partir del almacén todo tarda entre 25 % y 40 % más.
Un jugador humano va más lento (estimado ×2–3). El test verifica ventanas mínimas y
máximas para detectar regresiones en ambos sentidos.

### Problemas que encontró la simulación (y se corrigieron)

1. **Atasco permanente**: gastar todo en niveles con stock en cero dejaba sin forma de
   volver a vender. Ahora la reposición parcial acepta cualquier monto y, si el puesto
   queda en $0 y sin mercadería, el mayorista fía stock.
2. **Crecimiento explosivo** (etapa 5 en 3 min): crecimiento de costo 1,07 y hitos ×24.
3. **Cascada de recompensas**: premios "X segundos de ingreso" en misiones se
   alimentaban entre sí (cobrar → comprar → completar otra misión). Misiones, desafíos y
   logros ahora pagan montos fijos; lo proporcional queda para lo diario.
4. **Turbos apilables** hasta x3: ahora no se apilan (uno nuevo extiende la duración).

## Inflación ficticia (opcional)

Desactivada por defecto (Ajustes → Inflación ficticia). Cada 10 min se anuncia con 60 s
de aviso una suba de 8 % en mercadería; los precios acompañan 90 s después; índice
máximo ×4. Costos de niveles/mejoras no cambian, así el dinero ahorrado no pierde valor.
Se probó en `test_inflation_optional_and_bounded`. Para dejarla activa por defecto:
`SettingsData.DEFAULTS["inflation"] = true`.


## Relojes y cuentas regresivas (15.5)

- Con el juego abierto todo avanza en `GameModel.simulate` (pasos de 0,1 s desde
  el autoload `Game`, que nunca se pausa: los menús no detienen nada). Un tirón de
  hasta 5 s se recupera; más de 5 s (app suspendida) se cobra como offline.
- Con la app cerrada, `OfflineCalculator` simula las ganancias hasta el tope
  offline (8 h + Caja fuerte) y después `GameModel.advance_clocks` adelanta por el
  **tiempo real completo** las cuentas regresivas: turbos, eventos activos, espera
  de candidatos, descanso de marketing, espera del juicio, enfriamiento del combo y
  la decisión pendiente (si vence, elige la opción por defecto). Anuncios, seguridad
  y multas usan hora absoluta. A propósito NO corren cerrados: la aparición de
  eventos/decisiones/jugadas/robos y el ataque del Holding.
- Las pantallas y modales con cuenta regresiva se refrescan solos (0,25-1 s):
  evento (detalle y lista), tarjeta del rival, recompensa diaria ("Volvé en …",
  se habilita sola a medianoche), decisión (se cierra si vence), Administrar, mapa,
  provincia, Holding, tira de objetivos, anuncios y juicio en la barra superior.
