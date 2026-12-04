# Auditoria Vulkan play (b5)

Hallazgos ordenados por severidad. RDNA4 primero.

## CRITICOS

## ALTOS

### A1. Bloque de "back" por Esc duplicado (6 pags + 1)
- Archivo: gpu/vk/vk_menu.cpp
- Funcion: menu_tick (ramo de input, ~lineas 5814-5829)
- Causa exacta: las lineas 5814-5821 son una serie de `if` independientes que, al pulsar Esc (press[5]), remapan la pag de vuelta (TAB_MOTION->TAB_CONTROLS, TAB_FPS_DEV->TAB_GAMEPLAY, TAB_RECORDINGS->TAB_DEBUG, TAB_SPEAKER->TAB_AUDIO, TAB_SIM_TURF->TAB_GRAPHICS, TAB_DLSS5->TAB_GRAPHICS) y cancelan `pending`. A continuacion, las lineas 5822-5829 repiten EXACTAMENTE el mismo remape de pags en una cadena if/else-if. Como las lineas 5814-5819 ya pusieron press[5]=false, la cadena 5822-5829 nunca se ejecuta para el remape: es codigo muerto. Ademas, la primera (independiente) `if (press[5] && pending)` en 5821 consume el else de la cadena, de modo que cuando `pending` y `restart_ask()` son ambos verdaderos, pulsar Esc cancela el confirm pendiente pero NO abre la pregunta de reinicio (page 5) que la rama 5828 debiera abrir: se pierde el paso al dialogo de reinicio.
- Efecto: (a) codigo duplicado muerto que engana a quien mantenga el archivo; (b) caso de borde donde Esc no lleva al dialogo de reinicio cuando hay un confirm de Restart/Quit pendiente junto con un cambio que exige reinicio.

## MEDIOS

### M1. IntelDriverGate: mutex y once_flag estaticos dentro del constructor (solo Intel Windows)
- Archivo: gpu/vk/vk_internal.h
- Funcion: IntelDriverGate::IntelDriverGate (lineas 239-259)
- Causa exacta: `static std::mutex mu; static std::once_flag once;` declarados dentro del cuerpo del constructor (lineas 247-248). El mutex es compartido entre todos los hilos (correcto, es la semantica deseada: un solo hilo entra al compilador de Intel a la vez), pero el `std::call_once(once, ...)` (linea 249) solo loguea una vez. El problema no es de correccion sino de legibilidad/riesgo: un mutex estatico dentro de un constructor RAII es un patron inusual; si en el futuro se anade un destructor o un lock con duracion, la destruccion de un objeto estatico local a funcion puede correr en orden indeterminado respecto a otros estaticos. En la practica, como el mutex no tiene estado que destruir, no hay bug hoy.
- Nota: el flujo `ask` (try_to_lock, linea 253) y `busy` (linea 254) es correcto: si otro hilo sostiene la puerta, busy=true y el llamador responde VK_PIPELINE_COMPILE_REQUIRED sin preguntar al driver.

## BAJOS

### B1. i18n: entrada "80%" sin conversion en fr/de (falso positivo descartado)
- Archivo: gpu/vk/menu_i18n.h (linea 2813 fr, 3529 de)
- Causa exacta: la clave inglesa "The game's own reduced size, 80% of its 2560x1440: lighter on the GPU." contiene "80%" que NO es una conversion printf (el caracter despues de '%' es un espacio, conversion() devuelve 0). Por tanto la entrada solo va a la tabla `exact` y se devuelve tal cual; la traduccion fr "80 % de ses 2560x1440" y de "80 % seiner 2560x1440" son correctas. Mi primer chequeador (regex con clase [-+ #0] que incluye espacio) las marco erroneamente. Verificacion con conversion() espejo: 0 desajustes reales en las 111 entradas con conversion.
- Conclusion: sin hallazgo. Documentado para no re-auditar.

### B2. i18n: 42 claves no presentes en los 13 idiomas (comportamiento correcto)
- Archivo: gpu/vk/menu_i18n.h
- Causa exacta: 42 claves inglesas no aparecen en todos los idiomas (p. ej. "Audio" en 7, "Controller + TV" en 11, "Dungeons" en 12). Es el comportamiento esperado: las claves que faltan se devuelven en ingles (tr_text devuelve `s` cuando no hay exact ni format). No es un bug; es la politica de "place and item names stay English" y textos anadidos sin traducir todavia.
- Conclusion: sin hallazgo.

### B3. i18n: cabecera de 9,452 lineas (13 tablas ~720 entradas cada una)
- Archivo: gpu/vk/menu_i18n.h
- Causa exacta: las 13 tablas de traduccion son `inline constexpr` en una cabecera. Cada TU que incluye menu_i18n.h (solo vk_menu_i18n.cpp en la practica) no sufre coste de compilacion extra porque son constexpr (se compilan en el TU que las usa). El coste es de legibilidad: 9,452 lineas en un archivo.
- Conclusion: sin hallazgo de correccion; nota de arquitectura.

## NOTAS DE ARQUITECTURA

### N1. IntelDriverGate (vk_internal.h 239-259): diseno correcto
- La puerta de Intel (un solo hilo entra a igvk64) esta bien disenada: `intel_gate_on()` (linea 203) es un singleton que loguea una vez; `IntelDriverGate` (linea 239) usa try_to_lock para el camino `ask` (replay thread, nunca espera) y lock completo para el camino normal. `intel_prepare_open()` (linea 229) permite que los hilos de preparacion pasen en paralelo cuando el driver lo soporta (Auto desde 101.9175). No hay bug.

### N2. menu_model.cpp: singleton por funcion-local (Model/registry)
- `Model` y `registry()` son singletons por funcion-local (thread-safe init en C++11). `arrange()` con deteccion de ancla/ciclo, `apply_overrides`, `check()`, `lay_out()`, `visible()`, `view_of()`, `stepped()`, `change()`, `act()` y los metodos de `PageBuilder` estan bien estructurados. `build()` usa stable_sort por nombre de modulo (determinista). Sin hallazgos.

### N3. vk_menu_i18n.cpp: cache de dos generaciones (tr)
- `tr()` (linea 314) usa un cache de dos generaciones (gen[2]) con umbral de 4096 textos: cuando la generacion mas nueva pasa de 4096, se convierte en la vieja y la vieja se libera. Esto garantiza que un puntero entregado durante un frame no se libera en el mismo frame (comentario en linea 321). El mutex `mu` (linea 324) protege el cache. `tr_text()` (linea 302) hace exact + format lookup sin cache (devuelve std::string). Sin hallazgos.

### N4. switches.def: tabla de documentacion
- switches.def (999 lineas) es una tabla de documentacion de los switches RX_VK_*. Cuando la tabla y el codigo discrepan, el codigo manda. No se encontraron hallazgos en la tabla en si.

### N5. RDNA 4 (RX 9070 XT): no hay hallazgos especificos
- La auditoria no encontro bugs especificos de RDNA 4. El codigo de device_policy.h (lineas 445-603) trata a AMD de forma generica (vendor_id 0x1002) con reglas para gathers (1/512 texel), posiciones invariantes, y limites de phi. Las reglas de Intel (intel_compile_gate, intel_side_by_side_auto) no aplican a AMD. El camino de AMD en `intel_gate_on()` (linea 203) devuelve false (vendorID != 0x8086), por lo que IntelDriverGate es un no-op en RDNA 4.

