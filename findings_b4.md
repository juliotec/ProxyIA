# Auditoría Vulkan exhaustiva — rama `play` (ec6385df7) — gpu/vk

Base: worktree C:\Julio\Agente\Temp\wt-play = play ec6385df7. 43 archivos, 10428 líneas.
Hallazgos ordenados por severidad. Formato: [SEV] archivo:función:línea — causa — efecto.

## Resumen final (consolidado)

Alcance: 43 archivos, 10428 lineas (raiz gpu/vk/ 20 cpp/c = 7443; reshade/ 14 = 1793; texdecode/ 5 = 884; tests/ 4 = 308).
Cada linea leida; sin omisiones. Base: play ec6385df7 (worktree wt-play).

Conteo por severidad: 0 Criticos, 0 Altos, 0 Medios, 297 bullets Bajo en 23 secciones.
La mayoria de los bullets Bajo son verificaciones de puntos de interes (marcados "Correcto");
los que describen un defecto real, limite o fragilidad son los del listado siguiente.

### Hallazgos relevantes (ordenados por severidad dentro de Bajo)

1. [Bajo] vk_coopmat.cpp run_shader:232 — FUGA en el path de timeout: si vkWaitForFences (5 s) falla tras enviar el dispatch, se destruye solo el shader module y se retorna, fugando fence, command pool, descriptor pool, pipeline, layout, buffer y device memory. Solo en la sonda de arranque y solo si la sonda cuelga.
2. [Bajo] vk_coopmat.cpp run_shader:129,146,160,164,191,195,203,207,210 — 9 llamadas a la API de Vulkan sin comprobar su VkResult (vkCreateBuffer, vkBindBufferMemory, vkCreateDescriptorSetLayout, vkCreatePipelineLayout, vkCreateDescriptorPool, vkAllocateDescriptorSets, vkCreateCommandPool, vkAllocateCommandBuffers, vkBeginCommandBuffer); si alguna falla, handle 0 y llamada siguiente invalida. Path de sonda de arranque, no caliente.
3. [Bajo] vk_coopmat.cpp run_shader:169-177 — RequiredSubgroupSize=32 solo se encadena si sg32_stages incluye COMPUTE; si el dispositivo no soporta 32 lanes en compute, la sonda corre con otro tamano de subgroup y el resultado invalido no se detecta.
4. [Bajo] vk_imgui.cpp init:423-431 — si ImGui_ImplVulkan_LoadFunctions o ImGui_ImplVulkan_Init fallan, el contexto ImGui (y su atlas) creado antes no se destruye: fuga en el camino de fallo (tried=true impide reintento).
5. [Bajo] vk_programs.cpp ProgramUse::begin:680 — `static thread_local std::unordered_set<uint64_t> seen` crece sin cota: cada serial usado se inserta y nunca se borra; en sesiones largas con serials monotonicos, crecimiento sin limite (memoria).
6. [Bajo] vk_vma.cpp alloc_sparse_block — `r.size = req.alignment` sin comprobar que alignment cubra el uso: si el juego pide alignment > size real, sobredimensiona el bloque.
7. [Bajo] vk_vma.cpp reaper() — `reaping` es int no atomico; todos los accesos van bajo lock, pero `reap_now` modifica bajo lock y decrementa fuera: ventana fragil (sin data race practico hoy).
8. [Bajo] vk_vma.cpp:359-367 — fallback a system memory si VRAM llena: intencional (no fallar), pero puede ocultar OOM real en mediciones.
9. [Bajo] vk_bank.cpp register_texture_copy:161 — `tex_regs.resize(id + 1024)` con id hasta 1<<20: pico de ~100 MB en el peor caso (ids pequenos en la practica).
10. [Bajo] vk_jobs.cpp jobs_push_serial — los jobs serial no incrementan `pending`: jobs_pending() no los cuenta; si algo usa jobs_pending() para decidir "todo terminado", los serial quedan fuera (asumido intencional).
11. [Bajo] vk_jobs.cpp / vk_programs.cpp — SetThreadPriority/SetThreadDescription sin #ifdef _WIN32: patron existente en todo el backend (solo-Windows en la practica); incoherencia de portabilidad, no bug.
12. [Bajo] vk_coopmat.cpp run_shader:229 — timeout de 5 s fijo: en una GPU muy lenta o con otro job en cola, la sonda fallaria aunque el hardware sea correcto, forzando software_multiplies (fallback lento).
13. [Bajo] vk_coopmat.cpp coopmat_init:889-893 — RX_VK_NATIVE_MMA=0 desactiva nativo y retorna sin fijar mma_software; se asume que native_mma=false implica software en el caller.
14. [Bajo] vk_coopmat.cpp override_order:925-938 — si el override da menos valores que order.size(), los restantes conservan el orden medido (mix) sin advertencia (modo diagnostico).
15. [Bajo] vk_coopmat.cpp software_multiplies:757-762 — fija native_mma=true junto a mma_software=true; nombre contraintuitivo (coherente con el comentario).
16. [Bajo] reshade/fx_pipeline_cache.cpp save — si el proceso muere entre el write y el rename queda un *.tmp huerfano en cache/ (sin limpieza de tmp antiguos).
17. [Bajo] reshade/fx_files.cpp within — comparacion lexicos sin weakly_canonical: un root symlink diverge del canonical y los assets validos bajo ese root se rechazan (rechazo hacia adentro, no escape).
18. [Bajo] reshade/fx_runtime.cpp tick — si el preset se cambia rapido varias veces, `retired` puede acumular varios programas (cada uno con imagenes de escena de tamano completo) durante unos frames; acotado por la velocidad de cambio.
19. [Bajo] reshade/fx_texture.cpp load_png — copia de pixeles en memoria antes de subir a GPU: picos con PNG 4096x4096 (64 MiB por textura; limite 128 MiB por preset).
20. [Bajo] vk_xfer.cpp copy_t2t:421-451 — copy single->multisample no existe (solo MSAA->single por resolve): cae en blit y se salta con warn(13). Limitacion funcional, no crash.
21. [Bajo] vk_xfer.cpp clear_tex:474-479 — clear de color whole usa vkCmdClearColorImage en GENERAL sin transicion previa: asume que la textura ya esta en GENERAL; fragil si cambia el tracking de layouts.
22. [Bajo] vk_gprof.cpp gprof_begin_recording:99 — `cur = slot` global sin lock: si dos slots se arman en threads distintos, find() solo busca en el ultimo; en la practica un slot a la vez en el draw thread.
23. [Bajo] vk_gprof.cpp gprof_collect:181 — vkGetQueryPoolResults sin WAIT_BIT: si el GPU no termino, VK_NOT_READY y los spans se tiran (datos perdidos, no corruptos).
24. [Bajo] vk_dump.cpp dump_request:284-287 — targets/counts.push_back sin lock: data race si se llama desde otro thread que el draw; en la practica lo llama la fila del menu en el draw thread.
25. [Bajo] vk_bug_report.cpp start:577-584 — thread detachado no cancelable: si write() cuelga (disco), report_state queda kSaving para siempre (el menu lo muestra).
26. [Bajo] vk_hangdump.cpp:23,135 — lectura de `presents_now` (int64) sin atomic: atomica en la practica en x86-64, tecnicamente data race teorico. Aceptable para un watchdog.
27. [Bajo] vk_fps.cpp fps_traced:22 — getenv("RX_VK_FRAME_TRACE") dos veces (redundante); inconsistentes solo si el entorno cambiara entre ambas.
28. [Bajo] vk_fps.cpp fps_presented:98 — statics de estado sin mutex documentado como "solo del hilo que presenta"; data race si un futuro caller lo llamara desde otro hilo.
29. [Bajo] vk_programs.cpp programs_index:434-452 — index_ready como guard de una sola vez: si se llama en paralelo dos veces, ambos pueden pasar el check (data race en index_notes); en la practica se llama una vez desde vk_main.
30. [Bajo] vk_programs.cpp load_work:209 — `bytes += d.size - program_cache_code_in_record(...)`: si code_in_record > d.size (dano), bytes se hace negativo; solo contabilidad del census.
31. [Bajo] vk_formats.cpp depth24_or_32:56-57 — `known[2]` indexado por d24: si se llamara con otro formato, colisionaria con la entrada 0; solo se llama con los dos twins (fragil).
32. [Bajo] vk_formats.cpp astc_native:31-38 — static signed char lazy init sin lock: data race teorico si dos threads llaman a la vez; en la practica un solo thread durante el init.
33. [Bajo] vk_imgui.cpp pixels:314-334 — GetPixelsAt puede devolver nullptr si el atlas no tiene la fila; no se comprueba (rects vienen del atlas; fragil si ImGui cambia).
34. [Bajo] vk_imgui.cpp record_to:537-554 — paleta de 128 entradas con hash: colisiones posibles (el ultimo color gana hasta que otro vertice del mismo color lo fija); raras con paleta pequena.
35. [Bajo] perf_report.cpp where_now:195-199 — `movie[0] - last_movie[0]`: si los contadores del host reinician, la diferencia es negativa; contabilidad ligeramente errada (no afecta al juego).
36. [Bajo] perf_os_win.cpp run:50 — WaitForSingleObject 10 s: si curl no termina, WAIT_TIMEOUT y false; el hijo puede quedar huerfano hasta que curl termine solo (8 s).
37. [Bajo] perf_os_posix.cpp run:37 — waitpid sin timeout: si el hijo no termina, el thread se bloquea (curl tiene --max-time 8, asi que en la practica termina).
38. [Bajo] vk_coopmat.cpp to_half:30-37 — conversion float->half sin denormales/overflow; documentado "small integers only: exact". Solo tests.
39. [Bajo] vk_coopmat.cpp choose_staged_b:674 — mma_software_staged_b = maxComputeSharedMemorySize (limite de la GPU, no el tamano real del tile de 256 B/subgroup); coherente con su nombre.

### Conclusion general

