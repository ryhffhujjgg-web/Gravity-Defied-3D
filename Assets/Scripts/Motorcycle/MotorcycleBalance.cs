using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    public sealed class MotorcycleBalance : MonoBehaviour
    {
        [SerializeField] private Rigidbody _body;
        [SerializeField, Range(0f, 65f)] private float _maximumLeanAngle = 38f;
        [SerializeField, Min(0f)] private float _leanResponsiveness = 7f;
        [SerializeField, Min(0f)] private float _leanDamping = 2.5f;
        [SerializeField, Min(0f)] private float _lowSpeedAssist = 5f;
        [SerializeField, Min(0f)] private float _assistFadeSpeedKph = 18f;

        public void Apply(float steer, float speedKph, bool grounded)
        {
            if (_body == null || !grounded) return;

            float speedFactor = Mathf.Clamp01(Mathf.Abs(speedKph) / Mathf.Max(1f, _assistFadeSpeedKph));
            float targetLean = -Mathf.Clamp(steer, -1f, 1f) * _maximumLeanAngle * speedFactor;
            float currentLean = Mathf.DeltaAngle(0f, transform.localEulerAngles.z);
            float leanError = Mathf.DeltaAngle(currentLean, targetLean);
            float rollRate = Vector3.Dot(_body.angularVelocity, transform.forward);

            float torque = leanError * _leanResponsiveness - rollRate * _leanDamping;
            torque += -currentLean * _lowSpeedAssist * (1f - speedFactor);
            _body.AddTorque(transform.forward * torque, ForceMode.Acceleration);
        }
    }
}