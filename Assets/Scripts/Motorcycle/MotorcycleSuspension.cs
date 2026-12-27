using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    public sealed class MotorcycleSuspension : MonoBehaviour
    {
        [SerializeField] private WheelCollider _frontWheel;
        [SerializeField] private WheelCollider _rearWheel;
        [SerializeField, Min(0.01f)] private float _spring = 35000f;
        [SerializeField, Min(0f)] private float _damper = 4500f;
        [SerializeField, Range(0f, 1f)] private float _targetPosition = 0.5f;

        private void Awake()
        {
            Configure(_frontWheel);
            Configure(_rearWheel);
        }

        private void OnValidate()
        {
            Configure(_frontWheel);
            Configure(_rearWheel);
        }

        private void Configure(WheelCollider wheel)
        {
            if (wheel == null) return;
            JointSpring spring = wheel.suspensionSpring;
            spring.spring = _spring;
            spring.damper = _damper;
            spring.targetPosition = _targetPosition;
            wheel.suspensionSpring = spring;
        }
    }
}