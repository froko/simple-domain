---
title: Aggregate Roots
---

An aggregate root is the entry point to a cluster of domain objects that are
treated as a single unit for data changes. It protects its invariants by
validating every command before it changes state, and it is the only object that
is loaded from and saved to the event store.

SimpleDomain provides two base classes:

| Base class                  | Use it for                                                                                                        |
| --------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `EventSourcedAggregateRoot` | Event sourced aggregates whose state is rebuilt from their events. This is what you will use in most cases.       |
| `AggregateRoot`             | Aggregates that are persisted as state (e.g. with an ORM) but still want to record the domain events they raised. |

## EventSourcedAggregateRoot

An event sourced aggregate root never changes its state directly. Instead, it
raises an event describing what happened, and the state change is derived from
that event. The same code path is used when a new event is raised and when the
aggregate is rebuilt from its history, which guarantees that both always lead to
the same state.

```csharp
namespace GiftcardSample;

using SimpleDomain;

public sealed class Giftcard : EventSourcedAggregateRoot
{
    private decimal balance;
    private bool isActive;

    public Giftcard()
    {
        this.RegisterTransition<GiftcardCreated>(this.Apply);
        this.RegisterTransition<GiftcardActivated>(this.Apply);
        this.RegisterTransition<GiftcardRedeemed>(this.Apply);
    }

    private Giftcard(int cardNumber, DateTime validUntil, decimal initialBalance) : this()
        => this.ApplyEvent(new GiftcardCreated(cardNumber, initialBalance, validUntil));

    public static Giftcard Create(int cardNumber, DateTime validUntil, decimal initialBalance = 0)
    {
        Guard.Argument(() => initialBalance >= 0, "Negative initial balance");

        return new Giftcard(cardNumber, validUntil, initialBalance);
    }

    public void Activate()
    {
        Guard.State(() => !this.isActive, "Already active");

        this.ApplyEvent(new GiftcardActivated(this.Id));
    }

    public void Redeem(decimal amount)
    {
        Guard.Argument(() => amount > 0, "Negative amount");
        Guard.State(() => this.isActive, "Not active");
        Guard.State(() => amount <= this.balance, "Insufficient balance");

        this.ApplyEvent(new GiftcardRedeemed(this.Id, amount));
    }

    private void Apply(GiftcardCreated @event)
    {
        this.Id = @event.CardId;
        this.balance = @event.Balance;
    }

    private void Apply(GiftcardActivated @event) => this.isActive = true;

    private void Apply(GiftcardRedeemed @event) => this.balance -= @event.Amount;
}
```

### Anatomy of an aggregate root

**Parameterless constructor** — The repository creates an empty instance with
`Activator.CreateInstance` before it replays the event history. Every event
sourced aggregate root therefore needs a public parameterless constructor. Use
it to register the transitions and nothing else.

**Transitions** — `RegisterTransition<TEvent>(Action<TEvent>)` maps an event
type to the method that applies it. Each event type can be registered only once.
Events without a registered transition are still recorded and stored, but they
do not change the state of the aggregate.

**Command methods** — Public methods such as `Activate` or `Redeem` express the
behavior of the aggregate. They validate arguments and the current state (see
[Guard](/simple-domain/documentation/guard)) and then call `ApplyEvent`. They
must not modify any fields themselves.

**Apply methods** — The registered transition methods are the only place where
state changes. Because they are also called when the aggregate is rebuilt from
the event store, they have to follow some rules:

- Do not validate anything or throw exceptions. An event is a fact that already
  happened; if it cannot be applied, the aggregate can no longer be loaded.
- Do not call external services or depend on the current time. Use the data in
  the event only.
- Keep them private so they cannot be called from the outside.

**Factory methods** — Creating a new aggregate is a business operation, too. A
static factory method (such as `Giftcard.Create`) is a good place to validate
the input before the first event is applied by a private constructor.

### Identity

`Id` is a `string` with a protected setter. Set it in the `Apply` method of the
creation event, so it is available both for new and for rebuilt aggregates. The
repository uses `Id` as the stream identifier, so it must be set before the
aggregate is saved for the first time.

### Versioning

`Version` starts at `-1` for a new, empty aggregate and is incremented by one
for every applied event. The first event therefore has version `0`. The version
is incremented both for new events and for events replayed from history, so
after loading an aggregate its version equals the version of its last event.

### Uncommitted events

Every new event passed to `ApplyEvent` is wrapped in a `VersionableEvent`, which
adds the aggregate `Version` and a UTC `Timestamp`, and is added to
`UncommittedEvents`. Events replayed from history are not added.

When you call `IEventSourcedRepository.Save`, the repository appends the
uncommitted events to the event stream, passes each original event to the
optional `publishEvent` callback and finally calls `CommitEvents()`, which
clears the list.

### Loading and saving

Aggregates are loaded and saved through `IEventSourcedRepository`:

```csharp
public sealed class UseCases(IEventSourcedRepository repository)
{
    public Task Create(int cardNumber, DateTime validUntil, decimal balance)
    {
        var giftcard = Giftcard.Create(cardNumber, validUntil, balance);
        return repository.Save(giftcard);
    }

    public async Task Redeem(string cardId, decimal amount)
    {
        var giftcard = await repository.GetById<Giftcard>(cardId);
        giftcard.Redeem(amount);
        await repository.Save(giftcard, @event => this.Publish(@event));
    }

    private Task Publish(object @event) => Task.CompletedTask; // e.g. update a read model or publish to a bus
}
```

