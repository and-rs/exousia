# Project Guidelines

## Directory Layout

- `src/` — C3 sources, `src/shaders/` (GLSL + compiled SPIR-V), and `src/assets/` (fonts).
- `docs/` — Documentation (`benchmarks.md`, `shaders.md`, `guidelines.md`).
- `tools/` — Checks (`check.sh`), shader compiler (`compile_shaders.sh`), unit tests (`tools/test/`), and benchmarks (`tools/bench/`).

## Naming Conventions

- **All filenames and directories must be `snake_case`** (`^[a-z0-9_]+(\.[a-z0-9_]+)*$`),
  across `src/`, `docs/`, and `tools/`.
- **Exemptions:** dotfiles/dotdirs (`.gitignore`, `.editorconfig`, `.clang-format`, `.c3fmt`, `.github`)
  and standard repository root files (`README.md`, `LICENSE`).
- Checked automatically by `bash tools/check.sh names`.

## Formatting & Indentation

- **Tabs everywhere** (`indent_style = tab`, `indent_size = 4`) across C3, GLSL, Bash, and JSON.
- **Exceptions where required/standard:** Markdown (`*.md`), YAML (`*.yml`/`*.yaml`, tabs are
  invalid in YAML), and Nix (`*.nix`, formatted by RFC-166 `nixfmt`).
- **Line endings:** LF (`\n`), no trailing whitespace, single final newline.

Format the repository via Nix or directly inside `nix develop`:

```sh
nix fmt
# or
treefmt
```

| Language | Formatter / Linter |
|---|---|
| C3 (`*.c3`) | `c3ls --format` (`.c3fmt`) + `tools/check.sh c3_hygiene` |
| GLSL (`src/shaders/*.vert`, `*.frag`) | `clang-format` (`.clang-format`) + `tools/check.sh shaders` |
| Bash (`*.sh`) | `shfmt` + `shellcheck` |
| Nix (`*.nix`) | `nixfmt` |

## C3 Code Style

- Tabs for indentation, Allman braces (`{` on a new line).
- `snake_case` for modules, functions, variables, and struct fields.
- `PascalCase` for structs, enums, `constdef`s, and `typedef`s.
- `SCREAMING_SNAKE_CASE` for constants.
- Any new C ABI struct bound in `src/libghostty.c3` or `src/sdl3.c3` must have its size
  asserted in `tools/test/vt_test.c3` against the pinned headers.

## Checks & Git Hooks

Run the complete local verification suite (naming, C3 hygiene, `treefmt`, `shellcheck`,
SPIR-V shader freshness, and `c3c test`):

```sh
nix develop -c bash tools/check.sh
```

Enable local pre-commit hooks once inside `nix develop`:

```sh
lefthook install
```

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/) prefixes:
`feat:`, `fix:`, `refactor:`, `perf:`, `docs:`, `test:`, `chore:`.
