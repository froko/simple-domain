# SimpleDomain

A framework which supports DDD, CQRS & EventSourcing.

SimpleDomain gives you a small set of building blocks for event sourced domain
models in .NET: aggregate roots whose state is derived from events, a repository
that loads and saves them, pluggable event stores (in-memory or
[KurrentDB](https://kurrentdb.kurrent.io/kurrentdb/)) with snapshot support, and
a test harness for writing expressive aggregate tests.

## Packages

| Package                    | Description                                                                  |
| -------------------------- | ---------------------------------------------------------------------------- |
| `SimpleDomain`             | Core framework: aggregate roots, repository, in-memory event store, DI setup |
| `SimpleDomain.EventStore`  | KurrentDB persistence for SimpleDomain                                       |
| `SimpleDomain.TestHarness` | Test harness for event sourced aggregate roots (built on FluentAssertions)   |

```bash
dotnet add package SimpleDomain
dotnet add package SimpleDomain.EventStore      # optional: KurrentDB persistence
dotnet add package SimpleDomain.TestHarness     # in your test project
```

All packages target `net10.0`.

## Getting started

### 1. Model an event sourced aggregate root

Derive from `EventSourcedAggregateRoot`, register a transition for every event
and change state only by calling `ApplyEvent`. Use `Guard` to validate arguments
and state.

```csharp
using SimpleDomain;

public record GiftcardCreated(int CardNumber, decimal Balance, DateTime ValidUntil);
public record GiftcardRedeemed(string CardId, decimal Amount);

public sealed class Giftcard : EventSourcedAggregateRoot
{
    private decimal balance;

    public Giftcard()
    {
        this.RegisterTransition<GiftcardCreated>(this.Apply);
        this.RegisterTransition<GiftcardRedeemed>(this.Apply);
    }

    public static Giftcard Create(int cardNumber, DateTime validUntil, decimal initialBalance = 0)
    {
        Guard.Argument(() => initialBalance >= 0, "Negative initial balance");

        var giftcard = new Giftcard();
        giftcard.ApplyEvent(new GiftcardCreated(cardNumber, initialBalance, validUntil));
        return giftcard;
    }

    public void Redeem(decimal amount)
    {
        Guard.State(() => amount <= this.balance, "Insufficient balance");
        this.ApplyEvent(new GiftcardRedeemed(this.Id, amount));
    }

    private void Apply(GiftcardCreated @event)
    {
        this.Id = $"{@event.CardNumber}";
        this.balance = @event.Balance;
    }

    private void Apply(GiftcardRedeemed @event) => this.balance -= @event.Amount;
}
```

An aggregate root needs a public parameterless constructor so the repository can
rebuild it from its event history. Override `CreateSnapshot` and
`LoadFromSnapshot` to support snapshots.

### 2. Register SimpleDomain

```csharp
using SimpleDomain;

// In-memory event store (great for tests and prototypes)
services.AddSimpleDomain(config => config
    .UseInMemoryEventStore()
    .WithGlobalSnapshotStrategy(100));

// KurrentDB (requires SimpleDomain.EventStore)
services.AddSimpleDomain(config => config
    .UseEventStore("kurrentdb://admin:changeit@localhost:2113?tls=false")
    .WithSnapshotStrategyFor<Giftcard>(50));
```

`UseEventStore` optionally takes a `TypeNameStrategy` (`Loose` by default, or
`Strict` for assembly-qualified type names) that controls how event types are
serialized.

### 3. Load and save aggregates

Inject `IEventSourcedRepository` into your use cases or command handlers:

```csharp
public sealed class RedeemGiftcard(IEventSourcedRepository repository, IBus bus)
{
    public async Task Handle(string cardId, decimal amount)
    {
        var giftcard = await repository.GetById<Giftcard>(cardId);
        giftcard.Redeem(amount);
        await repository.Save(giftcard, @event => bus.Publish(@event));
    }
}
```

`IBus` is not part of SimpleDomain; it stands for whatever messaging
infrastructure your application uses (e.g. MassTransit, an Rx subject or a plain
read model updater). SimpleDomain only needs a `Func<object, Task>` callback, so
you can plug in any bus or leave it out entirely.

`Save` appends the uncommitted events to the aggregate's stream, optionally
attaches headers as metadata, calls the `publishEvent` callback for every
persisted event (e.g. to update read models or publish to a bus) and writes a
snapshot when the configured threshold is reached.

### 4. Test your aggregates

```csharp
using SimpleDomain;
using Xunit;

public class GiftcardTests
{
    private readonly EventSourcedAggregateRootHarness<Giftcard> harness = new();

    [Fact]
    public void RedeemsGiftcard()
    {
        this.harness.LoadFromHistory(new GiftcardCreated(12345, 100m, DateTime.Today.AddDays(1)));
        this.harness.Execute(giftcard => giftcard.Redeem(30m));
        this.harness.ShouldEmitEventLike(new GiftcardRedeemed("12345", 30m));
    }

    [Fact]
    public void FailsWhenBalanceIsInsufficient()
    {
        this.harness.LoadFromHistory(new GiftcardCreated(12345, 10m, DateTime.Today.AddDays(1)));
        this.harness.Execute(giftcard => giftcard.Redeem(30m));
        this.harness.ShouldFailWith<InvalidOperationException>("Insufficient balance");
    }
}
```

## Examples

The [`examples`](https://github.com/froko/simple-domain/tree/main/examples)
folder contains a complete Giftcard sample, wired up in three ways:

- **`giftcard-sample`** — the domain model (aggregate, commands, events, read
  store) and its unit tests (`giftcard-sample-facts`).
- **`giftcard-sample-no-bus`** — use cases that call the repository directly and
  update the read store via the `publishEvent` callback.
- **`giftcard-sample-rx`** — events are published through an in-process
  `System.Reactive` bus.
- **`giftcard-sample-mass-transit`** — commands and events are handled with
  MassTransit.

Each variant has a `*-specifications` project with executable specifications
written with [bbv.LambdaTale](https://github.com/bbvch/LambdaTale).

## Development

This repository is an [Nx](https://nx.dev) + [pnpm](https://pnpm.io) monorepo.

```
packages/   framework libraries (NuGet packages) and their tests (*-facts)
examples/   Giftcard sample apps and their specifications
docs/       documentation site (Astro + Starlight)
scripts/    helper scripts (e.g. new-dotnet-project.sh)
```

### Prerequisites

- .NET SDK 10 (pinned in `global.json`)
- Node.js 26 (see `.nvmrc`) and pnpm
- Optional: a KurrentDB for the EventStore integration tests. They are skipped
  unless `SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING` is set (or a debugger is
  attached, which uses `localhost:2113`):

  ```bash
  docker run -d -p 2113:2113 \
    -e KURRENTDB_INSECURE=true -e KURRENTDB_MEM_DB=true \
    -e KURRENTDB_ENABLE_ATOM_PUB_OVER_HTTP=true -e KURRENTDB_RUN_PROJECTIONS=All \
    kurrentplatform/kurrentdb:26.2.3
  SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING="kurrentdb://localhost:2113?tls=false" pnpm exec nx test simple-domain-event-store-facts
  ```

  The web UI is then available at <http://localhost:2113>.
  `ENABLE_ATOM_PUB_OVER_HTTP` and `RUN_PROJECTIONS` are only needed for the
  legacy stream browser and the projections page. On Apple silicon the default
  image crashes under emulation; use the tag
  `26.2.3-experimental-arm64-10.0-noble` instead.

### Common tasks

```bash
pnpm install      # install tooling
pnpm restore      # restore .NET dependencies
pnpm build        # build all projects
pnpm test         # run all tests (coverage in dist/coverage/<project>)
pnpm lint         # verify formatting of all .NET projects
pnpm format       # format everything (Prettier + dotnet format)
pnpm all          # lint, build and test
pnpm affected     # lint, build and test only affected projects
pnpm exec nx run-many -t pack   # create NuGet packages in dist/
```

Build output goes to `dist/`. Shared .NET settings live in
`Directory.Build.props`, package versions are managed centrally in
`Directory.Packages.props`. Create new .NET projects with
`scripts/new-dotnet-project.sh` instead of `dotnet new` (see
[`AGENTS.md`](https://github.com/froko/simple-domain/blob/main/AGENTS.md)).

### Contributing

Commit messages and PR titles follow
[Conventional Commits](https://www.conventionalcommits.org/). Releases are
created with semantic-release from `main` (and `develop` as beta prereleases).

## License

[MIT](https://github.com/froko/simple-domain/blob/main/LICENSE) © Patrick
Ineichen
