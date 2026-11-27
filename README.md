# TimberCraft

Open-source timber design and fabrication software, written in Rust.

Work in progress.

## Plan

TimberCraft replaces `wood_research` as the home of the timber work.

### Layout

```
timbercraft/
  wood/      submodule: C++ timber joinery kernel (port to Rust later)
  laika/     submodule: geometry kernel and viewer, pinned, never edited here
  crates/    the app: commands, UI, the wood viewer
```

### Rules

- **Laika stays untouched.** TimberCraft uses Laika as a pinned dependency. Changes to Laika are
  made in the Laika repo; TimberCraft only moves its submodule pointer forward.
- **Timber logic lives here,** not in Laika: joints, elements, fabrication.
- **Craft app conventions** apply, see [AGENTS.md](AGENTS.md).

### Steps

1. [ ] Point `wood`'s CMake at `laika_cpp` instead of `session_cpp`.
2. [ ] Add `wood` and `laika` as submodules.
3. [ ] Build the wood viewer on top of the Laika viewer.
4. [ ] Bring over `wood_nano` (Python bindings) and `compas_tf` only if still used.
5. [ ] Archive `wood_research` as read-only once wood and its viewer work here.
6. [ ] Port the parts of `wood` that TimberCraft needs to Rust.

## License

MIT
