# zunk-ext-mach

Mach language support extension for [zunk](https://github.com/briar-systems/zunk).

Provides:

- **Language server**: `mach lsp` for `.mach` files, through zunk's `lsp` tools (`lsp_diagnostics`, `lsp_definition` and so on). It works in every project that has Mach somewhere, on the project a file is in.
- **Project check**: zunk offers `mach check .` as a value for `check.command`. It never runs unless you choose it.

In a workspace with Mach in it (`mach.toml` or `*.mach`), and only there, since tools take room in every request to the model:

- **Tools** that only read: `mach_skill`, `mach_info`, `mach_help` and `mach_check`.
- **A section of the system prompt** with the compiler version, the project configuration and a reminder of the skills.
- **A sidebar view** with the compiler, the project and its dependencies, and the skills.

The first Mach file you add counts from the next request to the model on, without a restart. In a project without Mach that takes long to look through, one that zunk did not write itself can take a little longer to be found.

This needs zunk 0.2.0 or newer. An older one offers the tools in every project.

## Installation

```sh
zunk install https://github.com/briar-systems/zunk-ext-mach
```

zunk shows the permissions and asks. The extension requires zunk's built-in `lsp` extension, which is enabled with it. Before the server starts in a project, zunk asks once more.

## Settings

To disable the server or to change how it is started, set `[setting.lsp.servers.mach]`, as with any other language.


Configure settings under `[setting.mach]` in `zunk.toml` or via `zunk -s mach.<key>=<value>`:

| Setting | Kind | Default | Description |
|---|---|---|---|
| `compiler` | `text` | `"mach"` | Mach compiler executable name or path |
| `target` | `text` | `""` | Default Mach target (`-t`) |
| `profile` | `text` | `""` | Default Mach profile (`-p`) |
| `artifact` | `text` | `""` | Default Mach artifact (`-a`) |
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

- `language.mach`, `lsp.server.mach`: from `zunk.language`
- `context.section.mach`: returns `{ heading, text }` in Mach workspaces when `inject_context` is true, or `nil` otherwise.
- `tool.mach_skill`, `tool.mach_info`, `tool.mach_help`, `tool.mach_check`
- `applies.mach`: whether the workspace has Mach, which decides whether the tools are offered
- `view.mach`, `command.mach`

## Verification

Run the verification script in an isolated temporary workspace:

```sh
./test/verify.sh
```

To test the language server itself, install `example/language-check` from the zunk repository and run:

```sh
zunk -C test/project language-check
```
