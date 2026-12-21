# Project Guidelines

## Naming Conventions

- **All filenames and directories must be `snake_case`** (`^[a-z0-9_]+(\.[a-z0-9_]+)*$`),
  including `src/`, `test/`, `bench/`, `shaders/`, `scripts/`, `docs/`, and `assets/`.
- **Exemptions:** dotfiles/dotdirs (`.gitignore`, `.editorconfig`, `.clang-format`, `.github`)
  and standard repository root files (`README.md`, `LICENSE`).
- Checked automatically by `scripts/check_names.sh`.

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
| C3 (`*.c3`) | `.editorconfig` + `scripts/check_c3_hygiene.sh` (use `c3ls` in editors) |
| GLSL (`shaders/*.vert`, `*.frag`) | `clang-format` (`.clang-format`) + `scripts/check_shaders.sh` |
| Bash (`*.sh`) | `shfmt` + `shellcheck` |
| Nix (`*.nix`) | `nixfmt` |

## C3 Code Style

- Tabs for indentation, Allman braces (`{` on a new line).
- `snake_case` for modules, functions, variables, and struct fields.
- `PascalCase` for structs, enums, `constdef`s, and `typedef`s.
- `SCREAMING_SNAKE_CASE` for constants.
- Any new C ABI struct bound in `src/libghostty.c3` or `src/sdl3.c3` must have its size
  asserted in `test/vt_test.c3` against the pinned headers.

## Checks & Git Hooks

Run the complete local verification suite (naming, C3 hygiene, `treefmt`, `shellcheck`,
SPIR-V shader freshness, and `c3c test`):

```sh
nix develop -c bash scripts/check.sh
```

Enable local pre-commit hooks once inside `nix develop`:

```sh
lefthook install
```

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/) prefixes:
`feat:`, `fix:`, `refactor:`, `perf:`, `docs:`, `test:`, `chore:`.
