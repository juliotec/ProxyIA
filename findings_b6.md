# Hallazgos auditoria frontend (ir/, maxwell/, ampere/) sobre play
# Ordenado por severidad al final. RDNA4 prioridad.

## ir/
- [Bajo] basic_block.h | Block | ssa_reg_values: std::array<Value, NUM_REGS> embebido por bloque (piso de memoria por bloque, ~NUM_REGS*16B). Impacto CPU: cache/alloc en programas con muchos bloques.
- [Bajo] basic_block.cpp | DumpBlock | reconstruye std::map<const Inst*, size_t> en cada llamada (solo debug; coste O(n log n) por bloque).
- [Bajo] breadth_first_search.h | first_visit | la raiz value.InstRecursive() se encola pero no se marca visitada; small_vector visited crece tras poblar el set (menor).
- [Bajo] microinstruction.cpp | Inst::UndoUse (~426-459) | asigna AssociatedInsts (heap) en el camino de remocion; cada UndoUse de un arg no-Inst puede hacer heap alloc (coste en passes de optimizacion).
- [Bajo] microinstruction.cpp | Inst::ClearArgs (~349-368) | std::memset de args: intencional (comentario MSVC); sin accion.
- [Bajo] value.h | Value::IsImmediate (~292-301) | recorre cadenas Identity en cada llamada; hot path en emision (coste proporcional a la longitud de la cadena).
- [Bajo] reg.h | NUM_REGS=512 (linea 274) | extension longshot: regs 256-510 (REGMAP_nx2) duplican el array ssa_reg_values por bloque vs 256 upstream (memoria/cache por bloque).
- [Bajo] reg.h | enum Reg | 256 entradas R0-R254/RZ listadas a mano; sin bug, solo observacion de mantenimiento.
- [Bajo] opcodes.h | Detail::CalculateNumArgsOf (63-66) | std::ranges::find sobre array<Type,5> en tiempo de compilacion (constexpr); sin coste en runtime (NUM_ARGS precalculado).
- [Bajo] opcodes.inc | tabla de datos (601 lineas) | sin logica; opcodes longshot a final: MatrixMulAddF16, QuadBroadcast, QuadSwap, FSwizzleAdd, DPdx/DyFine/Coarse (594-601).
## maxwell/ (top-level)
- [Medio] decode.cpp | Decode (43-51) | escaneo lineal de ~286 instrucciones por insn (if en cascada); coste O(instrucciones * opcodes) en CPU durante la traduccion. Sin tabla/branchless: cuello de botella CPU en shaders grandes (RDNA4: no afecta GPU, si compile time).
- [LOW] control_flow.cpp Split (42-70): copies Block field-by-field (begin, end, end_class, cond, branch_true, branch_false, function_call, return_block, branch_reg, branch_offset) then moves indirect_branches/stack; if a field is added to Block (control_flow.h 78-89) and not to Split, the split block silently carries the source's stale value. Maintenance fragility, no current misbehavior.
- [LOW] control_flow.cpp AnalyzeInst default case (350-359): any non-branch instruction with a non-true/false predicate is treated as a conditional branch (AnalyzeCondInst). Predicated side-effect instructions (e.g. predicated stores) become branch points, inflating the CFG; matches NVN2 driver behavior so likely intended, but unverified intent.
- [LOW] control_flow.cpp AddLabel (531-570): virtual-node lookup compares it->begin.Virtual() == prev->begin, assuming the virtual node directly precedes the real one; O(1) but fragile if the virtual/real pairing invariant ever changes.
- [LOW] control_flow.cpp AnalyzeBRX (432-482): reads the whole cbuf table per BRX (TrackIndirectBranchTable re-reads entries); repeated BRX to the same table re-read the same words. Compile-time only; OoT foliage programs are the main case.
- [LOW] control_flow.cpp Stack::Remove (164-171): copies the prefix into a new Stack (heap alloc per pop). Cost in loop-heavy programs; compile-time only.
- [LOW] control_flow.cpp CFG ctor (190-219): processes labels in a while-loop over a growing vector while functions (small_vector<Function,1>) may reallocate; the function reference is re-resolved per iteration (comment at 251-252 acknowledges). Correct but O(labels*functions) pointer churn.
- [LOW] translate_program.cpp AddNVNStorageBuffers (183-185): when descs.size() >= Info::MAX_SSBOS the loop breaks and the remaining NVN slots are left out; the comment says "the slots left out read 0". A program that stores through a dropped slot would write to nothing (silent data loss) instead of failing loudly.
- [LOW] translate_program.cpp LowerViewportMask (354-379): FindFreeRegister scans every instruction of every block (O(n)) for GetRegister/SetRegister; called once per geometry passthrough lowering, compile-time only.
- [LOW] structured_control_flow.cpp DemoteCombinationPass (891-996): last_iterator_offset bookkeeping (934, 945) keeps the If search starting after the previous If node; if a demote block's If node were ever not found (asl_it == asl.end()) the function returns without processing the remaining demote_blocks, silently skipping the combination. The comment at 938-941 documents the "no conditional branch" case, but a genuinely missing If node (structural drift) would hit the same silent return.
- [LOW] structured_control_flow.cpp MergeBlock (881-889): inserts a Code statement backed by the static dummy_flow_block into the parent tree while Visit is iterating that tree; intrusive-list insertion keeps the iterator valid so this is correct, but the dummy Flow::Block (member at 1004) is a default-constructed Block shared across all merge points - any future code that writes through a merge Code statement's block pointer would corrupt every other merge block.

