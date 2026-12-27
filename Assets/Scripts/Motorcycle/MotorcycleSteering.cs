using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    public sealed class MotorcycleSteering : MonoBehaviour
    {
        [SerializeField] private WheelCollider _frontWheel;
        [SerializeField, Range(1f, 60f)] private float _maximumSteerAngle = 32f;
        [SerializeField, Min(0f)] private float _highSpeedSteerReduction = 0.65f;
        [SerializeField, Min(1f)] private float _speedForFullReductionKph = 90f;

        public void Apply(float steer, float speedKph)
        {
            if (_frontWheel == null) return;
            float speed01 = Mathf.Clamp01(Mathf.Abs(speedKph) / _speedForFullReductionKph);
            float reduction = 1f - _highSpeedSteerReduction * speed01;
            _frontWheel.steerAngle = Mathf.Clamp(steer, -1f, 1f) * _maximumSteerAngle * reduction;
        }
    }
}