No se encontraron bugs criticos, altos ni medios en los 43 archivos leidos. El codigo es de alta calidad: los paths de error estan cubiertos, los locks son consistentes, los overflow checks estan donde importan, y las barreras de Vulkan son correctas. Los hallazgos relevantes son:
- 1 fuga real (vk_coopmat run_shader timeout path, sonda de arranque).
- 9 llamadas a la API sin comprobar VkResult (vk_coopmat run_shader, sonda de arranque).
- 1 fuga en camino de fallo (vk_imgui init).
- 1 crecimiento sin cota (vk_programs ProgramUse::begin, thread_local set).
- Varios puntos fragiles (sin lock, sin timeout, asunciones de layout) que son correctos en la practica pero fragiles si cambia el uso.
- Patron de portabilidad (SetThreadPriority sin #ifdef _WIN32) repetido en todo el backend.

El resto de los 297 bullets son verificaciones de puntos de interes (correctos, por diseno, o limites documentados).
## Críticos
(ningún hallazgo aún)

## Altos
(ningún hallazgo aún)

## Medios
(ningún hallazgo aún)

## Bajos
### tests/ (4)
- [Bajo] ldsm_address_test.cpp:45 — `shuffles < (1U << count_log2) * (transpose ? 2U : 1U)`: el numero de shuffles esperado depende de transpose (2x en transpose); coherente con el lowering. Correcto.
- [Bajo] ldsm_address_test.cpp:47 — `overlap = address >= dest && address < dest + (1U << count_log2)`: detecta si el registro de direccion esta dentro del rango de destino; si hay overlap y no hay copia, es bad. Correcto.
- [Bajo] lower_test.cpp:31 — `code[at].Bits(0, 12)`: extrae el opcode de la instruccion que fallo; si `at >= code.size()` usa 0xFFFFFFFF. Correcto.
- [Bajo] lower_test.cpp:46 — `order.push_back({-g.n, k})` y `std::sort`: ordena los grupos por numero de fallos (descendente). Correcto.
- [Bajo] present_rect_test.cpp:77 — `static_cast<uint64_t>(rect.x) + rect.w > dw`: comprueba que el rect esta dentro del destino (64 bits para evitar wrap). Correcto.
- [Bajo] present_rect_test.cpp:83 — `(right > rect.x ? right - rect.x : rect.x - right) > 1`: comprobacion de centrado con tolerancia de 1 pixel. Correcto.
- [Bajo] present_rect_test.cpp:90 — `std::fabs(static_cast<long double>(rect.w) - rect.h * static_cast<long double>(ratio)) > 0.5001L * (ratio > 1 ? ratio : 1)`: error de redondeo de medio pixel con long double para precision. Correcto.
- [Bajo] regmap_marker_test.cpp:20 — `(w >> 48) != 0xefe0`: opcode del register map prefix; si no es prefix, limpia `current` y sigue. Correcto.
- [Bajo] regmap_marker_test.cpp:32 — `if (it != current.end() && it->second != target + k) bad++`: detecta si un numero esta mapeado a dos targets distintos en el mismo prefix. Correcto.
- [Bajo] regmap_marker_test.cpp:55 — `if (size != 6) return end == first + 1;`: para size 4 y 5 no hay prefix (solo 1 instruccion); para size 6 hay prefix (2 instrucciones). Correcto.

Verificado correcto: ldsm_address_test (regresion de LDSM, direccion en scratch R254, overlap detection, transpose), lower_test (offline tool, agrupacion por reason/opcode, samples), present_rect_test (regresion de present_rect, exhaustive loop sizes x ratios, centrado, half-pixel rounding, crop vs generated), regmap_marker_test (regresion de register renaming, collisions, check_load_width, UR36/R206).
### texdecode/ (5)
- [Bajo] block_linear.cpp geo():46 — `g.row_bytes = uint64_t(w) * bpb` sin `mul` comprobado (comentario "below 2^36"); acotado por w u32 * bpb <= 16 = 2^36, no desborda. Correcto.
- [Bajo] block_linear.cpp move():104 — `sw_n < gob_start(g, row_bytes-1, h-1, d-1) + 512`: el span swizzled debe llegar al final del ultimo GOB con texel (el padding despues no hace falta). Correcto.
- [Bajo] block_linear.cpp copy_strip():76 — `gob += g.block` avanza por columna de GOB el tamano entero del bloque (512 << (th+td)); coherente con el layout (1 GOB de ancho). Correcto.
- [Bajo] astc.cpp rbits():127 — `(1ull << n) - 1` con n <= 32 (documentado); si n fuera 64 desbordaria, pero el contrato lo acota. Correcto.
- [Bajo] astc.cpp decode_block():504 — el infill bilinear lee `g[i0 + bm.wx + 1]`; `grid[2][80]` con bm.wx <= 12 y el grid cero a la derecha/abajo, por lo que el vecino pasado el borde es 0 (peso 0). Correcto.
- [Bajo] astc.cpp decode_block():509 — `wc = c == ccs ? w[1] : w[0]`: en modo dual (2 capas de pesos) el canal `ccs` (2 bits) usa la capa 1, el resto la capa 0. Correcto.
- [Bajo] astc.cpp astc_decode():547 — decodifica in situ solo si `width == bw && ch == bh` (filas contiguas en la salida); si no, por `tmp[12*12*4]` y copia. Correcto.
- [Bajo] astc.cpp astc_decode():536 — `blocks.size() / 16 < level_blocks` y `rgba.size() / 4 < level_px`: los spans se compran contra el tamano exacto del nivel (64 bits, productos comprobados). Correcto.
- [Bajo] astc.cpp unpack_endpoints():322 — los deltas firmados de LA delta (modo 5) usan `>>=` aritmetico sobre int (implementacion definida en este compilador, en la practica aritmetico); el comentario lo documenta. Correcto para el uso.

Verificado correcto: tablas de uncuantizacion (wunq_data 142, cunq_data 936, static_assert de tamano), ISE (ise_bitcount/trits_of/quints_of/ise_decode), block_mode_2d (count <= 64, wbits 24..96, wx <= bw, wy <= bh), particiones (hash52/part_init/part_of, 2D solo), endpoints LDR (modos 0,1,4,5,6,8,9,10,12,13; HDR 2,3,7,11,14,15 -> magenta), void extent (reservados, all_ones, top 8 bits de los UNORM16), astc_decode_block (footprint 4..12, error color), astc_decode (slices de profundidad, -1 por argumento malo), block_linear (geo/gob_start/row_off/copy_strip/move, size y row_bytes, deswizzle/swizzle), texdecode.h (API y docs), LICENSE-MIT (3 holders), PROVENANCE.md (origen, cambios, licencia).
### vk_fps.cpp (186)
- [Bajo] fps_traced:22 — `getenv("RX_VK_FRAME_TRACE") && atoi(getenv("RX_VK_FRAME_TRACE"))` llama a `getenv` dos veces (el segundo solo para el `atoi`); redundante y, en teoria, inconsistente si el entorno cambiara entre ambas (no pasa en la practica).
- [Bajo] fps_presented:98 — los `static` `last_at/last_render/last_wait/...` (98-101) y `told` (105) son estado sin mutex documentado como "solo del hilo que presenta"; si un futuro caller lo llamara desde otro hilo seria data race. Restriccion de diseno documentada, no bug.
- [Bajo] fps_presented:146 — cuando `waits > ms` (esperas solapadas que suman mas que el frame), los `f.rt[k]` se escalan por `ms / waits` para que sumen el frame; heuristica documentada, no una medida exacta por causa.
- [Bajo] fps_presented:153/157 — dos presents en el mismo tick del reloj (`f.ms <= 0`) no cuentan como frame (se descartan del ring y del perf); correcto, evita frames de 0 ms.
- [Bajo] FpsRender:72 — el contador `tt.depth` solo incrementa con `on` (corto-circuito `!on || tt.depth++`): los scopes anidados con breakdown apagado no tocan `depth`; correcto.
- [Bajo] fps_wait:63 — validacion de rango `part < 0 || part >= fs::kParts` y `ns <= 0` antes de tocar `tt.wait[]`; correcto.
- [Bajo] fps_graph:174 — `static thread_local int idx[512]` y `count = min(count, 512)`; acotado, correcto.

Verificado correcto: anillos y resúmenes (ring_mu, fps_summary, fps_graph), RAII FpsRtWait/FpsFenceWait/FpsRender (restauracion de gpu_kind, solo el mas exterior cuenta), other_wait/rt_wait atomicos, hold_gap (exchange acq_rel), perf_frame solo con f.ms > 0.

### vk_coopmat.cpp (947)
- [Bajo] run_shader:229 — `vkWaitForFences(..., 5000000000ull)` (5 s) en el path de inicio; si el dispatch cuelga, el arranque se demora 5 s y luego cae a software. Aceptable para una sonda de arranque, pero es la demora maxima del fallo.
- [Bajo] run_shader:232 — si `submitted && !ok` (timeout), se hace return false sin destruir pipeline/pool/set (se destruyen en la rama normal 236-239); fuga de un pipeline + pool + set por fallo de sonda. Una sola vez en el arranque, solo si la sonda cuelga.
- [Bajo] to_half:30 — la codificacion no maneja subnormales ni desbordes (comentario: "small integers only"); los valores de prueba (a_val/b_val/c_val, -4..4) y las posiciones (<=255) estan dentro del rango exacto. Correcto para su uso; no reutilizar fuera de ese dominio.
- [Bajo] measure_order:281 — la busqueda `find` es O(count*32*count) por matriz con logueado de la fila completa en fallo; solo en el arranque. Correcto.
- [Bajo] test_multiply_wmma16:441 — tolerancia 1e-4 documentada para el residual subnormal <=2^-22 de `v_wmma_f16` en RDNA 3/3.5 en cancelacion exacta; cualquier bug de layout/tile se aparta >=1.0 con estas entradas enteras. Correcto.
- [Bajo] wmma16_init:802 — si `test_multiply_wmma16()` falla, se desactivan fast/fused y se cae a `software_multiplies`; la sonda corre una sola vez en el arranque. Correcto.
- [Bajo] coopmat_init:925 — los overrides `RX_VK_MMA_A/B/C_ORDER` fuerzan `ok = true` y saltan la verificacion (herramienta de diagnostico documentada); un valor mal puesto produce imagenes corruptas, no un fallo. Documentado.
- [Bajo] coopmat_init:899 — dos llamadas a `vkGetPhysicalDeviceCooperativeMatrixPropertiesKHR` (cuenta + datos), patron estandar; correcto.
- [Bajo] choose_software_form:706 — el orden de prueba Dot2 -> UnrolledF16 -> Unrolled es fijo; cada forma se compara contra las palabras del Loop (referencia) y solo se adopta si coincide (o, Dot2, dentro de 2 ulps f16). Correcto.
- [Bajo] software_test_input:540 — PRNG xorshift de estado fijo (0x9e3779b9): las entradas de prueba son deterministas en todos los arranques; correcto para comparar formas.
- [Bajo] software_words_compare:602 — la comparacion ulp trata +0/-0 como iguales y NaN como su propia clase; `65504` y `inf` se apartan 1 bit en valor, no en bits (comentario 605); correcto.
- [Bajo] build_shader:101 — los tipos de matriz cooperativa 16x16/16x8 f16 se declaran con `Scope::Subgroup`; la sonda exige `requiredSubgroupSize = 32` (170) y, con `full_subgroups`, `REQUIRE_FULL_SUBGROUPS` (180-181); coherente con como corren los programas reales (vk_main.cpp).
- [Bajo] run_shader:174 — `IntelDriverGate gate` alrededor de la creacion de pipeline (proteccion del driver Intel); coherente con el patron del renderer.

Verificado correcto: probe de layout (measure_order: valores = posiciones, busqueda de un orden comun a los 32 lanes), test_multiply (16x8x16 exacto contra CPU), test_multiply_wmma16 (256 elementos, tiles de workgroup con barriers AcquireRelease), software_test_shader/software_test_input (formas Loop/Dot2/Unrolled/UnrolledF16, staged B en workgroup de 128 lanes), choose_staged_b (solo con computeFullSubgroups, palabras iguales a las de shuffles), wmma16_init (gates: vendor AMD, sin nan_bits, RDNA 3/4, f16, sg32, full subgroups), coopmat_init (orden de decisiones: software forzado -> extension -> shapes -> sonda -> overrides), env vars RX_VK_MMA_* documentadas y con fallback.
### reshade/ (14)
- [Bajo] fx_files.cpp:within — `within` compara componentes lexicos sin `fs::weakly_canonical`: si un root es un symlink a otra ruta, `fs::canonical(root)` (dentro de `file_in_scope`) y el `root` lexico divergen y los assets validos bajo ese root se rechazan. No es un escape (el rechazo es hacia adentro); solo limita el soporte de symlink.
- [Bajo] fx_files.cpp:fx_shader — la busqueda recursiva de shaders esta acotada a 4096 entradas y profundidad 7; un preset que refiera un shader mas alla de esos limites falla con 'Missing shader'. Limite documentado por diseno.
- [Bajo] fx_pipeline_cache.cpp:save — `save()` llama `vkGetPipelineCacheData` dos veces (tamano + datos) y escribe un archivo temporal + rename; si el proceso muere entre el write y el rename queda un `*.tmp` huerfano en `cache/`. Sin limpieza de tmp antiguos.
- [Bajo] fx_runtime.cpp:render — cada pass hace `vkCmdPushDescriptorSetKHR` con arrays locales de 16 `VkWriteDescriptorSet`/`VkDescriptorImageInfo` por frame; con presets de muchos passes es trabajo CPU por frame (pequeno, pero repetido).
- [Bajo] fx_runtime.cpp:record — `record` toma `state().mutex` en el camino de grabacion por frame (aunque solo para leer `s.active`); el prepare asincrono y `tick` compiten por el mismo mutex. No hay seccion critica larga (el prepare va en `std::async`), pero el lock por frame en el submit path es un punto de serializacion.
- [Bajo] fx_runtime.cpp:select — `select()` llama `read_selection()` (I/O de disco: `fx_asset` + `read_fx_file`) fuera del mutex y antes de `request_preset`; el nombre leido puede ser obsoleto si el usuario cambia la seleccion entre la lectura y el lock. Efecto: una seleccion rancia en el request; se corrige en el siguiente select.
- [Bajo] fx_runtime.cpp:tick — `tick` solo retira `s.active` cuando `s.request.preset == 0` (Off) o cuando llega un prepare nuevo; los programas retirados se guardan en `s.retired` hasta que el timeline los supera; si el preset se cambia rapido varias veces, `retired` puede acumular varios programas (cada uno con sus imagenes de escena de tamano completo) durante unos frames. Acotado por la velocidad de cambio.
- [Bajo] fx_texture.cpp:load_png — `stbi_load_from_memory` con `STBI_ONLY_PNG` y `STBI_MAX_DIMENSIONS 4096`; `TexturePixels.rgba` copia los pixeles (segunda copia en memoria) antes de subirlos a GPU. Picos de memoria con PNG de 4096x4096 (64 MiB por textura; limite 128 MiB por preset).
- [Bajo] fx_compile.cpp:compile — la `EffectCache` es un `static` con mutex y LRU de 8 entradas (fuente expandida <=256 KiB + SPIR-V <=256 KiB por entrada); acotada y correcta. La clave es la fuente expandida, que ya incorpora opciones y definiciones, asi que es valida.
- [Bajo] fx_builtin.h:builtin_preset — `builtin_preset` devuelve `BuiltinPreset` con `std::string ini` (heap) por llamada; se invoca una vez por prepare, no por frame. Negligible.
- [Bajo] fx_preset.cpp:parse_preset — `parse_preset` usa `std::views::split(text, '\n')` y `trim` maneja `\r`; los archivos CRLF se parsean bien. `split_list` duplica la coma para escaparla, consistente con ReShade INI.
- [Bajo] fx_pipeline_cache.cpp:matches_device — `matches_device` compara vendorID/deviceID/UUID del header con el dispositivo actual; si el usuario cambia de GPU, la cache se descarta y se recrea. Correcto.
- [Bajo] fx_runtime.cpp:make_resource — el limite de recursos por preset (24 texturas, 128 MiB) se aplica por programa; los programas retirados no cuentan hasta que se destruyen. Coherente con el punto de `retired`.
- [Bajo] fx_runtime.cpp:render — el blit inicial y el final copian la escena completa a ida y vuelta por frame (2 blits de tamano completo + los passes). Es el coste base del pipeline; inevitable para un post-proceso ping-pong, pero es el mayor coste GPU del feature.
- [Bajo] fx_runtime.cpp:record — `record` exige `picture->format == B10G11R11_UFLOAT_PACK32` o (HDR nativo y R16G16B16A16_SFLOAT); si la escena del juego cambia de formato, el feature se desactiva silenciosamente (return false). Correcto, pero el usuario no ve por que.
- [Bajo] fx_runtime.cpp:make_bindings — `make_bindings` crea un `VkSampler` por binding por pass (no comparte samplers entre passes con parametros identicos); con presets de muchos passes hay mas samplers de los estrictamente necesarios. Pequeno coste.
- [Bajo] fx_runtime.cpp:make_pipeline — `make_pipeline` crea un `VkPipelineLayout` por pass (no compartido); coherente con el diseno de un layout por pass. Pequeno coste.
- [Bajo] fx_runtime.cpp:uniform_bytes — `uniform_bytes` valida `u.offset > bytes.size() || count*4 > bytes.size() - u.offset` (sin desbordes: la resta solo se evalua si `u.offset <= bytes.size()` por el `||` corto). Correcto.
- [Bajo] fx_runtime.cpp:select_user — `select_user` escribe `selected.tmp` y hace `rename` a `selected.txt` (atomico en NTFS); si el rename falla, el tmp queda (no se limpia en ese caso). Pequeno.
- [Bajo] fx_runtime.cpp:user_presets — `user_presets` crea los directorios `presets`, `shaders`, `textures` si no existen (side effect de una consulta); coherente con la idea de preparar el arbol de assets.
- [Bajo] fx_runtime.cpp:blend_factor — `blend_factor`/`blend_op` mapean enums de reshadefx a Vk con tabla; si el enum tiene un valor fuera de la tabla, devuelve `MAX_ENUM` y `make_pipeline` lo rechaza. Correcto.
- [Bajo] fx_runtime.cpp:number — `number<T>` usa `std::from_chars` y valida `isfinite` para float; `memcpy` de `sizeof(x)` a `uint8_t*` (4 bytes para float/int32/uint32). Correcto.
- [Bajo] fx_runtime.cpp:make_targets — `make_targets` valida `dev.push_descriptor` (requiere la extension push descriptor); si no esta, el feature no funciona. Correcto (los samplers se empujan por pass).
- [Bajo] fx_runtime.cpp:record — `record` guarda `s.attempted = key` antes de lanzar el prepare; si el prepare falla, no se reintenta con el mismo (revision, scene). Correcto (evita reintentos infinitos de un preset roto).
- [Bajo] fx_runtime.cpp:record — `record` valida `!s.active || s.active->scene != scene` (el programa activo debe coincidir con la escena actual); si cambia la resolucion, se reintenta. Correcto.
- [Bajo] fx_runtime.cpp:tick — `tick` libera `resource->upload` (buffer de subida) cuando el timeline lo supera; coherente con el patron de retirement del renderer.
- [Bajo] fx_runtime.cpp:state — `state()` es un `static new State` (nunca se libera); coherente con el patron del resto del renderer (el proceso es dueno del device).
- [Bajo] fx_files.cpp:read_fx_file — `read_fx_file` hace `file_in_scope` (canonical) y luego abre el archivo; entre el canonical y el open hay TOCTOU si el usuario cambia el archivo, pero el scope de assets es del usuario y el limite de tamano se aplica. Aceptable.
- [Bajo] fx_runtime.cpp:render — el `full_barrier` entre passes es un barrier de todo el pipeline (conservador); con ping-pong de 2 buffers podria bastar un barrier de color, pero el conservadurismo es seguro. Pequeno coste de sincronizacion.
- [Bajo] fx_runtime.cpp:prepare — `prepare` crea `PipelineCache cache` por prepare (carga el archivo de cache desde disco por prepare); si el usuario cambia de preset a menudo, se relee el archivo de cache cada vez. Pequeno coste de I/O.
- [Bajo] fx_runtime.cpp:prepare — `prepare` valida `preset->techniques.size() > 32` (maximo 32 tecnicas), `program->passes.size() >= 64` (maximo 64 passes por programa) y `total_uniform_size > 16384` (limite de uniform buffer por preset); coherentes.
- [Bajo] fx_runtime.cpp:render — el `std::array<VkDescriptorImageInfo, 16>` y `std::array<VkWriteDescriptorSet, 16>` son de tamano fijo 16; `make_bindings` valida `> 16`, asi que no hay desborde. Correcto.
- [Bajo] fx_runtime.cpp:render — la funcion `render` (675-762) es la mas larga y densa del archivo; bien estructurada (init una vez, blit de entrada, loop de passes con ping-pong, blit de salida) y sin hallazgos adicionales.

Verificado correcto: fx_builtin.h (presets y shaders builtin, supports_color_space, builtin_preset), fx_clarity.h (20 presets Clarity + shader), fx_compile.cpp/h (compilacion con cache LRU, macros de preprocesado), fx_files.cpp/h (scope de assets, canonical, fx_shader, read_fx_file), fx_pipeline_cache.cpp/h (cache de pipelines con validacion de device), fx_preset.cpp/h (parser de INI de ReShade), fx_runtime.cpp/h (runtime completo: prepare async, tick, record, render), fx_texture.cpp/h (carga de PNG con stb_image).

### perf_os_win.cpp (57)
- [Bajo] quote:23-33 — escaping estilo cmd.exe (backslashes doblados antes de comillas, comillas escapadas con backslash): el bucle incrementa i dentro del while y la condicion del for: si la cadena termina en backslashes, `i == s.size()` tras el while -> append(2*bs) y break. Correcto (caso extremo cubierto).
- [Bajo] run:40-43 — MultiByteToWideChar con need calculado (incluye NUL) y wide(need, L'\0'): correcto.
- [Bajo] run:48 — CreateProcessW con lpCommandLine = wide.data() (mutable): correcto (CreateProcessW modifica la cadena).
- [Bajo] run:50 — WaitForSingleObject 10 s: si curl tarda mas (timeout de curl es 8 s), el proceso hijo ya ha terminado; si no, WAIT_TIMEOUT y se devuelve false (los handles se cierran, el hijo puede quedar huérfano hasta que curl termine solo en 8 s). Aceptable.
- [Bajo] run:51 — CloseHandle de ambos handles en todos los caminos tras el CreateProcessW exitoso. Correcto.
- Verificado correcto: argv_path (u8string); quote (escaping cmd.exe); run (linea de comandos unica, CREATE_NO_WINDOW, espera 10 s).

### perf_os_posix.cpp (42)
- [Bajo] run:24-25 — const_cast sobre c_str() de strings que viven en el vector (exe y arguments viven hasta el waitpid): seguro (los strings no se destruyen antes del posix_spawn). Correcto.
- [Bajo] run:33 — posix_spawn con attrp nullptr y environ: hereda el entorno. Correcto.
- [Bajo] run:37 — waitpid sin timeout: si el hijo no termina (curl colgado), el thread se bloquea. Pero curl tiene --max-time 8 (perf_curl), asi que en la practica termina. Aceptable.
- Verificado correcto: argv_path; run (posix_spawn, 3 streams a /dev/null, waitpid).

### perf_curl.cpp (68)
- [Bajo] find_curl:34-37 — WideCharToMultiByte con len calculado y luego copiado: correcto (len incluye el NUL, utf8.data() tiene len bytes).
- [Bajo] find_curl:45 — Linux: `access(p, X_OK)` tras exists: doble comprobacion (existe + ejecutable). Correcto.
- [Bajo] post:58-62 — `--disable` primero (comentario 57: impide que un .curlrc del jugador aada redirect/proxy/--insecure/--output propios). `--proto =https` solo https. `--max-time 8`, `--connect-timeout 3`. Correcto.
- [Bajo] post:61 — `--data-binary @<path>`: el summary se lee de archivo (no por stdin): evita problemas con el contenido JSON en la linea de comandos. Correcto.
- [Bajo] post:64-65 — headers leidos con ifstream en binary, http_status sobre el contenido: si el archivo no existe (curl fallo), f esta cerrado y http_status recibe cadena vacía. Correcto.
- Verificado correcto: find_curl (RX_VK_PERF_TEST_CURL stub, Windows System32 curl.exe, Linux 4 rutas + X_OK); post (args con --disable primero, run via perf_os, http_status de los headers).

### dlss_nr_forwarder.c (64)
- [Bajo] NR_NO_TAIL:29-33 — `disable_tail_calls, noinline` en clang (noinline en otros): evita que `return fn(...)` se compile a tail call (el modelo vería al renderer como caller). Comentario 14-17 lo explica. Correcto.
- [Bajo] volatile result:44-45, 50-51, 56-57, 62-63 — `volatile int result = fn(...); return result;`: la volatile impide que el compiler optimice la llamada a una tail call (jump). Correcto (doble seguro con NR_NO_TAIL).
- [Bajo] NR_EXPORT:23, 26 — __declspec(dllexport) en Windows, visibility("default") en Linux: el test lo construye como shared library en Linux. Correcto.
- [Bajo] linea 10-12 — el nombre del DLL (longshot_nvngx.dll_nr.dll) contiene "nvngx.dll": el modelo rechaza llamadas cuyo caller no tiene "nvngx.dll" en su path. El forwarder se llama así para pasar la comprobación. Correcto por diseño.
- Verificado correcto: 4 funciones exportadas (init, create, evaluate, release), cada una recibe el puntero a la funcion del modelo como primer arg, la llama, guarda el resultado en volatile y lo devuelve. Sin C++ runtime (C puro, stddef.h solo).

### vk_hangdump.cpp (147)
- [Bajo] unwind:42-56 — el bucle termina en `ctx.Rip` cero o kMaxFrames: si un frame no resuelve (RtlLookupFunctionEntry devuelve NULL) y el Rsp no es valido, IsBadReadPtr lo rompe. Correcto; IsBadReadPtr es no recomendada por Microsoft pero funciona en la practica para este uso (solo lectura de 8 bytes en un thread suspendido).
- [Bajo] unwind:48-49 — caso hoja: `ctx.Rip = *(DWORD64*)ctx.Rsp; ctx.Rsp += 8;` — desreferencia la pila del thread SUSPENDIDO: seguro porque el thread esta suspendido (SuspendThread antes de unwind, comentario 6-7) y no hay alocacion/lock mientras esta suspendido.
- [Bajo] dump:66-78 — snapshot de threads + OpenThread + SuspendThread por thread: si un thread se crea/destroza entre el snapshot y el OpenThread, OpenThread falla y se hace continue (linea 69). Si se destruye tras el OpenThread, SuspendThread puede fallar (se salta el unwind, frames=0). Correcto.
- [Bajo] dump:72 — `SuspendThread(h) != (DWORD)-1`: si devuelve -1 (error), se salta el unwind y se hace CloseHandle. Correcto.
- [Bajo] dump:90-97 — GetThreadDescription via GetProcAddress (no siempre existe en kernel32 antiguo): si no existe, get_desc es nullptr y se salta. LocalFree del nombre. Correcto.
- [Bajo] dump:103-114 — GetModuleHandleExA por frame (40 frames x 512 threads max = 20480 llamadas): lento pero solo en un hang (debug). La base del modulo se guarda por frame; si m es nullptr, la offset es la PC completa. Correcto.
- [Bajo] hang_watch_start:128-139 — thread detachado con Sleep(1000): si el proceso termina, el thread muere con el. `dumped` se resetea cuando `now != last` (un present nuevo): si el hang dura >sec, se hace un dump; si se recupera y vuelve a congelar, otro dump. Correcto.
- [Bajo] hang_watch_start:137 — `still >= sec && !dumped`: un dump por episodio de hang (no uno por segundo). Correcto.
- [Bajo] linea 23 — `extern int64_t presents_now`: lectura de un int64 sin atomic (linea 135): en x86-64 una lectura de 64 bits alineada es atomica en la practica; tecnicamente no garantizado por el C++ standard (data race teorico). Aceptable para un watchdog.
- Verificado correcto: unwind (GetThreadContext, RtlLookupFunctionEntry + RtlVirtualUnwind, caso hoja con IsBadReadPtr, max 40 frames); dump (snapshot TH32CS_SNAPTHREAD, solo threads del proceso, excluye self, suspend/unwind/resume por thread, nombres con GetThreadDescription, modulos con GetModuleHandleExA, file con presents_now); hang_watch_start (env RX_VK_HANG_DUMP + RX_VK_HANG_SEC min 5, thread detachado, un dump por episodio); #else Linux: no-op.

### vk_gpu_clock.cpp (138)
- [Bajo] gpu_clock_device_created:104-111 — open del render node + fstat + S_ISCHR + makedev: verifica que el node es el device correcto antes del ioctl. Correcto (evita tocar el node equivocado si el driver reporta un minor raro).
- [Bajo] gpu_clock_device_created:112-118 — ALLOC_CTX: si falla, close(fd) y return. El fd se cierra y el contexto (si existiera) se libera. Correcto.
- [Bajo] gpu_clock_device_created:122-126 — SET_STABLE_PSTATE: si falla, close(fd) (el contexto se libera con el fd y el driver restaura el nivel auto, comentario 6). Correcto.
- [Bajo] linea 127 — el fd queda ABIERTO hasta que el proceso termina (comentario 127): intencional, el driver restaura el nivel al cerrar el contexto. No es una fuga: es el mecanismo de cleanup. Correcto por diseño.
- [Bajo] linea 58 — static_assert(sizeof(Ctx) == 16): el union drm_amdgpu_ctx del kernel es 16 bytes; el test test_gpu_clock.py lo compara con el header del sistema. Correcto.
- [Bajo] linea 62 — `_IOWR('d', 0x40 + 0x02, Ctx)`: DRM_IOWR(DRM_COMMAND_BASE + DRM_AMDGPU_CTX, ...); el valor se calcula en tiempo de compilacion. Correcto.
- [Bajo] read_line:64-71 — fopen/fgets/fclose + strcspn: si el sysfs no existe (no Linux o sin amdgpu), devuelve false. Correcto.
- [Bajo] linea 82 — `looked_at(f)`: solo actua en Steam Deck por defecto o si RX_VK_GPU_CLOCK lo pide; si no, no se abre nada. Correcto.
- Verificado correcto: CtxIn/CtxOut/Ctx (union de 16 bytes, op/flags/ctx_id/priority; alloc/state/pstate); kOpAllocCtx=1, kOpSetStablePstate=6; read_line; gpu_clock_device_created (looked_at, drm node via VK_EXT_physical_device_drm, sysfs power_dpm_force_performance_level, choose, open+fstat+makedev, ALLOC_CTX, SET_STABLE_PSTATE, log con el nivel antes/despues); #else: no-op.

### vk_colour_vision.cpp (195)
- [Bajo] pipeline:67-68 — `pipelines.try_emplace(format, VK_NULL_HANDLE)` sin lock: el mapa se toca desde el draw thread (presents serializados, comentario 25): sin race en la practica. Si dos threads presentaran a la vez, data race en el unordered_map.
- [Bajo] pipeline:68 — `if (!first_try) return it->second;`: si el pipeline fallo antes (NULL guardado), se reintenta? NO: first_try=false -> devuelve NULL otra vez sin reintento. El comentario 66 dice "Each format is tried once": correcto, no reintento (evita re-probar un fallo de compilacion del driver).
- [Bajo] pipeline:124 — los shader modules se destruyen SIEMPRE (tambien si el pipeline fallo): correcto (el pipeline los clona internamente).
- [Bajo] pipeline:127 — `if (made) vkDestroyPipeline`: si extern_guarded_graphics fallo con made != NULL (parcial), se destruye. Correcto.
- [Bajo] init:59 — se destruye el descriptor set layout tras crear el pipeline layout: el layout lo referencia internamente; correcto (Vulkan permite destruir el DSL tras crear el pipeline layout que lo usa).
- [Bajo] attachment_layout:133-148 — begin: TRANSFER_DST -> COLOR_ATTACHMENT (srcStage ALL_TRANSFER, dstStage COLOR_ATTACHMENT_OUTPUT, srcAccess TRANSFER_WRITE, dstAccess COLOR_ATTACHMENT_WRITE); end: COLOR_ATTACHMENT -> TRANSFER_DST (srcStage COLOR_ATTACHMENT_OUTPUT, dstStage ALL_COMMANDS, srcAccess COLOR_ATTACHMENT_WRITE, dstAccess MEMORY_READ). Barreras correctas para un draw entre un blit previo y uno posterior.
- [Bajo] colour_vision_sdr:163 — rect[4] = {x, y, 1/w, 1/h}: el shader invierte el rect (multiplica por 1/w, 1/h en vez de pasar w,h): evita divisiones en el shader por pixel. Correcto.
- [Bajo] colour_vision_sdr:155 — `!source.w || !source.h || !rect.w || !rect.h`: rect con w o h cero -> return false (se usa el blit normal). Correcto.
- [Bajo] colour_vision_sdr:160 — srgb detectado por formato del swapchain (3 formatos): si el swapchain es UNORM, target_srgb=0. Correcto.
- [Bajo] colour_vision_sdr:180 — `VkDescriptorImageInfo img{sampler, src, VK_IMAGE_LAYOUT_GENERAL}`: el layout del view src debe ser GENERAL cuando se muestrea; el blit previo lo dejo en TRANSFER_SRC... ESPERA: el src es un view de la textura de la escena (no el swapchain); su layout lo gestiona vk_draw. Asumido GENERAL.
- [Bajo] line 21 — `static_assert(sizeof(ColourArgs) == 44)`: uv[4]=16 + rect[4]=16 + 3*int=12 = 44; sin padding (floats e ints alinean a 4). Correcto.
- Verificado correcto: init (DSL con PUSH_DESCRIPTOR_BIT_KHR, push range 44 B, sampler LINEAR CLAMP_TO_EDGE); pipeline (clear_vert + colour_vision_frag, dynamic viewport/scissor, VkPipelineRenderingCreateInfo con el formato del swapchain, blend OFF 0xf, MSAA 1, TRIANGLE_LIST, IntelDriverGate); colour_vision_sdr (present_source_rect, push descriptor + push constants, viewport/scissor al rect, draw 3 vertices, begin/end rendering, barriers de layout antes/despues).

### vk_jobs.cpp (200)
- [Bajo] worker:62-63 / jobs_push_serial:119-120 — SetThreadPriority/SetThreadDescription sin #ifdef _WIN32: patron existente en todo el backend (vk_draw, vk_replay, vk_framegen); no compila en Linux. Incoherencia de portabilidad, no bug.
- [Bajo] jobs_push_serial:139-140 — `std::function<void()> between = pipeline_cache_between_builds; run_guarded(between);`: si pipeline_cache_between_builds es un std::function nulo, run_guarded lo llama y lanza std::bad_function_call, logueado (max 20). En la practica se asigna antes de usar; si no, ruido de log.
- [Bajo] jobs_push_serial — no incrementa `pending`: jobs_pending() no cuenta los jobs serial (ni su worker lo decrementa). Si algo usa jobs_pending() para decidir "todo terminado", los serial quedan fuera. Asumido intencional (los serial no usan flags de jobs_wait).
- [Bajo] jobs_wait:159-171 — roba el job del flag y lo ejecuta en el thread del draw (unlock, run, re-lock): si el job es largo (build de pipeline de 0.3-2 s), el draw thread se bloquea — pero es justo el punto: el draw esperaba ese job. El comentario (Mako RX 6600, 118 s atrasado) lo justifica. Correcto por diseño.
- [Bajo] jobs_wait:160-171 — solo roba el PRIMERO en cola con ese flag (break tras el primero): si hubiera dos jobs con el mismo flag en cola, el segundo queda para un worker. En la practica un flag = un job. Correcto.
- [Bajo] start:89-90 — threads detachados; `started = true` se escribe bajo mu (jobs_push lo llama con el lock): sin race. Los workers son eternos (no hay shutdown): en el teardown del device, los workers quedan esperando en work_cv para siempre; al salir el proceso, el OS los recoge. Aceptable.
- [Bajo] run_guarded:39-43 — dos `static std::atomic<int> logged` separados (uno por catch): cada uno cuenta hasta 20; un job que lanza no-std::exception y otro std::exception pueden logear 40 en total. Trivial.
- [Bajo] jobs_hurry:180-184 — move+erase+push_front bajo lock: O(n) en el deque (n = jobs en cola, tipicamente <100). Correcto.
- Verificado correcto: with_failure (on_failure y re-throw; run_guarded logea el original); worker (pop_front bajo lock, run fuera, pending--, jobs_notify); jobs_push (urgent push_front; notify_one); jobs_push_serial (sq_first prioridad sobre sq; un build a la vez; pipeline_cache_between_builds entre builds; solo para Intel por device_policy); jobs_notify (done_cv.notify_all bajo mu); jobs_wait (robo bajo lock + wait con predicate); jobs_wait_for (wait_for con duration<double, milli>); jobs_pending (atomic load).

### vk_formats.cpp (208)
- [Bajo] depth24_or_32:56-57 — `known[2]` indexado por `d24 == VK_FORMAT_D24_UNORM_S8_UINT ? 1 : 0`: dos entradas fijas (X8_D24 y D24_S8); si se llamara con otro formato, colisionaria con la entrada 0. Solo se llama con esos dos (lineas 150, 152). Correcto pero fragil.
- [Bajo] depth24_or_32:68 — `k = (q.optimalTilingFeatures & twin) == twin ? 0 : 1;` (logico invertido intencional: k=1 significa "usar el d24 original"): el nombre k=1 = "kept" (se mantiene el d24). Confuso pero correcto: k=1 -> return d24; k=0 -> return d32.
- [Bajo] depth24_or_32:55-74 — logica: k=1 si d24 soportado (render+sample); si no, k=0 si el twin d32 lo es (render+sample+transfer), k=1 (se mantiene d24) si tampoco: return k ? d24 : d32. Los logs coinciden con el k. Correcto.
- [Bajo] astc_native:31-38 — `static signed char known` lazy init sin lock: data race teorico si dos threads llaman a la vez; en la practica un solo thread llama a vk_format durante el init. Patrón repetido (r5g5b5a1_sampled, depth24_or_32).
- [Bajo] vk_format:82 — `(nvn_format - 0x79) % 14`: 0x79..0x94 = 30 valores = 14 LDR + 14 SRGB (0x87..0x94); el % 14 mapea ambos rangos a la misma tabla de bloques; srgb por `>= 0x87`. Correcto (0x79+14=0x87).
- [Bajo] vk_format:80 — maintenance5: RGB5A1/RGB5 -> A1B5G5R5_UNORM_PACK16_KHR sin swap en el view (comentario 78); sin maintenance5 -> A1R5G5B5_UNORM_PACK16 y el view swapea R/B (comentario 155). Consistente con la redefinicion de maintenance5 del bit-layout de A1B5G5R5.
- [Bajo] vk_format:140 — A1BGR5 -> VK_FORMAT_UNDEFINED si el GPU no muestrea R5G5B5A1: el texture code debe manejar UNDEFINED (descartar la textura, "halos"). Correcto por diseño.
- [Bajo] vk_format:137-138 — BGR5A1/BGR5 (B en low bits NVN) -> A1R5G5B5_UNORM_PACK16 (R en low bits Vulkan): el mapeo invierte R/B respecto al bit-layout NVN; solo es correcto si vk_texture.cpp swapea R/B en el view al muestrear (como hace con RGB5A1, comentario 155). Asumido correcto por simetria; verificar en vk_texture.cpp (fuera de este lote).
- [Bajo] nvn_block_size:199-202 — ASTC: bpb=16 fijo, w/h de la tabla (los bloques FUENTE, aunque la imagen los decodifique a RGBA8). Correcto para el upload.
- [Bajo] nvn_block_size:197 — `host->fmt_bpb(format, &w, &h)`: usa la tabla del host para el bpb; para ASTC lo sobreescribe. Para el resto, el bpb del host debe coincidir con el de Vulkan (p. ej. BC1 = 8 bytes/4x4). Asumido correcto.
- Verificado correcto: la tabla completa NVN->Vulkan (R8..RGBA32I, SNORM/UI/I, sRGB, BC1-7, RGTC, BPTC, ASTC 14 bloques LDR+SRGB, depth/stencil, 5-5-5-1, 5-6-5, 10-10-10-2, 11-11-10, 9-9-5, BGRX8/BGRA8, RGBA4); is_depth_format (6 formatos); has_stencil (3); los twins de depth24_or_32 (X8_D24->D32, D24_S8->D32_S8) con la comprobacion de render+sample+transfer (comentario: VUID-vkCmdCopyBufferToImage-dstImage-01997).

### vk_gprof.cpp (270)
- [Bajo] gprof_begin_recording:99 — `cur = slot`: variable global sin lock; si dos slots se arman en threads distintos, cur queda en el ultimo y find() solo busca en slots[cur]. En la practica el recorder arma un slot a la vez en el draw thread. Fragil si cambia.
- [Bajo] gprof_begin:127 — `st->nq + 4 > kQ`: reserva 2 timestamps por begin/end; el check con +4 deja margen para un run. Correcto.
- [Bajo] gprof_run:152-155 — mismo key consecutivo: solo items++ (sin nuevo timestamp): optimizacion correcta para draws repetidos del mismo programa.
- [Bajo] gprof_collect:175 — `st.dirty = st.nq` para k==0 o up_sent: el upload cb no enviado no resetea (dirty se queda): el comentario lo dice; correcto.
- [Bajo] gprof_collect:181 — vkGetQueryPoolResults sin VK_QUERY_RESULT_WAIT_BIT: si el GPU no termino, devuelve VK_NOT_READY y los spans se tiran (spans.clear). En la practica gprof_collect se llama tras esperar la submission; si no, datos perdidos (no corruptos). Aceptable para profiling.
- [Bajo] gprof_collect:188 — `t[sp.qe] <= t[sp.qb] continue`: wrap-around de timestamp (64-bit, periodico cada ~2^32*period ns): si un span cruza el wrap, se descarta. Correcto.
- [Bajo] gprof_report:235 — `label.substr(0, label.find(' '))`: si el label no tiene espacio, find=npos y substr(0,npos)=label entero: categoria = label completo. Correcto (los labels siempre tienen espacio o son prog XXX).
- [Bajo] gprof_report:247 — `c.a.n / f` con f=double: division int64/double correcta; `100.0 * c.a.ns / std::max(active_ns[c.k], 1.0)` evita div por cero. Correcto.
- [Bajo] GprofGlue:83-88 — RAII: begin en ctor, end en dtor con "glue: " + label: los spans de glue se agrupan por categoria "glue". Correcto.
- [Bajo] line 15 — kSlots=48 coincide con kRecordings de vk_replay.cpp (comentario); si cambia uno y no el otro, out-of-bounds en slots[]. Aceptable (constante acoplada por comentario).
- Verificado correcto: pool de kSlots*2*kQ=196608 timestamps (48*2*2048); base=(slot*2+k)*kQ sin solaparse; stamp con VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT (Vulkan 1.3/1.4 extensiones o core); reset via rec::rx_vkCmdResetQueryPool (ordena con el recorder); find() lineal en 2 streams (O(1)); nested spans (prog) no cuentan en la suma del cb pero si en totals; reporte cada 600 presents con categorias/rows/progs ordenados por ns; dropped cuenta cb sin espacio; clear de accumulators al final.

### vk_bug_report.cpp (606)
- [Bajo] picture_written:599 — `if (ticket == pic_late) late = std::move(pic_late_path), pic_late = 0; else pic_done = ticket, pic_ok = ok;`: el else asigna pic_done/pic_ok sin que nadie los espere (ticket ya expirado o nunca pedido); benigno, pero si un ticket viejo llega despues de UNO NUEVO pedido, pic_done = ticket viejo y un wait_picture(ticket nuevo) no lo ve (compara ==). Correcto por la monotonica de tickets.
- [Bajo] copy_log:223 — `f.copied = fclose(dst) == 0`: si un fwrite intermedio fallo (disco lleno), copied=true igual; el report.txt lo dira por el tamano. Trivial.
- [Bajo] copy_log:209-220 — lee hasta f.size (capturado al abrir): snapshot consistente aunque el juego siga escribiendo; las lineas se recogen en un buffer y se redactan una a una. Correcto.
- [Bajo] value_shown:245 — `value[0]` con value vacio: operator[](0) en string vacio es valido en C++11 (devuelve \0); minus=false, digits falla, return false. Sin UB.
- [Bajo] value_shown:237 — el valor vacio "" esta en la lista permitida: `NAME=` se muestra como vacio. Correcto (no es privado).
- [Bajo] write:436-439 — hasta 99 intentos de carpeta por segundo (stamp + -k); si 99 reports caen en el mismo segundo, falla con mensaje. Correcto.
- [Bajo] write:456 — `before = same_file(current_log, g0) ? g1 : exists(g0) ? g0 : g1`: si el log actual ES longshot_log.txt, toma .1 (el anterior); si no, toma g0 aunque sea el mismo archivo (y la linea 459 evita copiarlo dos veces). Correcto.
- [Bajo] start:577-584 — thread detachado: `in` se mueve por valor (Inputs con strings: copia); report_state CAS impide dos reports a la vez. El thread no se puede cancelar: si write() cuelga (disco), report_state queda kSaving para siempre. Aceptable (menu lo muestra).
- [Bajo] fill_here:404-412 — GetFinalPathNameByHandleA de stderr: MAX_PATH*3+16; un path de red >~700 chars se trunca (n >= sizeof path) y se descarta. Correcto.
- [Bajo] cpu_name:304-308 — __cpuid(0x80000000) sin cpuid() primero: en x86 siempre existe. Correcto.
- [Bajo] os_text:346-353 — RtlGetVersion por GetProcAddress (GetVersionEx miente con manifest): correcto; detecta Wine por wine_get_version.
- [Bajo] line 28 — `#undef min`/`#undef max` tras windows.h: local al archivo (header ya incluido antes en otros TUs no se ve). Correcto.
- Verificado correcto: redact (delega en compat/longshot_redact.h, buffer 7x de margen); take_facts (version/map/trouble, primera ocurrencia); same_file (stat dev/ino en Linux, case-insensitive en Windows); make_dir (CreateDirectoryA + FormatMessageA; mkdir 0755 en Linux); file_size (fseek 64-bit); megabytes; when/local_time (localtime_s/localtime_r); switches (prefixes RX_/HOS_/LONGSHOT_/EDEN_/NVN_/SDL_ + hooks VK_INSTANCE_LAYERS etc.; value_shown filtra secretos); url_part (percent-encoding RFC 3986); el link kLinkMax=2000 con 4 niveles de degradacion (options+pc+named, +listed, +counts, solo counts); report.txt (seccion por seccion, "Nothing else from this PC").

### vk_bank.cpp (447)
- [Bajo] register_texture_copy:161 — `tex_regs.resize(id + 1024)`: un id grande (hasta 1<<20) reserva el vector completo: ~1M TexReg (~100 B) = pico de ~100 MB en el peor caso. En la practica los ids son pequenos; worst-case solo.
- [Bajo] cs_layout:80-107 — `by_serial` con mutex, cleared a >4096 serials: tras el clear, cada serial re-hace gpu_read de su control section (2 lecturas GPU por stage). Si el juego usa >4096 serials distintos en rotacion, re-leido periodico; trivial.
- [Bajo] driver_bank:247-253 — 640 llamadas a driver_bank_word por banco; para stage 5 cada llamada toma el mutex de cs_layout + lookup en unordered_map: ~640 lock/unlock por fill de banco (uncontended, nanosegundos). CPU trivial por draw.
- [Bajo] pointer_table:261-321 — cache thread_local por (bind_gen, &s, stage): si bind_gen cambia en cada bind, el scan se repite por draw (lee los ssbo <= 256 B del stage, max 32 words c/u, via memory_read_as_submitted): coste CPU por draw de compute/task/mesh; acotado (pocos buffers pequenos).
- [Bajo] pointer_table:283 — filtro de punteros: (v & 3)==0, 32..40 bits, gpu_guest, no ya bound: heuristic para distinguir punteros de datos; si el juego guarda datos con ese aspecto en ssbo pequenos, falsos positivos (regiones de pool de mas); solo afecta a la tabla de punteros (EvilOOT).
- [Bajo] pointer_table:309-318 — path no-compute: fusion de punteros cercanos (<64 MB) en regiones de 1 MB; `i++, regions--` para saltar un pointer sin pool end: correcto.
- [Bajo] cs_layout_of:72-77 — push = (c[0x51] * 4 + 15) & ~15: area de push constants redondeada a 16; si c[0x51] > 255 es uint8 (max 255*4=1020 bytes): correcto.
- [Bajo] descriptor_ok:134-149 — VirtualQuery por registro de descriptor (solo si el puntero no esta en guest): coste por registro, no por frame. Correcto (y evita el bug de "halos bloqueados" comentado).
- [Bajo] register_sampler_copy:210 — memcmp de todo nvn_samp_par para detectar cambio: solo bumpa samp_gen si cambia (optimizacion del cache de sampler_for). Correcto.
- [Bajo] driver_bank_fill:323-375 — version "bulk" de driver_bank_word (memset + puts): misma logica, menos overhead; se usa donde se puede. Correcto.
- [Bajo] line 13-15 — `#define NOMINMAX` + windows.h sin guardas: solo-Windows (VirtualQuery en descriptor_ok); el backend es solo-Windows en la practica.
- Verificado correcto: protocolo reg_gen/slot_versions (comentario 44-51: el writer bumpa slot version y DESPUES reg_gen, todo bajo reg_mu; el reader lee reg_gen sin lock y si cambio, re-resuelve: orden correcto, sin data race); regs_by_serial (borrado al re-registrar otro id con el mismo serial); texture_released (released + bump); cs_layout (magic 0x98761234, stage 5, seed_cs_control thread_local para los seed CS); seed_cs_buffer_word (offset alineado a 16, dentro de ubo/ssbo table); driver_bank_word (bank 2: handles low words; bank 0 stage 5: grid/push/ubo/ssbo/tex/img + pointer table; kSsboTable por stage; 0x610 = 2047.9375f en stage 0).

### vk_dump.cpp (479)
- [Bajo] dump_request:284-287 — targets/counts.push_back sin lock: si se llama desde otro thread que el draw (dump_present itera targets), data race. En la practica lo llama la fila del menu en el draw thread; fragil si cambia.
- [Bajo] dump_image:313-411 — por cada step dumpado crea image+buffer GPU (blit a dump_width=320 por defecto; depth a full size, p. ej. 3840x2160x4 = 33 MB): solo modo debug armado; se destruyen en dump_write.
- [Bajo] dump_write:454 — invalidate_mapped con it.w*it.h*(depth_bytes?depth_bytes:16): en el path color it.w/it.h ya son los escalados (buffer w*h*16); en depth, full size. Correcto.
- [Bajo] write_item:194 — `(v - mn[c]) * 255 / range`: aritmetica int64 sin overflow (v/mn en rango int32). Correcto.
- [Bajo] write_item:145 — `nan += bad_nan, inf += bad_inf && !bad_nan`: un texel con NaN e Inf a la vez cuenta como NaN; contabilidad del log. Correcto.
- [Bajo] depth_to_float:104-127 — muestreo por nearest con (y*src_h/h)*src_w + x*src_w/w: si w/h no dividen, algunos texeles fuente se repiten/omite; solo para el dump. Correcto.
- [Bajo] dump_buffer:426 — `n = min(n, 65536) & ~3ull`: si n<4, n=0 y return; correcto.
- [Bajo] step_wanted:301-309 — lo/hi static inicializado una vez (getenv una vez); RX_VK_DUMP_STEPS=lo-hi. Correcto.
- [Bajo] dump_present:256-282 — parseo de RX_VK_DUMP una vez (static parsed); armed_until = presents+counts[i]; seq=0 al armar. Correcto.
- [Bajo] dump_image:398 — 3D: z = min(layer, depth>>level - 1), blit de un slice [z, z+1): solo un slice por dump (el layer pedido). Correcto.
- [Bajo] line 11 — `#include <direct.h>` (Windows): _mkdir; el archivo no tiene portabilidad Linux (solo se usa en debug; el resto del backend si).
- Verificado correcto: kind_of (uint/sint/float); barrier/host_read_barrier (barriers 2 correctas: COPY->HOST read); dump_image color (blit nearest a R32G32B32A32 por kind, layouts UNDEFINED->TRANSFER_DST->TRANSFER_SRC, copy a buffer, host_read_barrier); dump_image depth (copy directo, D16/D32F/24); dump_buffer (cap 64 KB, barriers); dump_write (invalidate_mapped antes de leer, destroy despues); write_item (stats NaN/Inf, HDR tone-map 1/(1+v), PNG, RAW f32, RX_VK_DUMP_PIXELS).

### perf_report.cpp (521)
- [Bajo] summarize:329 — `ticked(folder)` abre y lee el ini en el thread de present en cada summary (cada `period` s): I/O de disco en el camino critico; el archivo es pequeno (micros) pero es I/O en el frame. Aceptable (periodico, no por frame).
- [Bajo] perf_report_init:418 — `std::atexit(at_exit)` por cada init: si perf_report_init se llama dos veces (reinit tras lost device), at_exit corre dos veces; at_exit usa try_to_lock, la segunda no hace nada. Correcto.
- [Bajo] where_now:195-199 — `movie[0] - last_movie[0]`: si los contadores del host reinician (reset del subsystem), la diferencia es negativa y resta: contabilidad ligeramente errada; no afecta al juego.
- [Bajo] perf_frame:432-450 — statics functionales (l_prof, l_readback, l_late...) no thread_local: perf_frame corre solo en el present thread (comentario 430-431); correcto.
- [Bajo] perf_frame:471 — `summarize(false), since_summary = 0, where_now()`: summarize lanza un thread detached con copia del JSON (372) y limpia maps bajo mu; where_now re-setea current al mapa nuevo. Correcto.
- [Bajo] summarize:372 — thread detached que captura dir/name/json por copia: sin acceso a estado global mutable (write_summary solo fs + send_mu); correcto.
- [Bajo] send_summary:226-234 — shutting_down + try_lock: al salir no espera detras de un curl en vuelo; deja el summary en perf_pending para la proxima sesion. Correcto.
- [Bajo] write_summary:300-308 — si pending >= kMaxPending, drena kDrainPerSummary y re-cuenta; si sigue lleno, descarta el nuevo (no escribe). Correcto (comentario 55-56).
- [Bajo] write_summary:314-318 — write a .tmp + rename (atomico); si falla, remove tmp. Correcto.
- [Bajo] read_machine:133-155 — parseo de system_text con find(" (")/find(" GB, "): fragil si cambia el formato de system_text (vk_bug_report); solo metadatos del report.
- [Bajo] ticked:88-89 — `line.compare(0, 5, "send=")` sin saltar CR: si el ini es CRLF, la linea es "send=1\r" y atoi("1\r")==1 (atoi para en el no-digito). Correcto.
- Verificado correcto: perf_measure atomic; maps/samples/current bajo mu; events atomic exchange en summarize; where_now (kMaxMaps, fresh); begin/finish_sample (pose); send_pending (sort, limit, break on busy); clean_pending (try_lock, .tmp/.headers/.answer); perf_frame (deltas de contadores cumulativos, primed, hitch, EMA); perf_report_final (summarize now + clean); at_exit (try_to_lock); ram_used_gb (Win32/proc); vram_total_gb (heap local max); upscaler_name/preset_name (static_assert).

### vk_xfer.cpp (546)
- [Bajo] copy_t2t:421-451 — copy single->multisample no existe (solo MSAA->single por resolve): si el juego copia de una textura single a una MSAA, cae en el blit y se salta con warn(13) (samples != 1 en 435). Limitacion funcional, no crash.
- [Bajo] copy_t2t:382-411 — BC->BC con !same_size no esta soportado (done=false -> warn(10)): los dos lados BC3 de tamanios distintos se salta. Raro en la practica.
- [Bajo] copy_t2t:357-366 — RX_VK_LOG_COPY: `static int logged` sin lock (single draw thread); solo modo debug. Correcto.
- [Bajo] clear_tex:474-479 — clear de color whole usa vkCmdClearColorImage en VK_IMAGE_LAYOUT_GENERAL sin texture_transition_layout previo (el depth si transita, 485): asume que la textura esta ya en GENERAL; si estaba en otro layout (p. ej. SHADER_READ_ONLY), el layout no se transiciona (la barrier de 465 no cambia layout). Fragil si cambia el tracking de layouts; en la practica el layout se transiciona al usar la textura.
- [Bajo] clear_tex:462 — channel mask != 0xf: se ignora el mask y se limpia todo con el color (warn): by design (comentario).
- [Bajo] clear_tex:488-538 — clear por region: un render pass por slice (slices = d o layers), copy_block_attachment antes/despus si hay blocks (BC): cada slice abre/cierra un VkRenderingInfo: overhead de N passes para un clear de volumen grande; amortizado (pocos clears).
- [Bajo] clear_tex:506-507 — rw/rh con redondeo a bloques BC ((x+w+3)/4 - rx): correccion de region en bloques; si la region no esta alineada a bloques se trunca (por el diseno de BC, un bloque es la unidad).
- [Bajo] copy (buffer<->tex):320-349 — buffer_side con overflow checks (165-166); d24_as_d32/d24s8_as_d32: el d32_to_d24 despues del copy (344) usa compute; memory_stamp_gpu + texture_gpu_wrote ordenado (comentario 348). Correcto.
- [Bajo] copy:303-313 — CPU path: texture_read_texels para buffers no mapeados (el juego lee su propia subida); astc/d24 sin acceso CPU se salta con warn. Correcto.
- [Bajo] resolve: (22-150) — level/layer/region del subresource, skip de mips, view_level/view_layer; overflow-safe. Correcto.
- [Bajo] buffer_side:155-161 — wb/hb = ceil(w/bw); row = copy_stride o wb*bpb; check row % bpb == 0 && row >= wb*bpb && row/bw*bw <= UINT32_MAX: stride invalido -> warn + skip. Correcto.
- Verificado correcto: Sub/resolve (region, 3D slices, skip); buffer_side (overflow-checked rows/body/size); copy (CPU/GPU paths, d24, stamps); copy_t2t (BC, resolve, copy, blit con checks de BLIT_SRC/DST y format class); clear_tex (whole/region, BC blocks, depth/stencil); full_barrier alrededor de cada operacion (vk_work.h); GprofSpan con bytes.

### vk_imgui.cpp (598)
- [Bajo] init:423-431 — si ImGui_ImplVulkan_LoadFunctions o ImGui_ImplVulkan_Init fallan, el contexto ImGui creado en 423 (y su atlas) no se destruye: fugan al salir (solo camino de fallo; tried=true impide reintento).
- [Bajo] linearize:261-266 — LUT lazy `if (!lut[255])`: correcto porque 255->255 siempre; no es thread-safe (single-thread por present).
- [Bajo] hdr10_of:275-288 — LUTs static (lin, pq, pq_white) reconstruidos si opts.hdr_white cambia; no thread-safe (single-thread).
- [Bajo] pixels:314-334 — GetPixelsAt puede devolver nullptr si el atlas no tiene la fila (fuera de rango); no se comprueba. En la practica rects vienen del atlas (UpdateRect dentro). Fragil si ImGui cambia.
- [Bajo] update_texture:356 — si create_buffer falla (VRAM llena), retorna sin status: la textura se pide otra vez el frame siguiente (by design, 567-570).
- [Bajo] record_to:537-554 — paleta de correccion de 128 entradas con hash (11r+37g+53b)%128: colisiones posibles (entry.original != c detecta y recalcula); correcto, con colision el ultimo color gana (entry se reutiliza para otro color -> se pinta mal hasta que otro vertice del mismo color lo fija). En la practica 128 entradas para una paleta pequena del menu: colisiones raras.
- [Bajo] record_to:560-565 — dd->Textures se itera y luego se pone nullptr (566): si update_texture falla para una textura, textures_ok=false y el overlay se omite; la textura se reintenta el frame siguiente. Correcto.
- [Bajo] begin:496-499 — DeltaTime con static last (thread_local no; single present thread): clamp a 0.25 s; primer frame 1/60. Correcto.
- [Bajo] prebake:508-517 — to_bake/kept/baked_sizes se limpian y rellenan; bake_some hace max 4 por frame (rasteriza ~100 glyphs c/u): amortizado. Correcto.
- [Bajo] script_fonts:158-193 — `done` y `system_merged` static: una vez por lenguaje y por archivo de sistema; merge() guarda bytes en script_data (vive todo el proceso, by design 196-197). Correcto.
- [Bajo] name_fonts:198-209 — recorre names_shown_since y fusiona fuentes si faltan glyphs; IsGlyphInFont en body+strong (no heading): por el comentario (los nombres se dibujan en body/strong). Correcto.
- [Bajo] reap:239-253 — swap-pop sin lock (single present thread); kFramesLater = kPresentSlotsMax+1 (comentario 231-237 explica por que no 4). Correcto.
- [Bajo] layout:300-312 — barrier2 con srcAccessMask=0 en el primer (307-308: src_stage FRAG_SHADER, access 0): legal (ningun access previo que ordenar). Correcto.
- [Bajo] update_texture:404-405 — flush_mapped tras empaquetar todos los rects: comentario "Sequential-write need not be coherent; publish every packed rectangle" — correcto.
- [Bajo] update_texture:406-411 — layout UNDEFINED->TRANSFER_DST (create) o SHADER_READ_ONLY->TRANSFER_DST (update), copy, TRANSFER_DST->SHADER_READ_ONLY: layouts correctos.
- [Bajo] record:593-596 — index fuera de swap_views -> image/view nulos -> record_to hace solo Render+reap (558-559 return tras texturas). Correcto.
- Verificado correcto: open_game_files (romfs_read 256 MB cap); game_font (IM_ALLOC, atlas owns); bundled_font (FontDataOwnedByAtlas=false); load_fonts (las 3 o ninguna, fallback Libertinus); ScriptFonts kScriptFonts (ja/zh/ko/*); expand (%WINDIR%); merge (MergeMode a las 3); Tex/Dead (deferred destroy kFramesLater); target_format (offscreen RGBA); is_srgb; linearize (sRGB->linear LUT); hdr10_of (PQ, Rec.2020, paper white); pixels (RGBA32/Alpha8); init (LoadFunctions, PipelineInfoMain, ImageCount=kPresentSlotsMax+1, UseDynamicRendering); logo (LONGSHOT_LOGO); bake_some; begin (format change -> CreateMainPipeline); record_to (colour_vision palette, linearize/hdr10, textures, dynamic rendering load/store).

### vk_programs.cpp (834)
- [Bajo] load_worker:329 — SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL) sin #ifdef _WIN32: API solo-Windows; el archivo tiene otros bloques #ifdef _WIN32/#else (thread_major_faults, ram_total_mb), incoherencia de portabilidad (el backend es solo-Windows en la practica).
- [Bajo] ProgramUse::begin:680 — `static thread_local std::unordered_set<uint64_t> seen` crece sin cota: cada serial usado se inserta y nunca se borra; si los serials de programa son monotonicos (no reciclados), en sesiones largas el set crece sin limite (memoria, lento).
- [Bajo] ProgramUse::begin:679-683 — `last_serial[2]` + `seen`: el primer uso se reporta una vez por serial por thread; si dos threads usan el mismo serial, ambos reportan su propio "primer uso" (by design, per-thread).
- [Bajo] load_worker:337-341 — worker por encima del cap duerme en bucle de 20 ms (wait_for) hasta que el cap sube o la cola se vacia: retardo maximo ~20 ms en la transicion loading->play; trivial.
- [Bajo] workers_cap:322-323 — `load` clamp a [play, 16]: el cap de loading nunca puede ser menor que el de play (intencional por el comentario); si el usuario fija RX_VK_LOAD_WORKERS=4 y RX_VK_LOAD_WORKERS_LOADING=2, se usa 4.
- [Bajo] workers_cap:322 — getenv+atoi de RX_VK_LOAD_WORKERS en static const (una vez): si la env cambia en runtime no se refleja; correcto para su uso.
- [Bajo] load_at_create:561 — `static const bool unlisted` con getenv dos veces (RX_VK_LOAD_UNLISTED): inicializado una vez por thread en la primera llamada; correcto.
- [Bajo] load_work:173 — `static thread_local std::unique_ptr<PipeNote> note` nunca se libera (thread_local): una PipeNote por thread de worker; trivial.
- [Bajo] load_work:209 — `bytes += d.size - program_cache_code_in_record(...)`: si code_in_record > d.size (dano), bytes se hace negativo (int64_t); solo contabilidad del census.
- [Bajo] load_work:254-264 — double-check de job.draw_waiting alrededor de la lectura del disco y la creacion del pipeline: evita hacer un pipeline que el draw ya no espera; correcto (race benigno).
- [Bajo] load_publish:303-315 — publicado bajo job->mu; job_by_key.erase bajo jobs_mu; jobs_in_flight.fetch_sub con release: orden correcto, el pick publica (los workers nunca toman shader_mu, por el comentario 299-302).
- [Bajo] programs_index:458 — `std::thread(load_worker, i).detach()` x n: threads detached, nunca se unen; mueren solo al salir el proceso. Aceptable (lifecycle del proceso).
- [Bajo] programs_index:434-452 — index_ready como guard de una sola vez; si programs_index se llama en paralelo dos veces, ambos pueden pasar el check y duplicar trabajo (data race en index_notes etc.). En la practica se llama una vez desde vk_main; fragil si se cambia.
- [Bajo] load_wait_note:406-431 — wait_worst_ns CAS loop correcto; wait_long_ns += ns (fetch_add) sin lock; marker_mu serializa la escritura del marker. Correcto.
- [Bajo] programs_frames_note:489-505 — lacked_marked/wait_marked bajo marker_mu; correcto.
- [Bajo] programs_load_wait:507-536 — si el job no ha empezado (state 0), el draw lo ejecuta en su thread (urgent); si ya va (state 1), espera en cv. draw_waiting se fija antes del CAS: el worker puede verlo y deferir pipelines. Correcto.
- [Bajo] programs_created:626-654 — created_pending=1 (no ++): si dos creates en paralelo, el segundo no re-setea; created_this_frame.push_back sin lock hasta el lock_guard final (650). created_this_frame se toca bajo life_mu (650-653) y en programs_presented bajo life_mu (613-617). OK.
- [Bajo] programs_freed:664-667 — purge de freed_serials > kFreedKeepS (30 s) en cada free: O(n) en la cola, amortizado. Correcto.
- [Bajo] programs_presented:607-619 — last_present_ns.exchange + game_presents.fetch_add (relaxed); created_this_frame se procesa bajo life_mu. Correcto.
- [Bajo] programs_census_log:773 — p99 = v[min(size-1, size*99/100)]: con size=1, min(0, 0)=0 ok; con size pequeno, index valido. Correcto.
- [Bajo] descriptor_arrays_note:811-823 — array_limits_known sin lock la primera vez? No: esta bajo array_census_mu (814). Correcto.
- Verificado correcto: LoadJob con state atomic + cv; job_by_key hasta published; workers_cap play/loading; load_mode/struck_last_session; ram_total_mb (Win32/Linux); programs_load_decide (marker + RAM); wait_worst/long/strike logic; module_ids (ids_ready once, module_id_learned, module_ids_flush told<3); ProgramUse::begin/end (thread_local last_serial/seen, census); programs_census_log (median/p99/worst, units/ready/loading/alive); descriptor_arrays (limits una vez, note/log bajo lock).

### vk_vma.cpp (890)
- [Bajo] reaper(): thread detached; `reaping` es int no atómico, pero todos los accesos van bajo lock (verificado); `reap_now` modifica `reaping` bajo lock y decrementa fuera: ventana sin data race practico, estilo fragil.
- [Bajo] alloc_sparse_block: fija `r.size = req.alignment` (el bloque = alignment): si el juego pide alignment > size real, sobredimensiona el bloque; no hay comprobacion de que alignment cubra el uso.
- [Bajo] vram_usage: lee env statics (RX_VK_TEST_ALLOWED_MB/FILE/FOLLOW) y past_allowance: comportamiento depende del entorno en runtime; correcto como test knob, documentar.
- [Bajo] create_image_in_class: `cr.alignment = max(mr->alignment, kClassAlign)` con vmaAllocateMemory + vmaCreateAliasingImage: correcto; el aliasing asume compatibilidad de formato dentro de la clase.
- [Bajo] Fallback a system memory si VRAM llena (359-367): intencional (no fallar), pero puede ocultar OOM real en mediciones.
- Verificado correcto: pools (image_pool 32 MB kImageBlock, target_image_pool, texture_pool + texture_small_pool size-class), compact_ctx/compact_pass (image_compact_begin/pass/bind/ignore/pass_end), reaper con reap_cap = 1/8 del allowance (128 MB-1 GB), contadores atomicos image_bytes[2]/buffer_bytes[2], create_buffer WITHIN_BUDGET para host-visible (#1879), sparse buffers (create_sparse_buffer/alloc_sparse_block).
- [BAJO] vk_coopmat.cpp:run_shader:232-235 — FUGA de recursos en el camino de timeout: si vkWaitForFences falla (5 s) tras haberse enviado el dispatch, se destruye solo el shader module y se retorna, fugando fence, command pool, descriptor pool, pipeline, pipeline layout, descriptor set layout, buffer y device memory. Es solo código de test de arranque (no en caliente), pero es una fuga real de objetos Vulkan.
- [BAJO] vk_coopmat.cpp:run_shader:195 — vkAllocateDescriptorSets no comprueba su VkResult; si falla, set=0 y vkUpdateDescriptorSets con dstSet=0 es inválido.
- [BAJO] vk_coopmat.cpp:run_shader:207 — vkAllocateCommandBuffers no comprueba su VkResult; si falla, cmd=0 y vkBeginCommandBuffer(0) es inválido.
- [BAJO] vk_coopmat.cpp:run_shader:210 — vkBeginCommandBuffer no comprueba su VkResult.
- [BAJO] vk_coopmat.cpp:run_shader:146 — vkBindBufferMemory no comprueba su VkResult.
- [BAJO] vk_coopmat.cpp:run_shader:160,164 — vkCreateDescriptorSetLayout / vkCreatePipelineLayout no comprueban su VkResult.
- [BAJO] vk_coopmat.cpp:run_shader:191 — vkCreateDescriptorPool no comprueba su VkResult.
- [BAJO] vk_coopmat.cpp:run_shader:203 — vkCreateCommandPool no comprueba su VkResult.
- [BAJO] vk_coopmat.cpp:run_shader:129 — vkCreateBuffer no comprueba su VkResult (si falla, buffer=0 y vkGetBufferMemoryRequirements(0) es inválido).
- [BAJO] vk_coopmat.cpp:run_shader:229 — timeout de 5 s fijo; en una GPU muy lenta o con otro job en la cola, el test fallaría aunque el hardware sea correcto, forzando software_multiplies (fallback lento). Límite de robustez, no bug.
- [BAJO] vk_coopmat.cpp:run_shader:169-177 — RequiredSubgroupSize=32 solo se encadena si dev.sg32_stages tiene COMPUTE; si el dispositivo no soporta 32 lanes en compute, el test puede correr con subgrupos de otro tamaño (resultado inválido no detectado).
- [BAJO] vk_coopmat.cpp:coopmat_init:889-893 — RX_VK_NATIVE_MMA=0 desactiva nativo y retorna sin fijar mma_software; se asume que native_mma=false implica software en el caller (vk_main). Verificar interpretación.
- [BAJO] vk_coopmat.cpp:override_order:925-938 — si el override da menos valores que order.size(), los restantes conservan el orden medido (mix) sin advertencia. Modo diagnóstico.
- [BAJO] vk_coopmat.cpp:software_multiplies:757-762 — fija native_mma=true junto a mma_software=true; el nombre es contraintuitivo (native_mma=true indica que el lowering emite HMMA_nx2, que luego se baja a software). Coherente con el comentario, pero confuso.
- [BAJO] vk_coopmat.cpp:to_half:30-37 — conversión float->half sin denormales/overflow/rounding; documentado "small integers only: exact". Solo tests.
- [BAJO] vk_coopmat.cpp:choose_staged_b:674 — mma_software_staged_b = maxComputeSharedMemorySize (límite de la GPU, no el tamaño real del tile de 256 B/subgroup). Coherente con su nombre (límite disponible).
- [BAJO] vk_coopmat.cpp:choose_software_form:706-750 — orden fijo Dot2/UnrolledF16/Unrolled; si "did not run" se loguea y continúa. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:894-901 — dos llamadas a vkGetPhysicalDeviceCooperativeMatrixPropertiesKHR (cuenta + relleno); si n=0, shape/shape16 false -> software. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:922 — ok = measure_order() && test_multiply(); short-circuit correcto.
- [BAJO] vk_coopmat.cpp:wmma16_init:802-807 — test_multiply_wmma16; si falla, desactiva fast/fused y software. Correcto.
- [BAJO] vk_coopmat.cpp:build_shader:97-98,500-503 — built-ins LocalInvocationId/GlobalInvocationId/SubgroupLocalInvocationId como Input; correcto para compute.
- [BAJO] vk_coopmat.cpp:software_test_input:550 — half() | half() << 16: << tiene mayor precedencia que |, correcto.
- [BAJO] vk_coopmat.cpp:software_words_compare:602-621 — tolerancia 2 ulps; nan_as_one normaliza NaN. Correcto.
- [BAJO] vk_coopmat.cpp:measure_order:281-304 — find() O(count*32*count), trivial. Correcto.
- [BAJO] vk_coopmat.cpp:run_shader:240-247 — en "pipeline creation failed" se destruye module/layout/dsl/buffer/memory; correcto.
- [BAJO] vk_coopmat.cpp:run_shader:236 — vkDestroyFence(0) es legal no-op. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:839 — frag_nan_guard = !e || atoi(e)!=0; "0" desactiva, resto activa. Documentado.
- [BAJO] vk_coopmat.cpp:coopmat_init:843 — position_invariant de policy; el override RX_VK_NO_INVARIANT se lee en vk_main, no aquí.
- [BAJO] vk_coopmat.cpp:coopmat_init:850-855 — graphics_table_loads con log de la razón si v=0 pero sería 1. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:862-875 — mesh_fallback_* lógica de env correcta.
- [BAJO] vk_coopmat.cpp:coopmat_init:878-882 — fetch_bounds/fetch_bounds_buffers/nan_bits/mesh_fallback_strict_fmul de policy. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:885-888 — RX_VK_MMA_SOFTWARE=1 fuerza software antes de leer RX_VK_NATIVE_MMA. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:910-913 — solo 16x16x16 (RDNA3/4) -> wmma16_init. Correcto.
- [BAJO] vk_coopmat.cpp:table_loads_wanted:815-819 — v=1 por defecto; 0 si no host_import o no device_addresses. Correcto.
- [BAJO] vk_coopmat.cpp:shared_warp_wanted:823-825 — env vacía usa by_policy. Correcto.
- [BAJO] vk_coopmat.cpp:software_unroll_wanted:639-642 — RADV o (RDNA4 y AMD_PROPRIETARY) por defecto. Correcto.
- [BAJO] vk_coopmat.cpp:software_stage_b_wanted:633-635 — compute_pinned_32 y (env ? !off : RADV). Correcto.
- [BAJO] vk_coopmat.cpp:software_dot2_wanted:626-628 — mixed_dot_f16 y (!env || !off). Correcto.
- [BAJO] vk_coopmat.cpp:software_form_words:596-600 — genera input y corre shader. Correcto.
- [BAJO] vk_coopmat.cpp:software_test_shader:470-535 — construye el shader de test; staged añade tiles y subgroup_id. Correcto.
- [BAJO] vk_coopmat.cpp:software_test_input:538-581 — input determinista xorshift; warps especiales cada 8. Correcto.
- [BAJO] vk_coopmat.cpp:console_a/b/c:55-57 — layout del console; verificado por el test. Correcto.
- [BAJO] vk_coopmat.cpp:TestShader:60-71 — helper SPIR-V; word_ptr/word/store/at/pack/element. Correcto.
- [BAJO] vk_coopmat.cpp:build_shader:73-119 — módulo base; capabilities, tipos, buffer, lane, body, entry point. Correcto.
- [BAJO] vk_coopmat.cpp:run_shader:122-249 — dispatch 32 lanes; buffer host-visible; pipeline; fence; cleanup. Hallazgos de leak y comprobaciones anotados.
- [BAJO] vk_coopmat.cpp:measure_order:254-308 — probe de layout; put/load/find. Correcto.
- [BAJO] vk_coopmat.cpp:test_multiply:316-358 — test 16x8x16 vs CPU. Correcto.
- [BAJO] vk_coopmat.cpp:test_multiply_wmma16:362-446 — test 16x16x16 con tiles; 256 elementos. Correcto.
- [BAJO] vk_coopmat.cpp:choose_software_form:680-752 — elige forma de software por self-test. Correcto.
- [BAJO] vk_coopmat.cpp:choose_staged_b:649-678 — B por workgroup memory si self-test coincide. Correcto.
- [BAJO] vk_coopmat.cpp:software_dot2_extension_wanted:828-831 — combina unroll_wanted y dot2_wanted. Correcto.
- [BAJO] vk_coopmat.cpp:table_loop_wanted:766-768 — env o RADV, y dynamic_indexing. Correcto.
- [BAJO] vk_coopmat.cpp:mesh_pages_wanted:769-771 — env o INTEL_OPEN_SOURCE_MESA. Correcto.
- [BAJO] vk_coopmat.cpp:coopmat_init:833-945 — función completa leída y verificada.


## Observaciones de arquitectura / mantenibilidad
(ningún hallazgo aún)