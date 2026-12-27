using UnityEngine;

namespace Gameplay.Motorcycle
{
    /// <summary>
    /// Gives the rider independent pitch and roll control while both wheels are airborne.
    /// Throttle/brake control pitch; steering controls roll. Angular damping prevents
    /// small input errors from accumulating into an uncontrolled spin.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class MotorcycleAirControl : MonoBehaviour
    {
        [SerializeField] private Rigidbody _body;
        [SerializeField, Min(0f)] private float _pitchTorque = 8f;
        [SerializeField, Min(0f)] private float _rollTorque = 6f;
        [SerializeField, Min(0f)] private float _airRotationDamping = 1.8f;
        [SerializeField, Range(0f, 1f)] private float _brakePitchInfluence = 1f;

        private void Awake()
        {
            if (_body == null) _body = GetComponent<Rigidbody>();
        }

        public void Apply(VehicleInputCommand input, bool grounded)
        {
            if (_body == null || grounded) return;

            // Positive throttle pitches the front upward; braking pitches it downward.
            float pitchInput = Mathf.Clamp(input.Throttle - input.Brake * _brakePitchInfluence, -1f, 1f);
            float rollInput = Mathf.Clamp(input.Steer, -1f, 1f);

            Vector3 controlTorque =
                transform.right * (pitchInput * _pitchTorque) -
                transform.forward * (rollInput * _rollTorque);

            Vector3 localAngularVelocity = transform.InverseTransformDirection(_body.angularVelocity);
            Vector3 dampingTorqueLocal = new Vector3(
                -localAngularVelocity.x * _airRotationDamping,
                0f,
                -localAngularVelocity.z * _airRotationDamping);

            _body.AddTorque(controlTorque, ForceMode.Acceleration);
            _body.AddTorque(transform.TransformDirection(dampingTorqueLocal), ForceMode.Acceleration);
        }
    }
}