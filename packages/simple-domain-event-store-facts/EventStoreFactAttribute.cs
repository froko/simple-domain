namespace SimpleDomain;

using System.Diagnostics;
using Xunit;

/// <summary>
/// A fact that needs a running EventStoreDB. It only runs if the connection string is provided
/// via the <c>SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING</c> environment variable (e.g. in CI)
/// or if a debugger is attached (local development against a local EventStoreDB).
/// </summary>
public sealed class EventStoreFactAttribute : FactAttribute
{
    public const string ConnectionStringVariable = "SIMPLEDOMAIN_EVENTSTORE_CONNECTION_STRING";

    private const string LocalConnectionString = "esdb://admin:changeit@localhost:2113?tls=false&tlsVerifyCert=false";

    public EventStoreFactAttribute()
    {
        if (!Debugger.IsAttached && string.IsNullOrEmpty(Environment.GetEnvironmentVariable(ConnectionStringVariable)))
            this.Skip = $"Requires a running EventStoreDB. Set {ConnectionStringVariable} or attach a debugger.";
    }

    public static string ConnectionString =>
        Environment.GetEnvironmentVariable(ConnectionStringVariable) is { Length: > 0 } connectionString
            ? connectionString
            : LocalConnectionString;
}
