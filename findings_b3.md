# Findings: auditoria shader_recompiler backend/ + ir_opt/ + sirit/ (rama play)

Base: HEAD 1eb84e12a (Merge branch 'play' into myfork/github-releases). Solo lectura del codigo final.
Prioridad: AMD RDNA 4 (cubriendo RDNA 3/2/1, NVIDIA, Intel).

## CRITICOS
(ninguno confirmado hasta ahora)

## ALTOS

### A1. OpControlBarrier con MakeAvailable | MakeVisible (SPIR-V invalido)
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_warp.cpp`
- Funciones: lambda `barrier()` en dos helpers de matriz (lineas 755-760 y 1152-1157)
- Causa: `ctx.OpControlBarrier(subgroup_scope, subgroup_scope, AcquireRelease | WorkgroupMemory | MakeAvailable | MakeVisible)`. La especificacion SPIR-V exige que los Memory Semantics de `OpControlBarrier` sean exactamente uno de Acquire, Release o SeqCst, mas opcionalmente bits de alcance de memoria (WorkgroupMemory, CrossScope). `MakeAvailable`/`MakeVisible` no son bits validos para `OpControlBarrier` (son de `OpMemoryBarrier` y atomicos). Validadores estrictos (y algunos drivers) rechazan el modulo; RADV/Mesa lo toleran hoy, pero es un bug latente de validacion.
- Impacto: shaders con warp_shared (wmma16/software matrix helpers) pueden fallar en validacion estricta o en drivers futuros.

### A2. DemoteToHelper: la condicion del branch es `ctx.true_value` (constante)
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_control_flow.cpp`
- Funcion: `EmitDemoteToHelperInvocation` (linea 20)
- Causa: `OpBranchConditional(ctx.true_value, kill_label, impossible_label)` usa la constante `true` como condicion en lugar del valor que la invocacion del helper debe producir; el `OpKill` se toma siempre en el camino demote. Verificado releendo el fichero completo (27 lineas).
- Impacto: el demote a helper invocation no funciona como patron estandar; todo el workgroup se mata en vez de demotar el lane. (Es el fallback de yuzu cuando no hay soporte nativo; registrar como bug de semantica.)

### A3. OpImageSparseRead emite el opcode OpImageSparseTexelsResident (copy-paste)
- Archivo: `gpu/vk/sirit/src/instructions/image.cpp`
- Funcion: `Module::OpImageSparseRead` (lineas 160-166)
- Causa: emite `OpId{spv::Op::OpImageSparseTexelsResident, result_type}` (linea 164) en vez de `OpId{spv::Op::OpImageSparseRead, result_type}`; el bloque anterior (OpImageSparseTexelsResident, lineas 154-158) se copio y el opcode no se cambio. El resto (Reserve, image, coordinate, image_operands, operands) corresponde a OpImageSparseRead.
- Impacto: cuando un shader usa la variante sparse de OpImageRead (EmitImageRead en emit_spirv_image.cpp:868, via el helper Emit cuando existe GetSparseFromOp), se emite OpImageSparseTexelsResident con (image, coordinate, [operands]) en vez de OpImageSparseRead. OpImageSparseTexelsResident espera un solo operando (resident_code) y devuelve bool; los operandos extra desalinean el modulo (word count inconsistente con el opcode) y la lectura de texel sparse devuelve el codigo de residencia en vez del texel. Solo afecta a shaders con texturas sparse (raro en la practica), pero es un bug real en el camino de la funcion.

## MEDIOS
(ninguno confirmado hasta ahora; M1 descartado como falso positivo: compare_index = grupo de 4 palabras, masked_index = componente; los literales del switch son attribute>>2 y coinciden)

## BAJOS

### B1. Typo `render_are_member_index`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_context_get_set.cpp` y `spirv_emit_context.h`
- Causa: nombre de miembro con typo ("render_are" en vez de "render_area"). Solo naming; no afecta comportamiento.

## INFO / ARQUITECTURA

