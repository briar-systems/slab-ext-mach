# slab-ext-mach

Mach language support extension for [slab](https://github.com/briar-systems/slab).

Provides:

- **LSP integration** (`lsp.server.mach`): registers `mach lsp` for `.mach` files with `slab`'s built-in `lsp` extension (`lsp_diagnostics`, `lsp_definition`, `lsp_references`, `lsp_hover`, `lsp_symbols`, `lsp_rename_preview`).
- **Workspace context** (`context.section.mach`): injects installed compiler version, project configuration, skill reminder, and LSP availability into the system prompt only inside Mach workspaces (`mach.toml` or `*.mach`).
- **Read-only tools**: `mach_skill`, `mach_info`, `mach_help`, and `mach_check`.
- **Sidebar view and `/mach` command**: live compiler probe, project and dependency summary, LSP configuration, and browsable compiler skills.

## Installation

Add the extension to your `slab.toml` (user config or project config):

```toml
[ext]
mach = "https://github.com/briar-systems/slab-ext-mach"
```

Then review permissions and approve it:

```sh
slab approve
```

`mach` declares `requires = ["lsp"]`, so enabling it automatically enables `slab`'s built-in `lsp` extension unless explicitly disabled.

## Settings

Configure settings under `[setting.mach]` in `slab.toml` or via `slab -s mach.<key>=<value>`:

| Setting | Kind | Default | Description |
|---|---|---|---|
| `compiler` | `text` | `"mach"` | Mach compiler executable name or path |
| `target` | `text` | `""` | Default Mach target (`-t`) |
| `profile` | `text` | `""` | Default Mach profile (`-p`) |
| `artifact` | `text` | `""` | Default Mach artifact (`-a`) |
| `lsp_enabled` | `switch` | `true` | Register `mach lsp` with `slab`'s `lsp` extension |
| `lsp_timeout` | `number` | `15` | LSP request timeout in seconds (`1` to `300`) |
| `inject_context` | `switch` | `true` | Inject Mach workspace metadata and skill index into the system prompt in Mach workspaces |

## Permissions

`extension.toml` requests only:

```toml
[grant]
read = ["."]
run  = ["$compiler"]
```

No `shell`, `write`, `net`, or `setting` grants are requested.

## Tools

All tools are marked `is_read_only = true`:

- `mach_skill`: reads `mach skill` (core guide and topic index when `topic` is omitted, or a specific topic such as `cli`, `std`, `comptime`, `asm`, `ffi`, `secrecy`, `gpu`, or `cli/manifest`).
- `mach_info`: runs `mach --version`, `mach project info .`, `mach dep list .`, and `mach info targets` (`what`: `all`, `version`, `project`, `targets`, or `deps`).
- `mach_help`: runs `mach --help` or `mach help <command>`.
- `mach_check`: runs `mach check .` (with `-t`/`-p`/`-a` overrides or defaults) or `mach check --syntax <path>` for a single file.

## Commands and View

- `/mach` opens the **Mach** sidebar view (`view.mach`).
- `/mach skill [topic]` prints compiler skill documentation as a note.
- `/mach info` prints compiler, project, dependency, and target metadata.
- `/mach check [path]` checks the project or syntax-checks one `.mach` file.
- `/mach deps` lists declared dependencies via `mach dep list .`.

## Roles

- `lsp.server.mach`: handles `describe`, `start`, `write`, `look`, `wait_output`, `close_input`, and `stop` for `ext/lsp`.
- `context.section.mach`: returns `{ heading, text }` in Mach workspaces when `inject_context` is true, or `nil` otherwise.
- `tool.mach_skill`, `tool.mach_info`, `tool.mach_help`, `tool.mach_check`
- `view.mach`, `command.mach`

## Verification

Run the verification script in an isolated temporary workspace:

```sh
./test/verify.sh
```
