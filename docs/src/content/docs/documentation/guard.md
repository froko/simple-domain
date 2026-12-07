---
title: Guard
---

The static `Guard` class adds some syntactic sugar for checking preconditions.
It is mainly used in the command and factory methods of an
[aggregate root](/simple-domain/documentation/aggregate-roots) to validate a
command before an event is applied:

```csharp
public void Redeem(decimal amount)
{
    Guard.Argument(() => amount > 0, "Negative amount");
    Guard.State(() => this.isActive, "Not active");
    Guard.State(() => amount <= this.balance, "Insufficient balance");

    this.ApplyEvent(new GiftcardRedeemed(this.Id, amount));
}
```

If a precondition is not met, `Guard` throws an exception and the event is not
applied. Catch the exception in the caller (e.g. your use case, command handler
or API layer) and translate it into a meaningful response.

## Methods

| Method                                     | Checks                                                | Throws                                                          |
| ------------------------------------------ | ----------------------------------------------------- | --------------------------------------------------------------- |
| `Guard.Argument(() => condition, message)` | an argument passed to the method is valid             | `ArgumentException` with the given message                      |
| `Guard.State(() => condition, message)`    | the aggregate is in a state that allows the operation | `InvalidOperationException` with the given message              |
| `Guard.NotNullOrEmpty(() => value)`        | a `string` argument is neither `null` nor empty       | `ArgumentNullException` if `null`, `ArgumentException` if empty |

All methods take a lambda expression instead of a plain value. This keeps the
call sites readable and allows `Guard` to find out the name of the parameter.

### Guard.Argument

Use `Guard.Argument` to validate the input of a command or factory method,
independent of the current state of the aggregate:

```csharp
public static Giftcard Create(int cardNumber, DateTime validUntil, decimal initialBalance = 0)
{
    Guard.Argument(() => cardNumber >= 0, "Negative card number");
    Guard.Argument(() => validUntil >= DateTime.Today, "Already expired");
    Guard.Argument(() => initialBalance >= 0, "Negative initial balance");

    return new Giftcard(cardNumber, validUntil, initialBalance);
}
```

If the condition is `false`, an `ArgumentException` is thrown with the given
message.

### Guard.State

Use `Guard.State` to check whether the operation is allowed in the current state
of the aggregate:

```csharp
public void Activate()
{
    Guard.State(() => this.validUntil >= DateTime.Today, "Already expired");
    Guard.State(() => !this.isActive, "Already active");

    this.ApplyEvent(new GiftcardActivated(this.Id));
}
```

If the condition is `false`, an `InvalidOperationException` is thrown with the
given message.

### Guard.NotNullOrEmpty

Use `Guard.NotNullOrEmpty` for required `string` arguments:

```csharp
public void Rename(string name)
{
    Guard.NotNullOrEmpty(() => name);

    this.ApplyEvent(new CustomerRenamed(this.Id, name));
}
```

An `ArgumentNullException` is thrown if the value is `null`, and an
`ArgumentException` if it is an empty string. In both cases the exception's
`ParamName` is set to the name of the parameter (`name` in the example above).

## Guidelines

- **Argument before state** — Check the arguments first, then the state. This
  way, invalid input is reported consistently regardless of the aggregate's
  state.
- **Guard before `ApplyEvent`** — All checks must happen before the event is
  applied. Once an event has been applied, it is part of the uncommitted events
  and will be saved.
- **Never guard in `Apply` methods** — `Apply` methods are also called when an
  aggregate is rebuilt from its history. Throwing there would make the aggregate
  impossible to load. Events are facts; validate commands, not events.
- **Use domain language in messages** — Messages such as
  `"Insufficient balance"` or `"Already active"` describe a business rule and
  can be asserted in tests with `ShouldFailWith<TException>(message)` of the
  [test harness](/simple-domain/documentation/aggregate-roots#testing-aggregate-roots).
