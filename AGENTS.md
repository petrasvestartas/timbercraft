# TimberCraft agent rules

TimberCraft is an open-source timber design and fabrication app, written in
pure Rust. It follows the conventions of the Craft apps (ArtCraft's PhotoCraft,
VectorCraft, …, and FieldCraft / SolidCraft).

## Architecture

- Rust only. No JavaScript, TypeScript, Tauri, Electron or webview shells.
- Desktop app: native egui/eframe on wgpu. Web build: the same Rust compiled
  to WebAssembly.
- The workspace is layered. Lower crates never depend on higher ones:
  - L0 `model` — data types, units
  - L1 `geometry`, `mesh`, `render`
  - L2 `timber` — joinery, elements, fabrication
  - L3 `doc` — document, undo, save/load
  - L4 `io` — file formats
  - L5 `engine` — commands
  - L6 `ui-egui`, `mcp`
  - apps: `timbercraft`, `timbercraft-cli`, `timbercraft-web`
- Nothing below L6 may use egui, eframe, winit or rfd.
- Everything below the apps must build for `wasm32-unknown-unknown`.

## Commands

- Every user-visible action is an engine command with a dotted, lowercase id
  (`<area>.<thing>[.<variant>]`), a label, a params doc and a JSON `run`.
- The UI, CLI, scripts and MCP all call the same commands by id.
- Programmatic calls never open dialogs.
- Only pure view state (zoom, camera, panels) lives in the UI shell.

## Never crash (highest priority)

- No `unwrap`, `expect`, `panic!`, `unreachable!`, `todo!`, `unimplemented!`
  or `unsafe` in non-test code.
- Errors are `Result` values. Unfinished features return a
  "not supported yet" error.
- Treat file, parameter and arithmetic inputs as hostile: bounds-check, check
  for finite numbers, cap sizes and loop counts.
- Every iterative algorithm has an iteration cap and reports early stops.
- Every crash fix comes with a regression test.

## UI and design

- The UI is thin and data-driven. UI state is serde data, so the CLI and MCP
  can read and drive it.
- Colours, radii and spacing come from theme tokens, never hard-coded values.
- Verify UI changes visually with an offscreen snapshot or screenshot.

## Numerics

- Same input gives bit-identical CPU results on every platform.
- Store SI units internally; convert only at the boundaries.
  Geometry is in millimetres, Z is up.
- Use robust predicates for geometric decisions.

## Naming

- User-facing text: "TimberCraft" (PascalCase).
- Crates, binaries, files and ids are lowercase: `timbercraft-*`,
  `.timbercraft` files, `TIMBERCRAFT_*` environment variables.

## Licensing

- Clean-room: implement from public papers, textbooks and specs. Never copy
  code from other CAD/CAE products, and never read GPL/LGPL/AGPL code.
- Dependencies and assets must be permissively licensed. Each asset gets a row
  in `ATTRIBUTION.md`.
- Every constant traces to theory or a cited source.

## Testing and workflow

- Every change includes tests. Verify against theory and benchmarks, not other
  software.
- Before finishing: `cargo fmt`, `cargo clippy -- -D warnings`, tests, and the
  wasm build.
- Every commit builds and passes its tests.
- Never commit `target/`. Never force-push `main`.
