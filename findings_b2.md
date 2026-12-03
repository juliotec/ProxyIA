# Hallazgos auditoria play (vk_draw, vk_replay, vk_memory, vk_texture)


## vk_draw.cpp (13796 lineas)

### D1 [BAJO] mask_stabilize: vkCreateImageView sin comprobar (linea 9356)
- Archivo: gpu/vk/vk_draw.cpp, funcion mask_stabilize (bloque tree-shadow mask, ~9280-9397)
- Causa: el resultado de vkCreateImageView(dev.device, &vc, nullptr, &hist_view[i]) no se comprueba. Si falla, hist_view[i] conserva el handle anterior (ya entregado a mask_retire, que lo destruye a los 120 frames) y el dispatch usa un view destruido (use-after-free). Probabilidad baja (crear view casi nunca falla) pero es un use-after-free real.
- Fix: comprobar VK_SUCCESS; si falla, hist_view[i]=VK_NULL_HANDLE y abortar el dispatch (o reintentar).

### D2 [BAJO] pipeline_cache_save: carrera en la toma de busy para force (linea 13776-13784)
- Archivo: gpu/vk/vk_draw.cpp, funcion pipeline_cache_save(bool force)
- Causa: cuando busy ya esta en true, el hilo force hace while (busy.load()) Sleep(1); busy = true;. Entre que el bucle ve busy==false y escribe busy=true, otro hilo puede hacer busy.exchange(true) y entrar a save() a la vez: dos save() concurrentes (fetch/doble escritura del mismo archivo). Ademas el spin con Sleep(1) en el cierre puede alargar el exit.
- Fix: usar un mutex o un exchange atomoico tras el wait (mientras (busy.exchange(true)) Sleep(1);).

### D3 [BAJO] record_draw: gpu_read por draw en hot path (lineas 13386-13435)
- Archivo: gpu/vk/vk_draw.cpp, funcion record_draw
- Causa: con RX_VK_FLASH_RECORD, cada draw hace host->gpu_read de hasta 16*512 bytes de UBOs + args indirectos desde el replay thread. Es un diagnostico opt-in (solo con la env), pero si se deja puesta bloquea el replay thread en cada draw.
- Nota: solo con la env RX_VK_FLASH_RECORD; impacto limitado.

### D4 [INFO] draw_records: map global sin tope de entradas (linea 13370)
- std::map<uint64_t, vector<string>> draw_records; se poda a 6 frames (linea 13434) pero solo dentro de record_draw. Sin RX_VK_FLASH_RECORD no crece. OK.

### D5 [INFO] probe_image: full_barrier antes y despues de cada copia de 16 bytes
- Solo con RX_VK_PROBE (diagnostico). Coste alto pero opt-in.

## vk_replay.cpp (8949 lineas)

