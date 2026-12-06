# Findings: auditoria shader_recompiler backend/ + ir_opt/ + sirit/ (rama play)

Base: HEAD 1eb84e12a (Merge branch 'play' into myfork/github-releases). Solo lectura del codigo final.
Prioridad: AMD RDNA 4 (cubriendo RDNA 3/2/1, NVIDIA, Intel).

## CRITICOS
(ninguno confirmado hasta ahora)

## ALTOS

## MEDIOS
(ninguno confirmado hasta ahora; M1 descartado como falso positivo: compare_index = grupo de 4 palabras, masked_index = componente; los literales del switch son attribute>>2 y coinciden)

## BAJOS

### B1. Typo `render_are_member_index`
- Archivo: `gpu/vk/eden/shader_recompiler/backend/spirv/emit_spirv_context_get_set.cpp` y `spirv_emit_context.h`
- Causa: nombre de miembro con typo ("render_are" en vez de "render_area"). Solo naming; no afecta comportamiento.
