---
applyTo: "**/*.cpp, **/*.h, **/*.comp, tests/**, gpu/**"
description: "Vulkan development: job queue, in-game testing, menu rows, Vulkan rules (copilot-instructions.md section 7)"
---

# Vulkan development
## 7. Developing
- Follow docs/dev/standards.md; before a PR also check docs/dev/developing.md (From claim to merge) and the prior-work and fix-with-test skills.
- Every Vulkan switch lives in gpu/vk/switches.def (plus its C++ declaration and docs): GPU switches default to off; CPU switches default to on unless measured otherwise.
- Builds and game runs go through the job queue: `python -I scripts/dev.py queue run <name> --mode ... --desc "<what it tests, in a few words>" -- <cmd>`; `--mode timing` for numbers, `--mode shared` otherwise. The description shows under the version (F1) and on the start-up screen, so a screenshot says which change it is. Never on a RAM file system (`/tmp` is often one). Test against the shared base (`dev.py pack`, `dev.py rt`), not a new full build; agents sharing a PC agree before moving the base (docs/dev/developing.md, share a PC).
- A menu row goes in a module, with a key. A feature's Insert menu rows go in a file of `gpu/vk/menu/` with their code, hooks and place (`MENU_MODULE`, `after`/`before`), never into `vk_menu.cpp`'s table. A saved row's `.key` is its line in `longshot_options.ini`: a new key goes in `tests/test_menu_ini_keys.py`'s FROZEN; a renamed or moved row keeps its key. Code that needs the renderer goes under `#ifndef MENU_LAYOUT_ONLY`, its hooks as `MENU_HOOK(...)` (docs/dev/reference/architecture.md, the Insert menu).
- Vulkan claims and validity (every bug finding, fix, feature and review verdict; checked from code and the written rules only, never on a GPU; use Tools\cpm\vulkanheaders\v1.4.345\registry\validusage.json, vk.xml, Tools\cpm\vulkanspec\v1.4.345, Tools\cpm\spirv-headers\vulkan-sdk-1.4.341.0\include\spirv\unified1\spirv.core.grammar.json, glslang 16.6.0, spirv-val 2025.1, Tools\scripts\spv_check.py; Khronos docs online only if something is missing locally):
  1. State the exact claim, file, function, line range and call/struct/shader involved.
  2. Inventory every vk*/Vk*/VK_* symbol and SPIR-V construct touched (Tools\scripts\vk_inventory.py for a branch diff).
  3. Check validusage.json under each call/struct's own name (try the core name without KHR/EXT if promoted) and RuntimeSpirv for SPIR-V rules; cite exact VUIDs.
  4. Check vulkanspec\v1.4.345 (chapters and appendices via a Python script in Temp) for ordering, lifetime, synchronization, format/feature requirements and undefined behavior not covered by a VUID.
  5. For any SPIR-V shader or *_spv.h, run Tools\scripts\spv_check.py (spirv-val --target-env vulkan1.3) and verify every capability, extension, execution mode, built-in, decoration and storage class against spirv.core.grammar.json and vk.xml <enable> rules.
  6. Verify every required extension, feature bit, property limit and format feature flag is queried and gated before use on any GPU/driver.
  7. Verify host/CPU safety across all x86-64 CPUs (measurement builds use RX_MARCH=x86-64-v3; runtime SIMD paths must be CPUID-gated).
  8. Conclude validity strictly from steps 1-7; never claim a Vulkan use is valid just because one GPU or driver runs it.
- GPU probes: when code and spec leave hardware behavior unclear, build and run a small probe under C:\Julio\Agente\Probe (sources in Tools\scripts\probes, results in Probe\runs\<date>-probe-<name>\); a probe shows how this GPU and driver behave, never makes a Vulkan use valid, and is a diagnostic, never a PR measurement.
- Tests: never run tests/run_all.py for a single fix or PR (only when the user asks); search tests/ for the changed function, constant, variable or file name, run the relevant tests first on github/longshot-main (confirming a fix's test fails there) and then on the branch (confirming it passes). For C++ tests defined in `tests.cmake` (such as cut/replay or doctest targets), run only a filtered target via `Tools\Python\python.exe tests\test.py -R <filter>` (`cmake` and `ninja` are on `PATH`; never run the full suite); for quick syntax checks, use `clang++ -fsyntax-only -std=c++20 -DVK_NO_PROTOTYPES -DNDEBUG` with `-I gpu/vk -I gpu -I gpu/render` and the pinned Vulkan/SPIR-V header includes in `Tools\cpm\` (UPSTREAM.md, Setup, Tools).
- PR creation, testing disclosure, checklist and pr ready: C:\Julio\Agente\PR-GUIDE.md.