### R1 (MEDIO) - present_tagged: el hilo que presenta bloquea hasta RX_VK_FRAME_GATE_MS (1000 ms por defecto) esperando la senal del CPU
- Archivo/funcion: gpu/vk/vk_replay.cpp, present_tagged, lineas 8496-8513.
- Causa exacta: con RX_VK_ASYNC=1 (render thread) y RX_VK_PRESENT_AFTER_SIGNAL (on por defecto), el hilo que presenta hace
  bh_signal_cv.wait_for(lk, after_ms, ...) con after_ms = max(RX_VK_FRAME_GATE_MS, RX_VK_HOLD_MS) = 1000 ms por defecto,
  esperando a que el hilo principal senale el evento que la espera de su submit no cumple (bh_cpu_wait_open). Si la senal
  llega tarde o no llega (bug del juego, frame largo, main thread bloqueado), el present se retiene hasta 1 s en el hilo de
  presentacion: un frame se queda sin mostrar durante un segundo (o se suelta con el frame a medias, "let go after
  RX_VK_FRAME_GATE_MS"). Es un tradeoff documentado (evita presentar frames a medias), pero el timeout por defecto de 1 s
  es muy largo para un camino de presentacion; en RDNA 4 (y cualquier GPU) un present retenido 1 s se ve como un TDR-like
  freeze para el usuario, aunque el device no se pierde.
- Severidad: MEDIA (solo con RX_VK_ASYNC=1, que esta off por defecto; con RX_VK_ASYNC=0 no aplica).

### R2 (BAJO) - bh_cpu_value: std::unordered_map sin cota, crece con cada handle de evento distinto
- Archivo/funcion: gpu/vk/vk_replay.cpp, bh_cpu_value (linea 8370), escrito en bh_signal_meets (8389) y consultado en
  bh_note_waits (8381) / bh_cpu_wait_open (8401).
- Causa exacta: cada nvnEventSignal distinto (handle de evento del juego) inserta una entrada que nunca se borra. En
  practica el juego reutiliza un numero finito de handles de evento, asi que el crecimiento esta acotado por el juego;
  pero no hay cota ni limpieza en el codigo: si un juego crea eventos nuevos sin fin (o si los handles cambian por
  remap), el mapa crece sin limite. Tambien se recorre sin lock en bh_cpu_wait_open (llamada desde present_tagged bajo
  submit_order_mu) mientras bh_signal_meets lo modifica bajo submit_order_mu: consistente, pero bh_note_waits (submit_q)
  lo lee bajo submit_order_mu tambien - OK. Solo falta la cota.
- Severidad: BAJO.

### R3 (BAJO) - bh_waits: anillo fijo de 256, las entradas se pisan con mas de 256 esperas abiertas
- Archivo/funcion: gpu/vk/vk_replay.cpp, bh_note_waits, linea 8383: bh_waits[bh_waits_n++ % 256].
- Causa exacta: si hay mas de 256 NOP_WAIT_EVENT abiertos (no cumplidos) entre submits, el anillo sobrescribe entradas
  anteriores (incluidas las que todavia estaban open): bh_cpu_wait_open() deja de ver esas esperas y present_tagged no
  espera por ellas. El comentario dice "the last 256 (~14 a frame)", asi que es una aproximacion documentada; con un juego
  que acumule >256 esperas CPU-senalizadas a la vez, el presente se entrega sin esperar la senal (frame a medias).
- Severidad: BAJO (solo RX_VK_ASYNC=1; el caso normal esta muy por debajo de 256).

### R4 (BAJO) - held_tex_releases / held_prog_releases: vectores sin cota mientras blocked_n > 0
- Archivo/funcion: gpu/vk/vk_replay.cpp, job loop del render thread (lineas 8196-8215) y texture_released_of /
  program_released_locked (8531-8556).
- Causa exacta: mientras una cola esta detenida (blocked_n > 0), cada release de textura/programa se apila en
  held_tex_releases / held_prog_releases sin cota. Si el juego libera muchos recursos mientras la cola sigue detenida
  (ej. un cargado largo con colas bloqueadas), los vectores crecen sin limite hasta que update_blocked los drena. En
  practica el juego drena pronto (cada submit/present llama a update_blocked), pero no hay tope ni log de overflow.
- Severidad: BAJO.

### R5 (INFO) - RX_VK_TIMELINE: static std::vector<T> frame sin cota entre presents
- Archivo/funcion: gpu/vk/vk_replay.cpp, job loop, lineas 8251-8277.
- Causa exacta: frame crece con cada submit/present y se limpia solo en un JOB_PRESENT (linea 8277). Si el juego hace
  submits sin presents durante mucho tiempo (p. ej. en un cargado), el vector crece sin cota. Solo con RX_VK_TIMELINE
  (diagnostico opt-in).
- Severidad: INFO.

## vk_memory.cpp (7799 lineas)

Leido 100% (1-7799, trozos de ~275 lineas; 2468-2560 y 2620-2760 releidos para confirmar).

### Hallazgos

Sin hallazgos (ningun M). Todo lo leido es diseno documentado:
- workarounds de driver (RADV 1.3 GB de imports retirados -> 15-45 ms/envio; device lost AMD 53caac5f/ee7764a6),
- diagnosticos opt-in (RX_VK_CAPTURE, RX_VK_WB_OBSERVE, RX_VK_MSYNC_PASS, RX_VK_BG_IMPORT, RX_VK_MIRROR_TIGHT, RX_VK_KEEP_RETIRED),
- tradeoffs medidos (wb_diff ~20% fps por defecto ON; mirror_sparse_on medido en RTX 4070 SUPER + 3060 Ti; heat decay /4 cada 16 envios; import cap 4500 MB en >=12 GB).

### Notas de diseno (no hallazgos)
- Guest memory: cada pool NVN importado como memoria host, un buffer, sin copia espejada; ~2400 pools importados perezosamente.
- mirror_make hereda de pools retirados (synced_epoch==mirror_epoch -> parte entera; por lo demas runs por pagina/region con protect_bare); cap_pages_over captura paginas al momento del envio.
- sparse: kSparseIdleEpochs=600; sparse_reap unbind+free cuando la GPU pasa; spares conservados para el proximo mirror del mismo tamano.
- write-back diff: sombra por pool (VRAM), shaders/wb_diff.comp copia solo palabras distintas; shadow_written_all tope 8M paginas; shadow_room 1/8 VRAM (512 MB integrada); wbd_split vectores de 16 B, max 64 KB (tests/test_wb_diff_split.py).
- memory_end_submission: late_fix_shadows_freed/reap/emit, reporte cada 600 envios, writebacks ordenados+fusionados por pool, wbd_table_get, transfer_barrier, dispatch min(n,65535) x ceil, synced_gen=gen_now.
- msync pass (RX_VK_MSYNC_PASS ON salvo off): runs de captura como chunks wb_diff, msync_blocks[16] x 256 KB (8192 chunks), flush sin sitio -> copias con log.
- memory_begin_submission: reap_mirrors, sparse_reap, retired_imports_give_back, mirror_epoch++, imports_give_back, publish_tex_spans, mirrors_trim, heat decay, mirrors_by_heat cada 64, sparse_release/want_live/grow, mirror_make por wanted (heat desc), trims_settle, publish_cap_ranges.
- gpu_buffer_bind (5462-5598, ruta caliente): fast path TlPool, pools_mu, RX_VK_ASYNC_IMPORT <=4 MB, mirror_make, MIRROR_WANTED, sparse, mirror_sync, wb_leave_out, note_direct_write, shadow_forget.
- Mirrors devueltos: kIdleEpochs=600, kLongIdle=6000; retired imports GRACE en Windows AMD/Intel; RX_VK_RETIRE_SECS 30 / MIN 2; RX_VK_IMPORT_HIGH 85 / LOW 75.
- mirrors_by_heat: los wanted mas calientes primero, quita sitio a heat<wh/2; mirror_heat_on por defecto <=6.5 GB VRAM (solo 4 GB tarjeta).
- take_capture (3599-3787): late_fix_take, late_defer_split, vk_timeline_wait, guarded_copy, cap_bufs retire, stamp_page, tex shadow update (barrido 256 capturas, kShadowMax), cap_entry_set, spare push <=8.
- capture_make (2468): reuso de spares, rangos espejados (union cap+tex+pool), capture_scan, RX_VK_CAPTURE_WAIT=2 por defecto, shadow_written, cap_buf_get <=256 MB, copy_split.
- guest_span cache thread_local gen (~8% del tiempo de replay); bind_memo[256] thread_local (stamp = pools_gen ^ mirror_epoch*golden).
- game_pool_of (EvilOOT 11-07): tablas de puntero detenidas al fin del chunk, hierba recortada.
- Linux dma-buf/udmabuf sobre memfd (sin copia, fijado una vez; pool >64 MB = varios dma-buf en un buffer sparse).

## vk_texture.cpp (7191 lineas)

### T1 [BAJO] upload_defer: el comentario del presupuesto no coincide con el valor por defecto (lineas 3680-3689)
- Archivo/funcion: gpu/vk/vk_texture.cpp, upload_defer, lineas 3680-3689.
- Causa exacta: el comentario (3680-3682) dice "RX_VK_UPLOAD_BUDGET_MS=<n>: the budget (40: only an area load's burst; at 8 the ground's streamed textures wait a frame...)" como si 40 fuera el valor por defecto, pero el codigo (3689) usa `getenv("RX_VK_UPLOAD_BUDGET_MS") ? atof(...) : 12.0`. El valor por defecto real es 12 ms (el comentario de 3688 lo confirma: "Limit NPC/prop ASTC upload stalls to 12 ms per frame"). Es solo un comentario desfasado (no hay bug de comportamiento), pero engana a quien ajuste el presupuesto: el texto describe el comportamiento de 40 ms (solo el burst de carga de area) mientras el comportamiento real a 12 ms es mas agresivo (mas ASTC se difiere un frame).
- Fix: actualizar el comentario a 12 (o documentar los tres valores: 12 por defecto, 40, 8).

### Nota de diseno (sin hallazgos)
- Todo lo leido en vk_texture.cpp (1-7191) es diseno documentado: un VkImage por storage de textura, cache por storage+descriptor, regla de GPU-owned, layout GENERAL, destruccion diferida.
- Presupuesto y presion (6366-6572): regla del 90%, 97% (driver), linea de cuenta del driver (count_line_pct), reserva de commit de Windows (RX_VK_COMMIT_RESERVE_MB 2560), presion de memoria de Linux (MemAvailable/SwapFree, PressureHold, solo iGPU recorta presupuesto), arbiter de mem_account. Todo medido y documentado.
- Eviccion (6694-7011): SIEVE (NSDI 2024) para el orden, drawn_over / drawn_over_shifted (target_overlap, an_eighth), keep_finalized (RX_VK_KEEP_FINALIZED_MB), keep_rendered (keep_rendered.h), unflushable (256 MB), write-back por lotes (64 / 512 MB) o retiring (retire_record/retire_finish), evict_reason (tally, texels_lost). Todo documentado con mediciones.
- texture_released (7043-7080): output_preview borra las texturas del storage antes de reusar la direccion guest (fence de retiro); lo demas marca released + release_gen. Correcto.
- texture_read_texels (7119-7188): swizzle GOB (Switch 2) por ejecuciones de 16 bytes contiguos; la formula de offset (gob, gobs_x, rows_y, block) es la disposicion GOB estandar 8x64; en write, memory_stamp + gpu_written=false para todo el storage. Correcto.
- texels_fit (7101-7114): comprobacion de desbordamiento (__builtin_mul/add_overflow) del offset maximo + longitud contra el buffer destino. Correcto.

================================================================================
INFORME FINAL - Auditoria profunda vk_draw / vk_replay / vk_memory / vk_texture
================================================================================
Alcance: 37.732 lineas leidas al 100% (vk_draw 13796, vk_replay 8949, vk_memory 7799, vk_texture 7191).
Enfoque: AMD RDNA 4 primero; cubierto RDNA 3/2/1, NVIDIA, Intel.
Criterio: solo problemas reales (bug, perf, sync, memoria, arquitectura). Todo lo demas es
diseno documentado con mediciones (workarounds de driver, diagnosticos opt-in, tradeoffs medidos).

Resumen: 0 CRITICO, 1 MEDIO, 7 BAJO, 3 INFO. Ninguno es especifico de RDNA 4; todos son
transversales a GPU (aplican igual a RDNA 4, RDNA 3/2/1, NVIDIA, Intel). Ninguno causa
corrupcion de imagen ni perdida de device en el camino por defecto; el unico bug de
correctitud real (use-after-free, D1) requiere que vkCreateImageView falle (raro).

--------------------------------------------------------------------------------
ORDENADO POR SEVERIDAD (mayor a menor)
--------------------------------------------------------------------------------

[1] MEDIO - R1 - present_tagged retiene el present hasta 1 s esperando la senal del CPU
    Archivo/funcion/linea: gpu/vk/vk_replay.cpp, present_tagged, lineas 8496-8513.
    Causa exacta: con RX_VK_ASYNC=1 (render thread) y RX_VK_PRESENT_AFTER_SIGNAL (on por
    defecto), el hilo que presenta hace bh_signal_cv.wait_for(lk, after_ms, ...) con
    after_ms = max(RX_VK_FRAME_GATE_MS, RX_VK_HOLD_MS) = 1000 ms por defecto, esperando que el
    hilo principal senale el evento que la espera de su submit no cumplio (bh_cpu_wait_open).
    Si la senal llega tarde o no llega (frame largo, main thread bloqueado), el present se
    retiene hasta 1 s: un frame se queda sin mostrar un segundo (o se suelta a medias). Es un
    tradeoff documentado (evita presentar frames a medias), pero 1 s de timeout en el camino de
    presentacion se ve como un freeze tipo TDR (sin perder el device).
    GPU: transversal (RDNA 4 incluido). Solo con RX_VK_ASYNC=1 (off por defecto).

[2] BAJO - D1 - mask_stabilize: vkCreateImageView sin comprobar (use-after-free)
    Archivo/funcion/linea: gpu/vk/vk_draw.cpp, mask_stabilize (bloque tree-shadow mask), linea 9356.
    Causa exacta: el resultado de vkCreateImageView(dev.device, &vc, nullptr, &hist_view[i]) no
    se comprueba. Si falla, hist_view[i] conserva el handle anterior (ya entregado a mask_retire,
    que lo destruye a los 120 frames) y el dispatch usa un view destruido: use-after-free.
    GPU: transversal. Probabilidad baja (crear un view casi nunca falla), pero es el unico bug
    de correctitud real de la auditoria (UAF). Prioridad de fix mas alta dentro de BAJO.

[3] BAJO - D2 - pipeline_cache_save: carrera en la toma de busy para force
    Archivo/funcion/linea: gpu/vk/vk_draw.cpp, pipeline_cache_save(bool force), lineas 13776-13784.
    Causa exacta: cuando busy ya esta en true, el hilo force hace while (busy.load()) Sleep(1);
    busy = true;. Entre que el bucle ve busy==false y escribe busy=true, otro hilo puede hacer
    busy.exchange(true) y entrar a save() a la vez: dos save() concurrentes (doble escritura del
    mismo archivo). Ademas el spin con Sleep(1) en el cierre puede alargar el exit.
    GPU: transversal. Fix: exchange atomoico tras el wait (mientras (busy.exchange(true)) Sleep(1);).

[4] BAJO - R4 - held_tex_releases / held_prog_releases: vectores sin cota mientras blocked_n > 0
    Archivo/funcion/linea: gpu/vk/vk_replay.cpp, job loop del render thread (8196-8215) y
    texture_released_of / program_released_locked (8531-8556).
    Causa exacta: mientras una cola esta detenida (blocked_n > 0), cada release de textura/programa
    se apila sin cota hasta que update_blocked los drena. En practica el juego drena pronto (cada
    submit/present llama a update_blocked), pero no hay tope ni log de overflow.
    GPU: transversal (solo RX_VK_ASYNC=1, off por defecto).

[5] BAJO - R2 - bh_cpu_value: std::unordered_map sin cota
    Archivo/funcion/linea: gpu/vk/vk_replay.cpp, bh_cpu_value (8370), escrito en bh_signal_meets
    (8389), consultado en bh_note_waits (8381) / bh_cpu_wait_open (8401).
    Causa exacta: cada nvnEventSignal distinto inserta una entrada que nunca se borra. En practica
    el juego reutiliza un numero finito de handles (crecimiento acotado por el juego), pero no hay
    cota ni limpieza: si un juego crea eventos nuevos sin fin, el mapa crece sin limite.
    GPU: transversal (solo RX_VK_ASYNC=1).

[6] BAJO - R3 - bh_waits: anillo fijo de 256, se pisan con mas de 256 esperas abiertas
    Archivo/funcion/linea: gpu/vk/vk_replay.cpp, bh_note_waits, linea 8383: bh_waits[bh_waits_n++ % 256].
    Causa exacta: con mas de 256 NOP_WAIT_EVENT abiertos (no cumplidos) entre submits, el anillo
    sobrescribe entradas anteriores (todavia open): bh_cpu_wait_open deja de verlas y el present se
    entrega sin esperar la senal (frame a medias). El comentario lo documenta ("the last 256, ~14 a
    frame"); el caso normal esta muy por debajo de 256.
    GPU: transversal (solo RX_VK_ASYNC=1).

[7] BAJO - D3 - record_draw: gpu_read por draw en hot path (opt-in)
    Archivo/funcion/linea: gpu/vk/vk_draw.cpp, record_draw, lineas 13386-13435.
    Causa exacta: con RX_VK_FLASH_RECORD, cada draw hace host->gpu_read de hasta 16*512 bytes de
    UBOs + args indirectos desde el replay thread: bloquea el replay thread en cada draw.
    GPU: transversal. Solo con la env RX_VK_FLASH_RECORD (diagnostico opt-in); impacto limitado.

[8] BAJO - T1 - upload_defer: comentario del presupuesto no coincide con el valor por defecto
    Archivo/funcion/linea: gpu/vk/vk_texture.cpp, upload_defer, lineas 3680-3689.
    Causa exacta: el comentario (3680-3682) describe el presupuesto como si 40 ms fuera el valor
    por defecto ("40: only an area load's burst; at 8 the ground's streamed textures wait a frame"),
    pero el codigo (3689) usa `getenv(...) ? atof(...) : 12.0`: el default real es 12 ms (el
    comentario de 3688 lo confirma). Solo un comentario desfasado (sin bug de comportamiento), pero
    engana a quien ajuste el presupuesto: el texto describe el comportamiento a 40 ms mientras el
    real a 12 ms es mas agresivo (mas ASTC se difiere un frame).
    GPU: transversal. Fix: actualizar el comentario a 12 (o documentar 12/40/8).

[9] INFO - D4 - draw_records: map global sin tope de entradas
    Archivo/funcion/linea: gpu/vk/vk_draw.cpp, linea 13370.
    Causa: std::map<uint64_t, vector<string>> draw_records; se poda a 6 frames (13434) pero solo
    dentro de record_draw. Sin RX_VK_FLASH_RECORD no crece. OK.

[10] INFO - D5 - probe_image: full_barrier antes y despues de cada copia de 16 bytes
    Archivo/funcion/linea: gpu/vk/vk_draw.cpp, probe_image.
    Causa: solo con RX_VK_PROBE (diagnostico). Coste alto pero opt-in.

[11] INFO - R5 - RX_VK_TIMELINE: static std::vector<T> frame sin cota entre presents
    Archivo/funcion/linea: gpu/vk/vk_replay.cpp, job loop, lineas 8251-8277.
    Causa: frame crece con cada submit/present y se limpia solo en un JOB_PRESENT (8277). Con
    submits sin presents durante mucho tiempo (un cargado) crece sin cota. Solo con RX_VK_TIMELINE
    (diagnostico opt-in).

--------------------------------------------------------------------------------
SIN HALLAZGOS (leido al 100%, todo diseno documentado)
--------------------------------------------------------------------------------
vk_memory.cpp (7799): ningun M. Workarounds de driver (RADV 1.3 GB imports retirados -> 15-45 ms/
envio; device lost AMD 53caac5f/ee7764a6), diagnosticos opt-in (RX_VK_CAPTURE, RX_VK_WB_OBSERVE,
RX_VK_MSYNC_PASS, RX_VK_BG_IMPORT, RX_VK_MIRROR_TIGHT), tradeoffs medidos (wb_diff ~20% fps ON por
defecto; mirror_sparse_on medido en RTX 4070 SUPER + 3060 Ti; heat decay /4 cada 16 envios; import
cap 4500 MB en >=12 GB).

vk_texture.cpp (7191): solo T1 (comentario). Presupuesto/presion (90%/97%/count_line/commit
reserve/PressureHold Linux/arbiter mem_account), eviccion (SIEVE NSDI 2024, drawn_over/shifted,
keep_finalized, keep_rendered, unflushable 256 MB, write-back por lotes 64/512 MB o retiring),
texture_released (output_preview borra storage antes de reusar la direccion guest),
texture_read_texels (swizzle GOB Switch 2 por runs de 16 B), texels_fit (overflow check). Todo
documentado con mediciones.

vk_replay.cpp / vk_draw.cpp: ver R1-R5 / D1-D5 arriba.

--------------------------------------------------------------------------------
CONCLUSION
--------------------------------------------------------------------------------
El codigo es de alta calidad: la gran mayoria del comportamiento "raro" es diseno documentado con
mediciones y workarounds de driver especificos. Los problemas reales son pocos y de severidad
baja-media, ninguno especifico de RDNA 4:
  - El unico bug de correctitud (UAF, D1) requiere que vkCreateImageView falle.
  - El unico de severidad media (R1) es un timeout de present de 1 s, solo con RX_VK_ASYNC=1.
  - El resto son estructuras sin cota (acotadas en practica por el juego) y diagnosticos opt-in.
Recomendacion de fix (orden): D1 (UAF) > D2 (carrera) > R4/R2 (cotas) > R3 (anillo) > D3/T1.
