using UnityEngine;

namespace Gameplay.Motorcycle
{
    /// <summary>
    /// Keeps wheel meshes aligned with WheelCollider suspension and rotation.
    /// The visual transforms must not contain colliders or rigidbodies.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class MotorcycleWheelVisuals : MonoBehaviour
    {
        [SerializeField] private WheelCollider _frontCollider;
        [SerializeField] private Transform _frontVisual;
        [SerializeField] private WheelCollider _rearCollider;
        [SerializeField] private Transform _rearVisual;
        [SerializeField] private Vector3 _visualRotationOffset;

        private void LateUpdate()
        {
            Sync(_frontCollider, _frontVisual);
            Sync(_rearCollider, _rearVisual);
        }

        private void Sync(WheelCollider wheel, Transform visual)
        {
            if (wheel == null || visual == null) return;

            wheel.GetWorldPose(out Vector3 position, out Quaternion rotation);
            visual.SetPositionAndRotation(
                position,
                rotation * Quaternion.Euler(_visualRotationOffset));
        }
    }
}