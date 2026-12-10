class_name Economy
extends RefCounted
## Sistema económico central. TODA entrada o salida de dinero pasa por acá.
##
## - Los movimientos (precios, costos, premios) son enteros de 64 bits en pesos
##   enteros. Las fracciones (precios con centavos, bonificaciones) se acumulan
##   aparte en cada negocio ("carry") y se acreditan al llegar a $1.
## - 15.5: el saldo y los acumulados son float (doble precisión) para que el
##   tope llegue a $999 mil T (9,99e23), más de lo que entra en un int64 (9,2e18).
##   Exactos al peso hasta 9e15; más arriba el error relativo es ~1e-16.
## - Tope de seguridad: max_money. Nunca hay desborde ni saldo negativo:
##   spend() rechaza si no alcanza, earn() satura en el tope.
## - Ver docs/ECONOMIA.md para la estrategia de números grandes.

signal changed(money: float, delta: int)

const LEDGER_MAX := 40
const INT_SAFE := 9_000_000_000_000_000_000

const MAX_MONEY := 999_000_000_000_000_000_000_000.0   ## $999 mil T

var money: float = 0.0
var max_money: float = MAX_MONEY
var run_earned: float = 0.0      ## ganado en esta partida (se reinicia con prestigio)
var lifetime_earned: float = 0.0 ## histórico, nunca se reinicia
var run_spent: float = 0.0
var income_by_source := {}       ## categoría -> float (esta partida)
var expense_by_reason := {}      ## categoría -> float (esta partida)
var ledger: Array = []           ## últimas transacciones [{t, amount, cat}]
var clock: Callable = func() -> float: return Time.get_unix_time_from_system()


func can_afford(amount: int) -> bool:
	return amount >= 0 and money >= float(amount)


## Acredita dinero. Devuelve lo realmente acreditado (puede ser menos si se
## llega al tope). counts_as_income=false para devoluciones que no son ganancias.
func earn(amount: int, category: String, counts_as_income := true) -> int:
	if amount <= 0:
		return 0
	var room := max_money - money
	if room < 1.0:
		return 0
	var credited := amount if float(amount) <= room else int(room)
	money = minf(money + float(credited), max_money)
	if counts_as_income:
		run_earned += credited
		lifetime_earned += credited
		income_by_source[category] = float(income_by_source.get(category, 0.0)) + credited
	_log(credited, category)
	changed.emit(money, credited)
	return credited


## Gasta sólo si alcanza. Nunca deja el saldo negativo.
func spend(amount: int, category: String) -> bool:
	if amount < 0:
		return false
	if amount == 0:
		return true
	if money < float(amount):
		return false
	money = maxf(0.0, money - float(amount))
	run_spent += amount
	expense_by_reason[category] = float(expense_by_reason.get(category, 0.0)) + amount
	_log(-amount, category)
	changed.emit(money, -amount)
	return true


## Paga hasta donde alcance (sueldos). Devuelve lo pagado.
func spend_up_to(amount: int, category: String) -> int:
	var paid := mini(maxi(amount, 0), clamp_int(money))
	if paid > 0:
		spend(paid, category)
	return paid


func reset_run(start_money: int) -> void:
	money = clampf(float(start_money), 0.0, max_money)
	run_earned = 0.0
	run_spent = 0.0
	income_by_source.clear()
	expense_by_reason.clear()
	ledger.clear()
	changed.emit(money, 0)


func _log(amount: int, cat: String) -> void:
	# Las ventas son muy frecuentes: se agrupan con la última entrada igual.
	if not ledger.is_empty():
		var last: Dictionary = ledger[-1]
		if last["cat"] == cat and sign(last["amount"]) == sign(amount) and clock.call() - float(last["t"]) < 5.0:
			last["amount"] = sat_add(int(last["amount"]), amount)
			return
	ledger.append({"t": clock.call(), "amount": amount, "cat": cat})
	if ledger.size() > LEDGER_MAX:
		ledger.pop_front()


## Convierte un monto calculado en float a entero sin desbordar.
static func to_int_ceil(x: float) -> int:
	if is_nan(x) or x <= 0.0:
		return 0
	if x >= 9.0e18:
		return INT_SAFE
	return int(ceilf(x - 1e-9))


static func to_int_floor(x: float) -> int:
	if is_nan(x) or x <= 0.0:
		return 0
	if x >= 9.0e18:
		return INT_SAFE
	return int(floorf(x + 1e-9))


## Un monto float (saldo, acumulados) como entero para lo que exige int64
## (Firestore, comparaciones con amigos). Satura en INT_SAFE.
static func clamp_int(x: float) -> int:
	if is_nan(x) or x <= 0.0:
		return 0
	if x >= 9.0e18:
		return INT_SAFE
	return int(floorf(x))


## Un float grande como texto con todos sus dígitos (str() usaría "1e+21").
static func f2s(x: float) -> String:
	return "%.0f" % floorf(x)


static func sat_add(a: int, b: int) -> int:
	if b > 0 and a > INT_SAFE - b:
		return INT_SAFE
	return a + b


func to_dict() -> Dictionary:
	return {
		"money": f2s(money),
		"run_earned": f2s(run_earned),
		"lifetime_earned": f2s(lifetime_earned),
		"run_spent": f2s(run_spent),
		"income_by_source": _stringify(income_by_source),
		"expense_by_reason": _stringify(expense_by_reason),
	}


func from_dict(d: Dictionary) -> void:
	money = clampf(s2f(d.get("money", 0)), 0.0, max_money)
	run_earned = maxf(s2f(d.get("run_earned", 0)), 0.0)
	lifetime_earned = maxf(s2f(d.get("lifetime_earned", 0)), run_earned)
	run_spent = maxf(s2f(d.get("run_spent", 0)), 0.0)
	income_by_source = _parse(d.get("income_by_source", {}))
	expense_by_reason = _parse(d.get("expense_by_reason", {}))
	ledger.clear()


## Los enteros grandes se guardan como texto: JSON los leería como float y
## perdería precisión por encima de 2^53.
static func s2i(v: Variant) -> int:
	if v is String:
		return (v as String).to_int()
	if v is float or v is int:
		return int(v)
	return 0


## Monto grande guardado como texto (enteros viejos o "%.0f" desde 15.5).
static func s2f(v: Variant) -> float:
	var x := 0.0
	if v is String:
		x = (v as String).to_float()
	elif v is float or v is int:
		x = float(v)
	return 0.0 if is_nan(x) or is_inf(x) else x


static func _stringify(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = f2s(float(d[k]))
	return out


static func _parse(d: Variant) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for k in d:
			out[k] = maxf(s2f(d[k]), 0.0)
	return out
