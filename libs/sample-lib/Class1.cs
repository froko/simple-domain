namespace SampleLib;

/// <summary>
/// A trivial sample type to demonstrate the @nx/dotnet setup.
/// Replace or delete this project once you add your own .NET projects.
/// </summary>
public static class Greeter
{
    /// <summary>
    /// Builds a greeting for the given name.
    /// </summary>
    /// <param name="name">The name to greet.</param>
    /// <returns>A greeting such as <c>Hello, World!</c>.</returns>
    public static string Greet(string name) => $"Hello, {name}!";
}
