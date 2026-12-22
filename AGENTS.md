# AI assistant instructions

**SimpleDomain** is a .NET framework for DDD, CQRS and Event Sourcing, published
as NuGet packages. The repo is an Nx + pnpm monorepo with the .NET projects and
an Astro (Starlight) docs site. See [`README.md`](./README.md) and
[`docs/`](./docs).

## Layout

Workspaces are `packages/*`, `examples/*` and `docs` (`pnpm-workspace.yaml`,
ignored by Prettier via `.prettierignore`). Do not create `apps/` or `libs/`
folders.

- `packages/` (`SimpleDomain.slnx`): the NuGet packages `simple-domain` (core),
  `simple-domain-event-store` (KurrentDB persistence) and
  `simple-domain-test-harness`; `simple-domain-test-doubles` (internal, not
  packable); xUnit tests as `simple-domain-facts` and
  `simple-domain-event-store-facts`.
- `examples/` (`GiftcardSample.slnx`): `giftcard-sample` (+ `-facts`) and the
  wiring variants `-no-bus`, `-rx` and `-mass-transit`, each with a
  `-specifications` project (`bbv.LambdaTale`). All are `IsPackable=false` and
  use `ProjectReference`.
- `docs/` (Nx project `docs`): published to
  <https://froko.github.io/simple-domain> by the `Docs` workflow. Content is in
  `docs/src/content/docs`; internal links need the `/simple-domain/` base path.
  Update the docs when public behavior changes.

Naming: folders and Nx projects are kebab-case; assemblies and `PackageId`s are
PascalCase with dots. Framework tests end in `-facts` / `.Facts`, example specs
in `-specifications` / `.Specifications`. `RootNamespace` is `SimpleDomain`
(packages) or `GiftcardSample` (examples). Packages expose internals with
`<InternalsVisibleTo Include="….Facts" />`.

## New .NET projects

Always use the wrapper script, never `dotnet new` directly:

```bash
scripts/new-dotnet-project.sh classlib -o packages/simple-domain-foo -n SimpleDomain.Foo
scripts/new-dotnet-project.sh xunit -o packages/simple-domain-foo-facts -n SimpleDomain.Foo.Facts
```

It adds the standard `project.json` (`format`/`lint` targets, plus a coverage
`test` target for test projects) and tidies the `.csproj`. Pass `TEST_PROJECT=1`
for test projects whose template is not `xunit`/`nunit`/`mstest` (the `-facts`
and `-specifications` suffixes are not auto-detected). It does not touch the
solution: run `dotnet sln <slnx> add <csproj>`, then `pnpm restore`.

By hand, follow the same rules:

- Never re-declare properties from `Directory.Build.props` (`TargetFramework`,
  `ImplicitUsings`, `Nullable`).
- Central Package Management is on: never put a `Version` on a
  `<PackageReference>` (fails with `NU1008`). Add or update the
  `<PackageVersion>` in `Directory.Packages.props` instead.

## Packaging and releases

- `nx pack <project>` builds `.nupkg` + `.snupkg` into `dist/`. Shared metadata
  and `Version` live in `Directory.Build.props`; each publishable project sets
  its own `PackageId`, `Description` and `<IsPackable>true</IsPackable>`. Tests,
  test doubles and examples keep `<IsPackable>false</IsPackable>`.
- The license is the SPDX expression `MIT`: do not add `PackageLicenseFile`.
  SourceLink is built into the SDK: do not add `Microsoft.SourceLink.GitHub`.
- `assets/nuget-icon.png` (128×128) is derived from `assets/icon.png`;
  regenerate it when the logo changes.
- Releases are automated by `semantic-release` (`.releaserc`) in the manual
  `Release` workflow (NuGet trusted publishing via OIDC). Never edit `<Version>`
  in `Directory.Build.props` by hand. `feat:` = minor, `fix:` = patch,
  `BREAKING CHANGE:` footer or `!` = major; `docs`, `build`, `ci` and `chore` do
  not release.

## Conventions

- Shared defaults (`net10.0`, `Nullable`, `ImplicitUsings`, central `dist/`
  output) are in `Directory.Build.props`; the SDK is pinned in `global.json`.
- Style rules are in `.editorconfig` and enforced at build time. Public members
  of non-test projects need XML doc comments (CS1591). C# files are UTF-8 with
  BOM, use file-scoped namespaces with `using`s inside the namespace, and
  `this.` qualification.
- In CI (`GITHUB_ACTIONS=true`) warnings are errors (except NU1901–NU1904), so
  keep the build warning-free locally.
- Tests use xUnit, FluentAssertions and FakeItEasy. KurrentDB integration tests
  are marked `[EventStoreFact]` and skipped unless
  `SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING` is set or a debugger is attached
  (then `localhost:2113`). CI runs them in a separate job against a KurrentDB
  container. For a local one see the README; use KurrentDB 26.2 or newer.
- Formatting: `dotnet format` for .NET (the `lint` target only verifies),
  Prettier (`@froko/prettier-config`) for everything else.
- Commits and PR titles follow
  [Conventional Commits](https://www.conventionalcommits.org/) (enforced on
  PRs). `main` is protected: use pull requests (squash or rebase), never direct
  pushes.
- Workflows: use `pull_request`, not `pull_request_target`. Pin all GitHub
  Actions to commit SHAs with the version as a comment.
- Tasks: `pnpm build|test|lint|format|restore`, `pnpm all` (lint + build + test)
  and `pnpm affected`. Run `pnpm format` and `pnpm all` before committing. CI
  runs `nx format:check` and `nx affected -t lint build test`.