### I1. `write_storage_cas_loop_func` no definido si `support_int8 && support_int16`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/spirv_emit_context.cpp` (linea ~1063, `DefineWriteStorageCasLoopFunction`)
- Causa: si el perfil soporta int8 e int16 nativos, la funcion no se define y `write_storage_cas_loop_func` queda `Id{}`. Los callers (`EmitWriteStorageU8/S8/U16/S16` en `emit_spirv_memory.cpp`, lineas 277-317) la llaman solo por el camino CAS-loop; con int8/int16 nativos ese camino no se toma. Sin bug, pero fragil: un caller futuro que la llame sin comprobar `Sirit::ValidId` emitira `OpFunctionCall` a `Id{}`.

### I2. `guest_lookup` early-return sin emitir nada
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/spirv_emit_context.cpp` (linea 1245-1246)
- Causa: si `!follow_pointers || gp_level < 2`, el lambda `guest_lookup` hace `return;` sin emitir instrucciones; el helper que lo envuelve emite despues `OpReturnValue(ConstantNull)` en el mismo bloque. Verificado: el flujo no queda colgado porque el `return` es del lambda C++, no del bloque SPIR-V. Correcto, registrado como info.

### I3. `Traverse` case `Repeat`: `AddGlobalVariable` dentro del bucle del AST
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas ~214-234)
- Causa: el `safety_counter` se crea con `AddGlobalVariable` (Private, init 0x2000) dentro del case `Repeat`; si un shader tiene varios bucles `Repeat`, se re-declara una variable global por bucle (no se reutiliza). No es bug de correctness (cada bucle tiene su contador), pero es una variable global nueva por bucle.

### I4. `PatchPhiNodes`: `phi_index` asume orden de visita exacto
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas ~601-626)
- Causa: `phi_index` empieza en -1 y avanza con `phi_arg == 0`; el callback asume que los phis se visitan en el mismo orden que `phi_instructions`. Verificado: el orden de `PatchDeferredPhi` es por bloque y por instruccion, asi que coincide. Correcto.

### I5. `RewriteOpcodes`: palabra de opcion en `offset+2`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas ~628-649)
- Causa: lee `code[offset+2]` como la palabra de "opcion" para `OpGroupNonUniformShuffleXor`/`OpGroupNonUniformQuadBroadcast`. Verificado: para ambos ops la palabra de opcion esta en `offset+2` (word count >= 3). Correcto.

### I6. `PatchMeshInstructions`: patron `OpStore(zero,zero)` ambiguo
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas ~654-698)
- Causa: el branch `zero_outputs` busca `OpStore(u32_zero, u32_zero)` para convertirlo en `OpSetMeshOutputsEXT`; `Traverse` case `Unreachable` (linea 245) emite ese mismo patron solo cuando `mesh_zero_outputs_marker` es true (mesh sin outputs). Sin ambiguedad en la practica. Correcto.

### I7. `mesh_attribute_claim`: ticket pool, offset `word << 2`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/spirv_emit_context.cpp` (lineas ~2742-2796)
- Causa: el ticket pool usa `OpAtomicIAdd`/`OpAtomicLoad` con `device` scope; `pool_word` (offset `word << 2`) no pisa la palabra 0 del pool (contador de tickets) porque los slots empiezan en `pool_word(slot+1)`. Verificado correcto.

### I8. `DefineOutputs`: `viewport_mask` como `U32[1]`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/spirv_emit_context.cpp` (lineas ~2942-2945)
- Causa: `viewport_mask` se define con `TypeArray(U32[1], Const(1u))` (array de 1). Verificado: `EmitViewportMask`/store usa el array correctamente. Correcto.

### I9. `mma_layout.h`: flags de workaround AMD (RDNA 1/2/3/4)
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/mma_layout.h`
- Causa: muchos flags de workaround AMD (`frag_nan_guard`, `position_invariant`, `fetch_bounds`, `nan_bits`, `mesh_fallback_strict_fmul`, `global_table_loop`, `mesh_fallback_pages`, `graphics_table_loads`, `mesh_fallback_global_attributes`, `mesh_fallback_shared_warp`, `mma_wmma16`, `mma_software`). Relevantes para la auditoria de RDNA 4; no son bugs, son workarounds documentados.

### I10. `guest_page_fast32.h`: lookup de tabla de paginas de 32 bits
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/guest_page_fast32.h`
- Causa: `fast32_lookup` es constexpr y se emite en `spirv_emit_context.cpp`; 3 ventanas. Correcto.

