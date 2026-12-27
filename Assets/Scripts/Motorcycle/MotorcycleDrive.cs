using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    public sealed class MotorcycleDrive : MonoBehaviour
    {
        [SerializeField] private WheelCollider _rearWheel;
        [SerializeField, Min(0f)] private float _maximumMotorTorque = 420f;
        [SerializeField, Min(0f)] private float _maximumSpeedKph = 110f;
        [SerializeField, Min(1f)] private float _boostTorqueMultiplier = 1.35f;

        public void Apply(float driveInput, bool boost)
        {
            if (_rearWheel == null) return;

            float speedKph = _rearWheel.rpm * 2f * Mathf.PI * _rearWheel.radius * 60f / 1000f;
            float input = Mathf.Clamp(driveInput, -1f, 1f);
            float speedFactor = Mathf.Clamp01(1f - Mathf.Abs(speedKph) / Mathf.Max(1f, _maximumSpeedKph));
            float boostFactor = boost && input > 0f ? _boostTorqueMultiplier : 1f;
            _rearWheel.motorTorque = _maximumMotorTorque * input * speedFactor * boostFactor;
        }

        public float GetTorque()
        {
            return _rearWheel != null ? _rearWheel.motorTorque : 0f;
        }
    }
}