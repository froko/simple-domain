# [4.1.0](https://github.com/froko/simple-domain/compare/v4.0.0...v4.1.0) (2026-12-22)

### Features

* migrate SimpleDomain.EventStore to the KurrentDB client ([#4](https://github.com/froko/simple-domain/issues/4)) ([8f9dca9](https://github.com/froko/simple-domain/commit/8f9dca983aa302ca585bc0309cc0039471f4ef61))

# [4.0.0](https://github.com/froko/simple-domain/compare/v3.0.0...v4.0.0) (2026-12-11)

* ci(release)!: publish NuGet packages with trusted publishing ([cdad69c](https://github.com/froko/simple-domain/commit/cdad69cb383404b06c38fe82d12f720ff9b0fdb2))

### Bug Fixes

* replay all events in the order in which they were stored ([c3579d0](https://github.com/froko/simple-domain/commit/c3579d05a86bd1c165013f8a3ad370c9661233e1))
* skip snapshots for aggregates without snapshot support and correct guard messages ([eecd07c](https://github.com/froko/simple-domain/commit/eecd07c3bee703927213745e4268c78522d734bf))

### Features

* add existing simple-domain projects and example projects ([0303ff6](https://github.com/froko/simple-domain/commit/0303ff66542d69dcf8f4719e0f015ef5df2a46f6))

### BREAKING CHANGES

* SimpleDomain 4.0 is a rewrite and not a drop-in replacement
  for 3.x. It targets net10.0 instead of netstandard2.0. The built-in "Jitney"
  message bus (SimpleDomain.Bus), the CompositionRoot/feature configuration, the
  SQL event store and the ICommand/IEvent/IMessage marker interfaces have been