`Save` has overloads that accept a dictionary of headers, which are stored as
metadata next to every event, and a `Func<object, Task>` callback that is
invoked for every saved event.

When `GetById` is called with an unknown id, the EventStoreDB implementation
throws an `AggregateRootNotFoundException`. The in-memory event store returns an
empty aggregate with version `-1` instead.

## Snapshots

Replaying a long event history on every load can get slow. A snapshot captures
the state of an aggregate at a given version, so only the events after that
version need to be replayed.

To support snapshots, define a snapshot type implementing `ISnapshot` and
override `CreateSnapshot` and `LoadFromSnapshot`. By default, `CreateSnapshot`
returns `null`, which means the aggregate does not support snapshots:

```csharp
public record GiftcardSnapshot(
    string CardId,
    decimal Balance,
    bool IsActive,
    int Version,
    DateTimeOffset Timestamp) : ISnapshot;

public sealed class Giftcard : EventSourcedAggregateRoot
{
    // ...

    public override ISnapshot CreateSnapshot()
        => new GiftcardSnapshot(this.Id, this.balance, this.isActive, this.Version, DateTimeOffset.UtcNow);

    public override void LoadFromSnapshot(ISnapshot snapshot)
    {
        if (snapshot is not GiftcardSnapshot giftcardSnapshot) return;

        this.Id = giftcardSnapshot.CardId;
        this.Version = giftcardSnapshot.Version;
        this.balance = giftcardSnapshot.Balance;
        this.isActive = giftcardSnapshot.IsActive;
    }
}
```

`LoadFromSnapshot` must restore the `Id`, the `Version` and all other state,
because only the events after the snapshot's version are replayed on top of it.

When and for which aggregates snapshots are taken is configured with a snapshot
strategy:

```csharp
services.AddSimpleDomain(config => config
    .UseInMemoryEventStore()
    .WithGlobalSnapshotStrategy(100)          // default for all aggregates
    .WithSnapshotStrategyFor<Giftcard>(20));  // override for a single aggregate type
```

After saving, the repository takes a snapshot when the version of the aggregate
is a multiple of the configured threshold. If several events are saved at once
and the version skips past a multiple, no snapshot is taken until the next
multiple is hit exactly.

Snapshots are optional. The global strategy applies to all event sourced
aggregates and defaults to a threshold of `100`, but an aggregate that does not
override `CreateSnapshot` returns `null` and is simply saved without a snapshot.

## AggregateRoot

`AggregateRoot` is the base class of `EventSourcedAggregateRoot`. It only keeps
a list of uncommitted events and offers `ApplyEvent` and `CommitEvents`. It has
no `Id`, `Version` or transitions, so you manage the state yourself.

Use it for aggregates that are stored as state, for example with Entity
Framework Core, but should still record the domain events they raise so that you
can publish them after saving. `UncommittedEvents` is marked with `[NotMapped]`
so that it is ignored by the ORM.

```csharp
public sealed class Customer : AggregateRoot
{
    public Guid Id { get; private set; }

    public string Email { get; private set; } = string.Empty;

    public void ChangeEmail(string email)
    {
        Guard.NotNullOrEmpty(() => email);

        this.Email = email;
        this.ApplyEvent(new CustomerEmailChanged(this.Id, email));
    }
}
```

## Testing aggregate roots

The `SimpleDomain.TestHarness` package provides
`EventSourcedAggregateRootHarness<TAggregateRoot>`, which lets you describe
tests as _given these events, when this happens, then expect that_:

```csharp
public class GiftcardTests
{
    private readonly EventSourcedAggregateRootHarness<Giftcard> harness = new();

    [Fact]
    public void RedeemsGiftcard()
    {
        this.harness.LoadFromHistory(
            new GiftcardCreated(12345, 100m, DateTime.Today.AddDays(1)),
            new GiftcardActivated("12345"));
        this.harness.Execute(giftcard => giftcard.Redeem(30m));
        this.harness.ShouldEmitEventLike(new GiftcardRedeemed("12345", 30m));
    }

    [Fact]
    public void DoesNotRedeemInactiveGiftcard()
    {
        this.harness.LoadFromHistory(new GiftcardCreated(12345, 100m, DateTime.Today.AddDays(1)));
        this.harness.Execute(giftcard => giftcard.Redeem(30m));
        this.harness.ShouldFailWith<InvalidOperationException>("Not active");
    }
}
```

| Method                                            | Purpose                                                                                    |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `LoadFromHistory(params object[])`                | Puts the aggregate into the desired state by replaying the given events.                   |
| `Create(Func<TAggregateRoot>)`                    | Creates the aggregate under test with a factory method instead of the default constructor. |
| `Execute(Action<TAggregateRoot>)`                 | Calls the behavior under test.                                                             |
| `ShouldEmitEventLike<TEvent>(TEvent)`             | Asserts that the last emitted event is equivalent to the expected one.                     |
| `ShouldEmitEventLike<TEvent>(Func<TEvent, bool>)` | Asserts that exactly one emitted event of type `TEvent` matches the predicate.             |
| `ShouldFailWith<TException>(message)`             | Asserts that the behavior threw an exception of the given type and message.                |