### I11. `emit_spirv.h`: constantes de layout del push buffer
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.h`
- Causa: `GUEST_PAGES_PUSH_OFFSET`, `MESH_FIRST_PUSH_OFFSET`, `MESH_FALLBACK_*`, `MeshFallbackRecordsBytes()`, `MeshFallbackFit()`, `Wmma16Fits()`. Correcto.

### I12. `EmitSPIRV` orden de emision
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas 701-734)
- Causa: orden — `DefineSoftwareMatrixFunction` (si `mma_software`), `DefineWmma16MatrixFunction`/`DefineWmma16PairFunction` (si `!mma_software && mma_wmma16`), `DefineMain` (o `EmitMeshFallbackVertexBody` si `mesh_fallback_vertex`), `DefineEntryPoint`, `SetupDenormControl`/`SetupSignedNanCapabilities` (si `support_float_controls`), `SetupCapabilities`, `SetupTransformFeedbackCapabilities`, `PatchPhiNodes`, `Assemble`, `RewriteOpcodes`, `PatchMeshInstructions`. Correcto.

### I13. `Traverse` case `Unreachable` (mesh sin fallback)
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas 240-251)
- Causa: en Mesh sin fallback emite `OpStore(u32_zero, u32_zero)` + `mesh_zero_outputs_marker = true` + `OpReturn()` (workaround RADV issue 1000, GS_ALLOC_REQ hang); `PatchMeshInstructions` convierte ese `OpStore(zero,zero)` en `OpSetMeshOutputsEXT`. Correcto.

### I14. `Traverse` case `Repeat`: `disable_shader_loop_safety_checks`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas 214-234)
- Causa: `disable_shader_loop_safety_checks` (Settings) controla el safety counter (0x2000 iteraciones); si `supported_spirv >= 0x00010400` se anade a `ctx.interfaces`. Correcto.

### I15. `SetupCapabilities`: `subgroup_free`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv.cpp` (lineas 487-599)
- Causa: `subgroup_free` = `warp_shared && !warp_shared_check`; `uses_cooperative_matrix && !mma_software` anade CooperativeMatrixKHR + VulkanMemoryModel; `mma_software` anade GroupNonUniform + (Dot2 form) `kMixedFloatDotProductExtension`/`kDotProductFloat16AccFloat32VALVE`. Correcto.

### I16. `mma_software.h`: HMMA.16816.F16 en software
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/mma_software.h`
- Causa: para GPUs sin cooperative matrices (AMD pre-RDNA3, Steam Deck, GTX 10/16, Intel iGPU). 3 formas (Loop de Lichii, Unrolled, Dot2). F16 rounding via integer ops. Correcto.

### I17. `EmitMatrixMulAddF16`: `wmma16_fused`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_warp.cpp` (linea 1420) y `emit_spirv.cpp` `Traverse` (lineas 173-179)
- Causa: si `ctx.wmma16_fused.active`, salta `skip_insts` y llama a `EmitMatrixMulAddF16Fused` para `MatrixMulAddF16`. Verificado: el tipo de retorno U32[2] coincide con el de los helpers. Correcto.

### I18. `FetchInBounds` (fetch_bounds)
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_image.cpp`
- Causa: clamps lod/coords/sample a 0 y devuelve `in_bounds` U1; el `OpSelect` de coords con `ConstantNull` es correcto. Correcto.

### I19. `emit_spirv_mesh.cpp` `Barrier`: `UniformMemory` solo si `mesh_attributes_global`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_mesh.cpp`
- Causa: anade `UniformMemory` solo si `mesh_attributes_global`; verificado consistente con la memoria de las escrituras al pool de records. Correcto.

### I20. `emit_spirv_mesh.cpp` `WriteFallbackLines`: clamp de `index`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_mesh.cpp`
- Causa: clamp de `index` a `ctx.mesh_attribute_words` (one past); verificado correcto.

## PROGRESO DE LECTURA
- [x] backend/ (28 ficheros, 12562 lineas) -> leido 100%
- [x] ir_opt/ (27 ficheros, 9475 lineas) -> leido 100%; sin hallazgos nuevos
- [x] 10 headers raiz de shader_recompiler/ (1552 lineas) -> leido 100%; sin hallazgos (nota menor: comentario EvaluateHandleProgram)
- [x] sirit/ (23 ficheros codigo, 4816 lineas) -> leido 100%; 1 hallazgo (A3: OpImageSparseRead emite opcode equivocado)
