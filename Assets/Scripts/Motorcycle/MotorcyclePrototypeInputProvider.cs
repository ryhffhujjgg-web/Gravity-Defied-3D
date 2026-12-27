using Inputs;
using UnityEngine;

namespace Gameplay.Motorcycle
{
    /// <summary>
    /// Standalone keyboard input for the motorcycle physics test scene.
    /// W/Up = throttle, S/Down = reverse, A/D = steer, Space = brake, Left Shift = boost.
    /// </summary>
    public sealed class MotorcyclePrototypeInputProvider : MonoBehaviour, IBikeInputProvider
    {
        public InputValues GetCurrentInput(Transform vehicleTransform)
        {
            float steer = 0f;
            if (Input.GetKey(KeyCode.A) || Input.GetKey(KeyCode.LeftArrow)) steer -= 1f;
            if (Input.GetKey(KeyCode.D) || Input.GetKey(KeyCode.RightArrow)) steer += 1f;

            float drive = 0f;
            if (Input.GetKey(KeyCode.W) || Input.GetKey(KeyCode.UpArrow)) drive += 1f;
            if (Input.GetKey(KeyCode.S) || Input.GetKey(KeyCode.DownArrow)) drive -= 1f;

            bool brake = Input.GetKey(KeyCode.Space);
            bool boost = Input.GetKey(KeyCode.LeftShift);

            return new InputValues(steer, drive, brake, boost);
        }
    }
}