## maxwell/translate/impl (Part B: integer_add_three_input..output_geometry.cpp)
- [Bajo] move_register.cpp | MOV (20-23) | cuando la mascara de MOV no es 0xf ni 0x1 (movs parciales de 8/16 bits), se emite LOG_WARNING (STUBBED) Masked Mov y NO se escribe el destino: el registro destino conserva su valor anterior. En RDNA4 (y demas) un MOV parcial real perderia el dato; hoy es un gap de fidelidad (bajo) porque los shaders NVN usan casi siempre mascara completa.
- [Bajo] move_special_register.cpp | Read default (163-165) | cualquier SR no mapeado (SR_CLOCK, SR_PM0..7, SR_ORDERING_TICKET, SR12..SR95, SR_HWTASKID, SR_CIRCULARQUEUE*) cae al default: LOG_CRITICAL + Imm32(0). Es el comportamiento esperado (el hardware devuelve 0), pero LOG_CRITICAL en caliente puede inundar el log si un shader usa p. ej. SR_CLOCK. Sin bug funcional.
- [Bajo] logic_operation_three_input.cpp | ApplyLUT (13-597) | switch de 256 casos (codigo generado por logic_operation_three_input_lut3.py, brute-force AND/OR/XOR/NOT por tabla de verdad). Correcto y optimo por caso; coste de compilacion solo. Sin bug.

