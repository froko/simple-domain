---
title: KurrentDB Event Store
---

By default SimpleDomain keeps events in memory, which is great for tests and
prototypes. The `SimpleDomain.EventStore` package persists them in
[KurrentDB](https://kurrentdb.kurrent.io/kurrentdb/) (formerly EventStoreDB)
instead. Your aggregate roots, events and use cases stay exactly the same, only
the registration changes.

## Installation

Add the package next to `SimpleDomain`:

```bash
dotnet add package SimpleDomain.EventStore
```

The package uses the official `KurrentDB.Client` gRPC client and serializes
events with `Newtonsoft.Json`.

## Run a KurrentDB server

For local development and tests you can run a single insecure node in a
container:

```bash
docker run -d -p 2113:2113 \
  -e KURRENTDB_INSECURE=true -e KURRENTDB_MEM_DB=true \
  kurrentplatform/kurrentdb:26.2.3
```

`KURRENTDB_MEM_DB=true` keeps all data in memory, so it is gone when the
container is removed. Leave it out and mount a volume to keep your data. On
Apple silicon the default image crashes under emulation; use the tag
`26.2.3-experimental-arm64-10.0-noble` instead. The web UI is then available at
<http://localhost:2113>. See the
[KurrentDB installation guide](https://docs.kurrent.io/server/v26.0/quick-start/installation.html)
for all other options, including secure clusters.

## Register the event store

Replace `UseInMemoryEventStore()` with `UseEventStore(...)` and pass the
connection string of your KurrentDB server:

```csharp
using SimpleDomain;

services.AddSimpleDomain(config => config
    .UseEventStore("kurrentdb://admin:changeit@localhost:2113?tls=false"));
```

Both the `kurrentdb://` and the older `esdb://` connection string schemes are
supported. A secure server needs `tls=true` (the default) and valid credentials.
If its certificate is not trusted, for example with the auto-generated
certificates of a local cluster, add `tlsVerifyCert=false` for development.

`UseEventStore` returns the same fluent configuration as
`UseInMemoryEventStore`, so
[snapshot strategies](/simple-domain/documentation/aggregate-roots#snapshots)
are configured the same way:

```csharp
services.AddSimpleDomain(config => config
    .UseEventStore("kurrentdb://admin:changeit@localhost:2113?tls=false")
    .WithGlobalSnapshotStrategy(100)
    .WithSnapshotStrategyFor<Giftcard>(20));
```

`IEventStore` and `IEventSourcedRepository` are registered as singletons. Inject
`IEventSourcedRepository` into your use cases as usual, see
[Aggregate Roots](/simple-domain/documentation/aggregate-roots) for how to load
and save aggregates.

## How data is stored

Every aggregate instance gets its own stream. The stream name is the type name
of the aggregate root and its id:

| Stream                   | Content                                 |
| ------------------------ | --------------------------------------- |
| `Giftcard-1000`          | The events of the giftcard with id 1000 |
| `Giftcard-1000-Snapshot` | The snapshots of that giftcard          |

You can find them by these names in the stream browser of the KurrentDB web UI.

For every event, the following is written:

- the **event type** is the type name of the event, see
  [Type names](#type-names) below,
- the **data** is the JSON serialization of the event, and
- the **metadata** is the JSON serialization of the headers that you passed to
  `Save`. It is an empty object if you did not pass any.

Loading an aggregate reads its latest snapshot, if there is one, and replays
only the events after it. If the stream does not exist, `GetById` throws an
`AggregateRootNotFoundException`.

Events are appended with `StreamState.Any`. This means that KurrentDB does not
check the expected version of the stream, so two concurrent writers of the same
aggregate are not detected. Make sure that commands for one aggregate are
processed one at a time, for example by using a queue per aggregate.

## Type names

KurrentDB stores the event type as a string, and SimpleDomain uses it to find
the .NET type again when it reads an event. A `TypeNameStrategy` defines what
that string looks like. Pass it as second argument to `UseEventStore`:

```csharp
config.UseEventStore(connectionString, TypeNameStrategy.Strict);
```

| Strategy                  | Event type                                                                                               |
| ------------------------- | -------------------------------------------------------------------------------------------------------- |
| `TypeNameStrategy.Loose`  | Type name and assembly name, e.g. `GiftcardSample.GiftcardCreated, GiftcardSample`. This is the default. |
| `TypeNameStrategy.Strict` | The full assembly qualified name including version, culture and public key token.                        |

`Loose` lets you upgrade the version of the assembly that contains your events
without breaking the history. With `Strict` the stored version must match the
loaded assembly. With both strategies, renaming an event, moving it to another
namespace or to another assembly makes the events that were stored before no
longer readable, so treat the names of your events as part of your storage
format.

You can also create your own strategy with
`new TypeNameStrategy(instance => ...)`. Keep in mind that SimpleDomain reads
the event type back with `Type.GetType`, so a custom strategy has to return a
string that this method can resolve.

## Replay all events

`IEventStore.ReplayAll` reads every event in the database, across all aggregate
roots, in the order in which they were stored. This is useful to build a new
read model or to rebuild an existing one:

```csharp
public class ReadModelRebuilder(IEventStore eventStore)
{
    public Task Rebuild(CancellationToken cancellationToken) =>
        eventStore.ReplayAll(
            (@event, token) => this.Project(@event, token), // update your read model
            cancellationToken);

    private Task Project(object @event, CancellationToken cancellationToken) => Task.CompletedTask;
}
```

KurrentDB system events and snapshots are skipped. Because all events of the
database are read, use a database that is dedicated to SimpleDomain aggregates,
otherwise events written by other applications cannot be deserialized.

## Integration tests

To test your own code against a real KurrentDB, start a container as shown above
and use the connection string `kurrentdb://localhost:2113?tls=false`. For unit
tests of your aggregates you do not need a server at all: use the in-memory
event store or the `SimpleDomain.TestHarness` package, see
[Aggregate Roots](/simple-domain/documentation/aggregate-roots#testing-aggregate-roots).
