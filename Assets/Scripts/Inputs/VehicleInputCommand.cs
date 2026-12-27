namespace Inputs
{
    /// <summary>
    /// Vehicle-neutral player intent. Legacy bike input is converted at the boundary,
    /// allowing motorcycle physics to consume throttle, brake, steering and boost
    /// without depending on bicycle-specific input names.
    /// </summary>
    public readonly struct VehicleInputCommand
    {
        public readonly float Steer;
        public readonly float Throttle;
        public readonly float Brake;
        public readonly bool Boost;

        public VehicleInputCommand(float steer, float throttle, float brake, bool boost)
        {
            Steer = ClampAxis(steer);
            Throttle = ClampAxis(throttle);
            Brake = ClampUnit(brake);
            Boost = boost;
        }

        public static VehicleInputCommand FromBikeInput(InputValues input)
        {
            return new VehicleInputCommand(
                input.Steer,
                input.Acceleration,
                input.BrakesHit ? 1f : 0f,
                input.SprintHit);
        }

        private static float ClampAxis(float value)
        {
            return value < -1f ? -1f : value > 1f ? 1f : value;
        }

        private static float ClampUnit(float value)
        {
            return value < 0f ? 0f : value > 1f ? 1f : value;
        }
    }
}