## maxwell/translate/impl (gap a-h: atomic_operations_global_memory..half_floating_point_set_predicate, 38 ficheros)
- [Medio] floating_point_conversion_integer.cpp | UnpackCbuf (95-115) | F2I_cbuf con fuente F64: lee SOLO la palabra alta del cbuf (byte_offset = offset*4 + 4, linea 111) y empaqueta {0, cbuf_data} (linea 113): la palabra baja de los 64 bits se hardcodea a 0. Contrasta con GetDoubleCbuf (impl.cpp 152-166) que lee ambas palabras (CbufLowerBits + alta). Un F64 de cbuf con parte fraccionaria o |x| < 2^32 (p. ej. 0.5 = 0x3FE0000000000000) se convierte a F2I como 0.0: resultado de conversion entero erroneo. Severidad Medio: F64 en cbuf es raro en NVN, pero es un bug de correccion real (RDNA4: solo afecta shaders que lo usen; GPU no lo detecta, el error es en el dato).
- [Bajo] floating_point_conversion_floating_point.cpp | F2F (108-113) | destino F16: empaqueta {input, FPConvert(16, 0.0f)} - la mitad alta del registro destino se hardcodea a 0.0f. Es la semantica esperada de F2F (una sola mitad), pero si un shader NVN escribiera despues en la otra mitad asumiendo que conserva su valor anterior, la perderia; sin evidencia de uso. Sin bug funcional hoy.
- [Bajo] floating_point_conversion_floating_point.cpp | F2F_imm (192-199) | fuente F16 inmediata: si el bit neg (56) esta puesto, lanza NotImplementedException('Neg bit on F16') en vez de negar el half. Gap de fidelidad: un F2F_imm F16 con neg cae a exception (shader no transcrito) en vez de traducirse.
- [Bajo] floating_point_conversion_integer.cpp | TranslateF2I (149-183) | delta longshot: clamp especial para F32->I32 signed (Fritchii eba45b151 / Lichii#1051): el bound superior se emite como 0x1.fffffep30f (< 2^31) y despues del OpConvertFToS se hace Select(FPGreaterThanEqual(op_a, 2^31), INT32_MAX, result). Correcto: evita el OpConvertFToS fuera de rango (UB en SPIR-V). Nota: op_a (linea 181) es el valor ABS/NEG ya aplicado, no el redondeado - coherente con el bound.
- [Bajo] floating_point_conversion_integer.cpp | TranslateF2I (185-205) | NaN: para src F64 -> dest I32/I64 se fuerza 0x8000... (lineas 190-196); para signed con bitsize != 64 se fuerza 0 (linea 201). El caso I16 signed no fuerza nada especial (cae a 0 por bitsize!=64, correcto). Coherente con NVN; sin bug.
- [Bajo] floating_point_multi_function.cpp | MUFU (24-67) | Rcp64H/Rsq64H lanzan NotImplementedException (esperado, F64); sat se aplica despues de la op (correcto). Sin bug.
- [Bajo] floating_point_range_reduction.cpp | RRO (15-26) | los bits SINCOS/EX2 (modo) se ignoran: passthrough con abs/neg. Coincide con la intencion upstream (RRO es una op de precision; el modo solo cambia en hardware). Sin hallazgo.
- [Bajo] double_add.cpp / double_fused_multiply_add.cpp / double_multiply.cpp / double_min_max.cpp | * | todas las variantes con CC lanzan NotImplementedException; DADD/DMUL/DFMA/DMNMX sin CC se traducen con F64. Coherente.
- [Bajo] double_compare_and_set.cpp | DSET (11-57) | gestiona los flags CC (is_zero, ResetSFlag/SetSFlag, dest_pred_a/b) de forma completa, a diferencia de FSETP que solo gestiona pred. Coherente con NVN (DSETP CC existe en hardware). Sin bug.
- [Bajo] atomic_operations_global_memory.cpp | AtomOpNotApplicable (115-131) | INC/DEC para U32/S32/U64 y ADD/INC/DEC para S64 son no-op: se emite solo LoadGlobal (linea 184-186) y el destino recibe el valor leido. Es la semantica documentada del hardware (comentarios lineas 111-114); SAFEADD queda como TODO (linea 116) - un ATOM SAFEADD no lanzaria y caeria a ApplyAtomOp -> throw 'Integer Atom Operation' (linea 57): gap (shader no transcrito) en vez de no-op.
- [Bajo] atomic_operations_global_memory.cpp | ApplyFpAtomOp (61-84) | F32 usa FmzMode::FTZ (linea 71) y F16x2 usa DontCare (linea 66): coherente con NVN (F32 atom FTZ). Sin bug.
- [Bajo] atomic_operations_global_memory.cpp | ATOM_cas (204-219) | delta longshot: ATOM.E.CAS 32 bits (comparador en Rb, valor en Rb+1; RZ -> 0). size != 0 lanza. Correcto y consistente con GlobalAtomicCompareExchange.
- [Bajo] atomic_operations_global_memory.cpp | RED (221-230) | dest_reg = RZ y write_dest = true: StoreResult con dest RZ (linea 187-188) escribe en el registro nulo (no-op en IR, SetReg RZ). Coherente (RED no escribe destino); el StoreResult sobrante es inofensivo.
- [Bajo] branch_indirect.cpp | BRX/JMX (27-34) | solo Check(): cbuf_mode y lmt lanzan; la rama en si es no-op (el control flow lo resuelve control_flow.cpp). Sin bug.
- [Bajo] half_floating_point_add.cpp | HADD2_imm (94-108) | el inmediato se reconstruye como u32 con low en bits [6:0] (9 bits), neg_low en bit 15, high en bits [22:13], neg_high en bit 31 (linea 104-106): empaquetado half2x16 correcto. Sin bug.
- [Bajo] half_floating_point_helper.cpp | MergeResult (43-59) | MRG_H0/MRG_H1 lee el registro destino ANTES de escribir (linea 52-55): correcto (merge con el valor previo). F32: convierte lhs a F32 (linea 49). Sin bug.
- [Bajo] half_floating_point_fused_multiply_add.cpp | HFMA2 (27-60) | promotion: convierte b/c a F32 si son F16 (lineas 27-33); FMZ solo si !sat (linea 49); sat despues. Coherente con FFMA. Sin bug.
- [Bajo] half_floating_point_multiply.cpp | HMUL2 (30-60) | FMZ solo si !sat; sat despues. Coherente. Sin bug.
- [Bajo] exit_program.cpp | EXIT (38-46) | solo Fragment hace algo (SetFragDepth si omap.depth != 0, linea 32-34); demas stages no-op. Coherente. Sin bug.
- [Bajo] find_leading_one.cpp | FLO (10-33) | FindSMsb/FindUMsb segun is_signed (26); reg/cbuf/imm. Sin bug.
- [Bajo] floating_point_add.cpp | FADD (11-34) | sat despues de FPAdd; cc/ftz/rounding pasados. Sin bug.
- [Bajo] floating_point_compare_and_set.cpp | FSET (11-63) | bf=0 -> 0xFFFFFFFF, bf=1 -> 0x3f800000 (1.0f) (44-48); CC: SetZFlag(is_zero) y si bf != 0 SetSFlag (51-55). Coherente con NVN. Sin bug.
- [Bajo] floating_point_fused_multiply_add.cpp | FFMA (11-44) | FMZ solo si !sat; sat despues. Coherente. Sin bug.
- [Bajo] floating_point_min_max.cpp | FMNMX (10-46) | neg_pred intercambia min/max (41-43) y Select(pred, min, max) (45): coherente. Sin bug.
- [Bajo] floating_point_multiply.cpp | FMUL (46-84) | scale != None exige FMZ+RN (si no, throw, 59-61); FMZ solo si !sat. Coherente. Sin bug.
- [Bajo] floating_point_set_predicate.cpp | FSETP (11-44) | dos pred de destino (a y b) con bop; coherente. Sin bug.
- [Bajo] floating_point_swizzled_add.cpp | FSWZADD (10-41) | FSwizzleAdd (op longshot); CC lanza despues de escribir el destino (38-40) - el throw deja el IR a medio construir pero la traduccion falla igualmente (no se emite). Sin bug funcional (orden estetico).
- [Bajo] double_add.cpp | DADD (12-40) | F64 passthrough con abs/neg; sin bug.
- [Bajo] double_fused_multiply_add.cpp | DFMA (12-39) | F64 passthrough. Sin bug.
- [Bajo] double_min_max.cpp | DMNMX (10-40) | F64 passthrough; neg_pred intercambia min/max (36). Sin bug.
- [Bajo] double_set_predicate.cpp | DSETP (11-38) | F64 passthrough con bop y dos pred. Sin bug.
- [Bajo] atomic_operations_shared_memory.cpp | ATOMS (83-107) | passthrough a SharedAtomic*; size 64 solo permite EXCH (94-96, si no, throw); AtomsOffset (54-68) usa offset absoluto si addr_reg == RZ (<<2, bytes). Sin bug.
- [Bajo] attribute_memory_to_physical.cpp | AL2P (17-31) | solo B32 (bitsize B64/B96/B128 lanzan, 25-27); resulta IAdd(index, offset). Sin bug.
- [Bajo] barrier_operations.cpp | MEMBAR (22-37) | delta longshot: bit 20 (que Maxwell deja a 0, solo lo pone el lowering de Ampere) -> SubgroupBarrier (28-31); CTA -> WorkgroupMemoryBarrier, resto -> DeviceMemoryBarrier. BAR (43-98): solo modo Sync con inmedias 0 y pred PT (82-96, si no, throw); DEPBAR (39-41) no-op. Sin bug.
- [Bajo] bitfield_extract.cpp | BFE (10-58) | edge cases: count==0 -> 0 (48), offset+count>=32 y offset>=32 replican el bit de signo (37-46); CC setea Z/S y resetea C/O (52-57). Sin bug.
- [Bajo] bitfield_insert.cpp | BFI (10-43) | BitFieldInsert con safe_count (31); sin bug.
- [Bajo] common_encoding.h | (1-56) | uniones de encoding compartidas; sin logica. Sin bug.
- [Bajo] common_funcs.cpp | (1-152) | helpers compartidos (FloatingPointCompare, PredicateCombine, etc.); sin bug.
- [Bajo] common_funcs.h | (1-26) | declaraciones; sin bug.
- [Bajo] condition_code_set.cpp | CSET (11-43) / CSETP (45-65) | setea flags CC a partir de comparacion; sin bug.
- [Bajo] half_floating_point_set.cpp | HSET2 (9-67) | bf/ftz/neg_b; imm reconstruye half2x16 (110-111); sin bug.
- [Bajo] half_floating_point_set_predicate.cpp | HSETP2 (9-69) | dos pred de destino con bop; sin bug.
- [Bajo] half_floating_point_helper.h | (1-39) | declaraciones; sin bug.


## maxwell/translate/impl (Part C: pixel_load..warp_shuffle, 23 ficheros)

### Hallazgos
- [Bajo] texture_load.cpp | Impl (114,116,138) | offset (114) y multisample (116) se declaran por defecto y solo se asignan si aoffi/multisample bit=1 (127-132); se pasan SIEMPRE a ImageFetch (138). Cuando el bit esta a 0 el arg queda default-constructed (Value/U32 vacio). BENIGNO: el backend lo tolera (AddOffsetToCoordinates early-return en !ValidId(offset), linea 459; ms chequeado con Sirit::ValidId(ms), linea 783). Riesgo latente: depende de que el backend acepte args vacios; si un pass de IR o el backend empieza a asertar no-vacio, rompe. Mismo patron que upstream.
- [Bajo] texture_mipmap_level.cpp | Impl (98-108) | TMML: element^1 (103) intercambia R<->G del resultado de ImageQueryLod (el ISA devuelve (lod, mip) pero el hardware espera (mip, lod) en R/G); scaled*256 (104) convierte a fixed 8.8; element==0 usa ConvertFToS, el resto ConvertFToU (105-106); BitwiseAnd 0xffff (107) trunca a 16 bits. Logica correcta pero opaca: el ^1 y el S-vs-U por elemento son faciles de romper en refactor. Sin bug.
- [Bajo] warp_shuffle.cpp | Shuffle (51-64) | camino optimizado longshot: solo en Fragment + mask==QUAD_MASK + index imm. IDX index<=3 -> QuadBroadcast; BFLY 1<=index<=3 -> QuadSwap(index-1). El resto cae a ShuffleOperation (ShuffleIndex/Up/Down/BFLY). Pred de destino: SetPred(Imm1(true)) en el camino quad (56,61) vs SetPred(GetInBoundsFromOp(result)) en el general (67). Nota: el camino quad fija pred=true SIEMPRE, aunque el shuffle general puede quedar out-of-bounds; para quad (lanes 0-3 dentro del mismo quad) siempre esta en bounds, asi que correcto.
- [Bajo] warp_shuffle.cpp | Shuffle (66) | el valor se lee con v.X(shfl.src_reg) (U32, aplica MapReg/REGMAP_nx2). Correcto: shuffle opera sobre enteros.
- [Bajo] vote.cpp | Vote (39-41) | VOTE: SetPred(pred_b, VoteOp) Y X(dest_reg, SubgroupBallot) en la misma instruccion (doble salida). VOTE_vtg (49-51) esta STUBBED (solo LOG_WARNING).
- [Bajo] video_minimum_maximum.cpp | VMNMX (53-58) | CC y SAT no implementados (throw). op_1_signed depende solo de src_b_signed (78); ApplyVideoMinMaxop MIN/MAX sobre (lhs, src_c) con dest_sign. MRG_16H/16L/8B0/8B2/ACC no implementados (throw en ApplyVideoMinMaxOp).
- [Bajo] video_multiply_add.cpp | VMAD (29-43) | CC, SAT, SCALE, PO (src_a_neg&&src_c_neg) y NEG (src_a_neg||src_c_neg) no implementados (throw). Resultado IAdd(IMul(op_a,op_b), src_c) (60).
- [Bajo] video_set_predicate.cpp | VSETP (47-89) | dos pred de destino (a y b) con bop; compare_signed depende solo de src_b_signed (81). Sin bug.
- [Bajo] video_helper.cpp | ExtractVideoOperandValue (9-22) | Byte/Unknown -> 8 bits, Short -> 16, Word -> valor completo. GetVideoSourceWidth (24-27): immediate siempre 16 bits. Sin bug.
- [Bajo] texture_query.cpp | Query (18-31) | solo Mode::Dimension implementado (ImageQueryDimension); TextureType y SamplePos throw. needs_num_mips = bit3 de mask (21).
- [Bajo] texture_fetch.cpp | (236 lineas) | TEX: muestreo con LOD implicit/explicit, depth, array. Sin bug nuevo (revisa encodings 0-13).
- [Bajo] texture_fetch_swizzled.cpp | Sample (68-156) | TEXS: encodings 0-13 (1D/2D/3D/CUBE .LZ/.LL/.DC, ARRAY_2D). Store32/Store16 con swizzle RG_LUT/RGBA_LUT (158-251). F16 empaqueta con PackHalf2x16. Sin bug.
- [Bajo] texture_gather.cpp | Impl (119-184) | TLD4/TLD4_b: gather con AOFFI/PTP offsets, dref, sparse_pred. MakeOffsetPTP (106-117) lee 2 regs de 4x6 bits. Sin bug.
- [Bajo] texture_gather_swizzled.cpp | Sample (49-81) | TLD4S: gather swizzled 2D, aoffi opcional, dref opcional. Store32/Store16 (100-119) siempre 4 componentes (sin mask, a diferencia de TLD4). Sin bug.
- [Bajo] texture_gradient.cpp | Impl (53-169) | TXD/TXD_b: ImageGradient con num_derivatives 1 o 2, aoffi, sparse_pred. has_lod_clamp throw (69-71). Sin bug (LC no implementado).
- [Bajo] surface_load_store.cpp | (280 lineas) | STS/LDS: superficie shared. Sin bug nuevo.
- [Bajo] surface_atomic_operations.cpp | (215 lineas) | atomics sobre shared. Sin bug nuevo.
- [Bajo] pixel_load.cpp | (45 lineas) | LOP/loads de pixel. Sin bug.
- [Bajo] predicate_set_predicate.cpp | (37 lineas) | PLOP/set pred. Sin bug.
- [Bajo] predicate_set_register.cpp | (52 lineas) | set pred a register. Sin bug.
- [Bajo] register_map_nx2.cpp | (36 lineas) | ApplyRegisterMap/MapReg para REGMAP_nx2 (regs 256-510). Sin bug.
- [Bajo] select_source_with_predicate.cpp | (43 lineas) | select con pred. Sin bug.

## ampere/ (4 ficheros, leidos al 100%)
- [Bajo] lower_to_maxwell.h | LowerToMaxwell (3603-3611) | extended_renaming y native_matrix_multiply son thread_local globales: dependencia de estado global entre pasadas; re-entrada no esperable (un lowering a la vez por thread). Sin bug en el camino normal (siempre se restaura false).
- [Bajo] lower_to_maxwell.h | RegisterMapPrefix (51-60) / RenameableFields (66-96) / FieldSpan (101-120) | word 0xefe0 con hasta 2 runs; campos GPR renombrables por opcode. Sin bug (nruns impar manejado por min(2, nruns-i)).
- [Bajo] lower_to_maxwell.h | LowerToMaxwellRules (3613-3633) | bucle de re-lowering con high_uniforms actualizado; survey passthrough (longshot) evita used_reserved de una pasada survey. Sin bug.
- [Bajo] lower_to_maxwell.h | uniform_register_of (328-335) | UR0-21->R216-237, UR22-27->R218-223, UR63->R255, UR28+->high_uniform_base; high_uniform_registers = (reg-26)&~1. Sin bug.
- [Bajo] lower_to_maxwell.h | BUCLE RET prior (3430) / BUCLE CALL back (3362) / mergé used_reserved r<255 / program_capture raw (17) / program_override header[4] (46) / program_address_map offset (22) | 7 puntos candidatos verificados BENIGNOS (sin underflow, sin aliasing, validaciones correctas).
- [Bajo] program_address_map.h (35 lineas) | NativeAddressMapMagic/MaximumNativeInstructions/HasNativeAddressMap/AppendNativeAddressMap/NativeProgramAddress | offsets 0x50+index*8+((index+1)/3)*8 (cada 3 offsets comparten un word de 8 bytes). Sin bug.
- [Bajo] program_capture.h (55 lineas) | ProgramCaptureState::Observe | opcodes 0x944/0x947/0x945 con relative target; noinc_call bit 86; Complete en self-branch/EXIT/RET. Sin bug.
- [Bajo] program_override.h (85 lineas) | NativeProgramKey (FNV-1a 64)/EncodeProgramOverride/ProgramOverrideSourceSize/DecodeProgramOverride | header 6 u32; valida v1/v2, tamanos <=1 MiB, texture buffer <18 o ~0U; offsets monotonos. Sin bug.