# AI assistant instructions

Vendor-neutral guidance for AI coding assistants working in this repository.
This file follows the [AGENTS.md](https://agents.md) convention and is read
automatically by several assistants (OpenCode, Cursor, Aider, Gemini CLI, and
others). Tools that look for their own instruction file (e.g. Claude Code's
`CLAUDE.md` or GitHub Copilot's `.github/copilot-instructions.md`) can point to
this file instead of duplicating its contents.

**SimpleDomain** is a .NET framework which supports DDD, CQRS and Event
Sourcing. It is published as a set of NuGet packages. The repository is an Nx +
pnpm monorepo containing the .NET projects and an Astro (Starlight)
documentation site. See [`README.md`](./README.md) and the docs in
[`docs/`](./docs) for more.

## Workspace layout

The workspace uses the **publishable NuGet library** layout. The folders are
registered in `pnpm-workspace.yaml` (`packages/*`, `examples/*`, `docs`) and
ignored by Prettier via `.prettierignore`. There are no `apps/` or `libs/`
folders — do not create them.

### `packages/` — framework libraries and their tests

Solution file: `packages/SimpleDomain.slnx`.

| Nx project                        | Project file                           | Purpose                                                                                   |
| --------------------------------- | -------------------------------------- | ----------------------------------------------------------------------------------------- |
| `simple-domain`                   | `SimpleDomain.csproj`                  | Core framework (aggregate roots, event sourcing, repository, DI setup). **NuGet package** |
| `simple-domain-event-store`       | `SimpleDomain.EventStore.csproj`       | EventStoreDB persistence for SimpleDomain. **NuGet package**                              |
| `simple-domain-test-harness`      | `SimpleDomain.TestHarness.csproj`      | Harness for testing event sourced aggregate roots. **NuGet package**                      |
| `simple-domain-test-doubles`      | `SimpleDomain.TestDoubles.csproj`      | Shared test doubles (aggregates, events, snapshots); internal, not packable               |
| `simple-domain-facts`             | `SimpleDomain.Facts.csproj`            | xUnit tests for `simple-domain`                                                           |
| `simple-domain-event-store-facts` | `SimpleDomain.EventStore.Facts.csproj` | xUnit tests for `simple-domain-event-store`                                               |

### `examples/` — Giftcard sample showing how to consume the framework

Solution file: `examples/GiftcardSample.slnx`. All examples are
`IsPackable=false` and reference the packages via `ProjectReference`.

| Nx project                                    | Purpose                                                     |
| --------------------------------------------- | ----------------------------------------------------------- |
| `giftcard-sample`                             | Giftcard domain (aggregate, commands, events, read store)   |
| `giftcard-sample-facts`                       | Unit tests for the domain, using `SimpleDomain.TestHarness` |
| `giftcard-sample-no-bus`                      | Wiring without a message bus (use cases called directly)    |
| `giftcard-sample-no-bus-specifications`       | LambdaTale specifications for the no-bus variant            |
| `giftcard-sample-rx`                          | Wiring with an in-process Rx (`System.Reactive`) bus        |
| `giftcard-sample-rx-specifications`           | LambdaTale specifications for the Rx variant                |
| `giftcard-sample-mass-transit`                | Wiring with MassTransit command and event handlers          |
| `giftcard-sample-mass-transit-specifications` | LambdaTale specifications for the MassTransit variant       |

### `docs/` — documentation site

Astro + Starlight site (Nx project `docs`), published to
<https://froko.github.io/simple-domain> by the `Docs` workflow on every push to
`main` that touches `docs/`. Content lives in `docs/src/content/docs`
(`index.mdx`, `getting-started.md`, `documentation/`, `references.md`); internal
links must include the `/simple-domain/` base path. The `lint` target checks the
formatting with Prettier. Keep the docs in sync when changing public framework
behavior.

### Naming conventions

- Folders/Nx project names are kebab-case (`simple-domain-event-store`);
  assemblies and `PackageId`s are PascalCase with dots
  (`SimpleDomain.EventStore`).
- Test projects for framework packages use the `-facts` / `.Facts` suffix.
  Behavior specifications for examples use the `-specifications` /
  `.Specifications` suffix (written with `bbv.LambdaTale`).
- Most projects set `RootNamespace` to `SimpleDomain` (packages) or
  `GiftcardSample` (examples) so that sub-projects share one namespace.
- Packages expose internals to their test projects via
  `<InternalsVisibleTo Include="….Facts" />`.

## Creating new .NET projects

**Always create new .NET projects with the wrapper script, not `dotnet new`
directly.**

```bash
scripts/new-dotnet-project.sh classlib -o packages/simple-domain-foo -n SimpleDomain.Foo                  # publishable package
scripts/new-dotnet-project.sh xunit    -o packages/simple-domain-foo-facts -n SimpleDomain.Foo.Facts      # test project
scripts/new-dotnet-project.sh classlib -o examples/giftcard-sample-foo -n GiftcardSample.Foo              # sample
scripts/new-dotnet-project.sh xunit    -o examples/giftcard-sample-foo-specifications -n GiftcardSample.Foo.Specifications
```

The script runs the same `dotnet new` command and then:

1. adds a workspace-standard `project.json` so the project picks up the shared
   Nx targets automatically (a `format` and a `lint` target for every project,
   plus a coverage-enabled `test` target for test projects), and
2. tidies the generated `.csproj` so it matches the repo conventions (see
   below).

Using `dotnet new` on its own skips both steps and produces a project without
the expected `format`/`lint`/`test` targets and with settings that conflict with
the repo-wide defaults.

- Test projects are detected from the template (`xunit`/`nunit`/`mstest`) or an
  output directory ending in `-tests`. Because this repo uses the `-facts` and
  `-specifications` suffixes, pass `TEST_PROJECT=1` when the template is not a
  test template.
- Any extra arguments are passed straight through to `dotnet new`.
- The script does **not** update the solution files. Add new projects to
  `packages/SimpleDomain.slnx` or `examples/GiftcardSample.slnx`
  (`dotnet sln <file> add <csproj>`).
- After creating (or pulling) .NET projects, run `pnpm restore` once.

### How the generated `.csproj` is tidied

`dotnet new` emits properties that are already defined globally and pins package
versions inline, neither of which fits this repo. The script rewrites the
`.csproj` to:

- **Inherit from `Directory.Build.props`** — properties that are set centrally
  (`TargetFramework`, `ImplicitUsings`, `Nullable`) are removed from the
  `.csproj` so they are inherited rather than duplicated. An empty
  `<PropertyGroup>` left behind is dropped.
- **Use Central Package Management (CPM)** — the repo enables CPM via
  `Directory.Packages.props` (`ManagePackageVersionsCentrally` is `true`). The
  script strips the inline `Version="…"` from every `<PackageReference>` and
  records it as a `<PackageVersion>` entry in `Directory.Packages.props`. With
  CPM enabled, a `<PackageReference>` that still carries a `Version` fails to
  restore (`NU1008`).

When editing or adding .NET projects by hand, follow the same rules: never
re-declare the globally-inherited properties, and never put a `Version` on a
`<PackageReference>` — add/update the `<PackageVersion>` in
`Directory.Packages.props` instead.

## Publishing NuGet packages

Every library has a `pack` target from the `@nx/dotnet` plugin
(`nx pack <project>` or `nx run-many -t pack`) that builds a `.nupkg` (plus a
`.snupkg` symbols package) into `dist/`.

- Shared metadata (`Authors`, `Copyright`, `PackageLicenseExpression`,
  `PackageProjectUrl`, repository info, `PackageReadmeFile`, `PackageIcon`,
  symbols, `Version`) is set centrally in `Directory.Build.props`; the root
  `README.md` and the package icon are packed into every packable project.
- `assets/icon.png` is the full-size logo (also copied to `docs/src/assets/` for
  the docs site). `assets/nuget-icon.png` is a 128×128 version of it, packed as
  `icon.png` as recommended by NuGet. Regenerate it whenever the logo changes.
- The license is declared with the SPDX expression `MIT`. Do not add
  `PackageLicenseFile` or pack the root `LICENSE` file — NuGet does not allow
  both, and the expression is the recommended form for OSI-approved licenses.
- Each publishable project sets its own `PackageId`, `Description` and
  `<IsPackable>true</IsPackable>`. SourceLink is built into the .NET SDK; do not
  add a `Microsoft.SourceLink.GitHub` package reference.
- Tests, test doubles and examples must keep `<IsPackable>false</IsPackable>`.

### Release process

Releases are fully automated by `semantic-release` (`.releaserc`) in the
manually triggered `Release` workflow (`.github/workflows/release.yml`):

1. The workflow restores, lints, builds and tests the whole workspace.
2. `NuGet/login` exchanges the GitHub OIDC token for a short-lived nuget.org API
   key (NuGet trusted publishing — no long-lived API key secret).
3. `semantic-release` calculates the next version from the Conventional Commits
   since the last `vX.Y.Z` tag (`main` → release, `develop` → `-beta.N`
   prerelease).
4. `scripts/release.sh prepare <version>` writes the version into
   `Directory.Build.props` and packs all packable projects into `dist/packages`.
5. The version bump (`Directory.Build.props`, `package.json`) and `CHANGELOG.md`
   are committed, the tag is pushed, `scripts/release.sh publish` pushes the
   packages to nuget.org and a GitHub release is created.

Never edit `<Version>` in `Directory.Build.props` by hand. Use `feat:`/`fix:`
for minor/patch releases and a `BREAKING CHANGE:` footer (or `!`) for major
releases. Commit types like `docs`, `build`, `ci` and `chore` do not trigger a
release on their own.

## Conventions

- Shared .NET defaults (`TargetFramework` = `net10.0`, `Nullable`,
  `ImplicitUsings`, central `dist/` output) live in the root
  `Directory.Build.props` — do not duplicate them per project. The SDK version
  is pinned in `global.json`.
- Code style and analyzer rules live in `.editorconfig` and are enforced during
  build (`EnforceCodeStyleInBuild`, `GenerateDocumentationFile`). Public members
  of non-test projects need XML doc comments (CS1591); C# files are UTF-8 with
  BOM. Follow the existing style (file-scoped namespaces with `using` directives
  inside the namespace, `this.` qualification).
- Tests use xUnit, FluentAssertions and FakeItEasy. EventStoreDB integration
  tests are marked with `[EventStoreFact]` and are skipped unless
  `SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING` is set or a debugger is attached
  (then `localhost:2113` is used). CI runs them in a separate job against an
  EventStoreDB service container.
- In CI (`GITHUB_ACTIONS=true`) all compiler and analyzer warnings are treated
  as errors (except NuGet vulnerability advisories NU1901–NU1904), so keep the
  build warning-free locally as well.
- Test coverage settings are centralized in `coverage.runsettings`; the `test`
  target writes a Cobertura report to `dist/coverage/<project-name>`.
- For .NET projects the `format` target runs `dotnet format` (writes fixes) and
  the `lint` target runs `dotnet format --verify-no-changes --no-restore` (fails
  if the code is not formatted). Both live in each project's `project.json`.
  Non-.NET files are formatted with Prettier (`@froko/prettier-config`).
- Commit messages and PR titles follow
  [Conventional Commits](https://www.conventionalcommits.org/) (enforced on
  PRs). `main` is protected: changes go through pull requests (squash or rebase
  merge), never direct pushes. Don't use `pull_request_target` in workflows —
  GitHub blocks it in public repositories by default; use `pull_request`.
  Releases are created by `semantic-release` via the manually triggered
  `Release` workflow (see [Release process](#release-process)).
- Common tasks: `pnpm build`, `pnpm test`, `pnpm lint`, `pnpm format`,
  `pnpm restore`, `pnpm all` (lint + build + test) and `pnpm affected`. CI runs
  `nx format:check`, restores, then `nx affected -t lint build test` and adds a
  coverage summary to the job summary; run `pnpm format` and `pnpm all` before
  committing. All GitHub Actions are pinned to commit SHAs with the version as a
  comment — keep it that way when adding or updating actions.
