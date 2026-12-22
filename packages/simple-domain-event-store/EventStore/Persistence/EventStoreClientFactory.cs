namespace SimpleDomain.EventStore.Persistence;

using KurrentDB.Client;

internal class EventStoreClientFactory(string connectionString)
{
    public KurrentDBClient Create() => new(KurrentDBClientSettings.Create(connectionString));
}
