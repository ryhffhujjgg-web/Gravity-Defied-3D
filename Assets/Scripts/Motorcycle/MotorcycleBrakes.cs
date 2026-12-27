using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    public sealed class MotorcycleBrakes : MonoBehaviour
    {
        [SerializeField] private WheelCollider _frontWheel;
        [SerializeField] private WheelCollider _rearWheel;
        [SerializeField, Min(0f)] private float _maximumBrakeTorque = 1800f;
        [SerializeField, Range(0f, 1f)] private float _frontBrakeShare = 0.65f;

        public void Apply(float brake)
        {
            float amount = Mathf.Clamp01(brake);
            float frontTorque = _maximumBrakeTorque * amount * _frontBrakeShare;
            float rearTorque = _maximumBrakeTorque * amount * (1f - _frontBrakeShare);

            if (_frontWheel != null) _frontWheel.brakeTorque = frontTorque;
            if (_rearWheel != null) _rearWheel.brakeTorque = rearTorque;
        }

        public void Release()
        {
            Apply(0f);
        }
    }
}