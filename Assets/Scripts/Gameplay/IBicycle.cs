namespace Gameplay
{
    /// <summary>
    /// Backward-compatible bicycle contract. New vehicle implementations should
    /// implement IVehicle directly; existing bicycle consumers remain unchanged.
    /// </summary>
    public interface IBicycle : IVehicle
    {
    }
}
