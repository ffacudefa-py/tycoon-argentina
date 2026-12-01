# 15.4: profundidad para el que ya terminó

## Prestigio (rebalanceo + estética violeta y corona dorada)
- **Problema:** los puntos eran `2·√(ganancias/4e9)`. A las 12 h (etapa 3) ya daba 61
  puntos y en CABA miles; las ventajas costaban 258 en total, así que el primer
  reinicio compraba todo.
- **Ahora:** los puntos salen de lo conquistado (`progression.json → prestige`): NOA y NEA
  1 por provincia, Cuyo y Patagonia 2, Pampeana y Centro 3; +2 por región completa y +6
  por toda la Argentina. Una conquista completa da **60**; las ventajas cuestan **300**
  (nuevas: Red logística y Lobby empresarial), o sea unos 5 grupos.
- **Prestigios viejos:** al cargar una partida sin `prestige.rev = 2` se ponen en cero los
  puntos y las ventajas; se conservan los grupos fundados (`count`). La pantalla de
  prestigio muestra el aviso una vez (`reset_notice`).
- **Interfaz:** `PrestigeModal` (panel `RoyalCard` violeta con marco dorado, corona
  grande), tarjeta violeta arriba en Perfil y, al abrir CABA, la franja de objetivo se
  vuelve violeta: "¡Llegaste a CABA! Fundá un nuevo grupo".

## Perfil simplificado
Cabecera + tarjeta de prestigio + 6 accesos (Logros, Amigos, Estadísticas, Historia,
Bonos, Ajustes). Los logros y los hitos se abren en su ventana; el resumen está en
Estadísticas.

## Cadenas productivas (`data/chains.json`, `ChainSystem`, `ChainsModal`)
12 cadenas de 2 a 4 negocios. Hay 3 contratos: nv 25 (+15 %), nv 50 (+20 %) y nv 100 (+30 %);
cada uno cuesta segundos de la ganancia sumada de los negocios de la cadena. Se
pierden con el prestigio. El acceso está en Negocios y en Administrar → Negocio.

## Decisiones con personajes (`data/dilemmas.json`, `DilemmaSystem`, `DilemmaModal`)
Cada 8-14 min (con la app abierta) un personaje plantea algo: Ramón, el inspector
Gómez, la intendenta Marta, Beto del sindicato, Lola de la radio, el Tano, Don Aníbal
y Varela. Las opciones pagan o cobran, disparan eventos de historia (`story=true`
en events.json), mueven al rival o la cuota y dejan marcas para continuaciones. Si
no contestás en 5 min se aplica la opción por defecto. La historia se conserva con
el prestigio. Retratos: `tools/art/pxl/characters.px.js` → `assets/iconos/story/`.

## Rival final: Holding del Plata (`data/holding.json`, `HoldingSystem`, `HoldingModal`)
Aparece con las 24 provincias conquistadas. Compras hostiles cada 9-15 min: 5 min para
defender con contraoferta o con la **pulseada** (tocar rápido). Si no la defendés, la
provincia queda tomada (rinde 60 %) hasta recuperarla. Con la resistencia en 0 llega la
asamblea final: 3 cofres, +5 puntos de prestigio e insignia especial **Coronado de
Gloria**. En cada grupo nuevo vuelve con +2 de resistencia.

## QA
`tests/progression/test_content154.gd`; capturas: `--shots-set=contenido`.

## Rivales con cara: los magnates (`data/magnates.json`, `MagnateSystem`, `MagnateModal`)
Cada región tiene un dueño de sus empresas rivales, con apodo y retrato:
Clotilde «La Dama del Azúcar» Aráoz (NOA), Atilio «El Colorado» Kunz (NEA),
Valentina «La Condesa» Bressan (Cuyo), Graciela «La Tormenta» Lofredo (Patagonia),
Facundo «El Toro» Irigoyen (Pampeana) e Ignacio «El Lobo» Varela (Centro, Holding).
- **Contraataques:** cada 5-9 min el magnate de la provincia que peleás hace una jugada
  (guerra de precios, te roba un empleado, abre sucursal, rumor, compra tu proveedor,
  desafío...). Usa la conversación de las decisiones (`pending.move`, efectos sobre esa
  provincia y ese negocio).
- **Jefe de región:** la última provincia de cada región; su rival arranca con +1 de
  poder. Al abrirla el magnate se presenta; al conquistarla cae (cofre) y le vende su
  grupo al Holding del Plata, así Varela crece a la vista hasta el final.
- La ficha del rival (mapa/provincia) muestra al magnate con su frase; "Rivales" en
  Negocios lista a los seis.

## Ranking de amigos
`FriendLogic.overtakes`: al actualizar amigos avisa "X te pasó en el ranking" o
"¡Pasaste a X!" (estado en el ConfigFile de Friends, clave "above").

## Negocios por región
La pestaña Negocios agrupa por región con banners de los colores del mapa
(`REGION_COLORS`, iguales a `tools/art/map_art.py`). Por defecto sólo se abre la región
del próximo negocio; el resto se pliega con su resumen.

## ¿Una decisión puede trabarte?
No: las opciones que cuestan plata se deshabilitan si no alcanza, al vencer sin plata
no se cobra, y las multas de los sorteos que no se pueden pagar se perdonan. Los
efectos malos son temporales, el rival tiene tope y las provincias tomadas se recuperan.

## Jefes en el estilo de los NPC (`tools/art/bosses15.py`)
Los seis magnates son chibis de 32x48 hechos con la base de `chars3.py` (misma
cabeza, cara, contorno y 12 cuadros), con atuendo propio: Aráoz (peinado batido,
vestido fucsia, chal dorado, perlas, sombrilla), Kunz (barba colorada, sombrero
tirolés con pluma, tiradores, mate gigante), Bressan (vestido bordó, capa de cuello
alto, tiara, copa), Lofredo (tapado y capucha de piel, antiparras, rayo dorado),
Irigoyen (sombrero aludo, poncho punzó con guarda, rastra, bigotazo, rebenque) y
Varela (traje cruzado a rayas, estola de lobo, cadena de oro, anteojos negros,
bastón). Salen a `assets/personajes/boss_<id>.png` y el retrato (busto del mismo
sprite sobre el disco de su región) a `assets/iconos/story/<id>.png`.
**Visitas:** en la escena del negocio, cada tanto (7 % por transeúnte, mínimo 150 s
entre visitas) pasa el jefe de esa región (o El Lobo si ya cayó) con su apodo en
dorado, se para a mirar tu local y aparece un aviso con su frase.
