using UnityEngine;

namespace Gameplay.Motorcycle
{
    /// <summary>Lightweight follow camera for the generated physics test scene.</summary>
    public sealed class MotorcycleTestCamera : MonoBehaviour
    {
        [SerializeField] private Transform _target;
        [SerializeField] private Vector3 _offset = new Vector3(6f, 3.2f, -7f);
        [SerializeField, Min(0.01f)] private float _positionSharpness = 5f;
        [SerializeField, Min(0.01f)] private float _lookHeight = 0.65f;

        private void LateUpdate()
        {
            if (_target == null) return;

            Vector3 desiredPosition = _target.TransformPoint(_offset);
            float blend = 1f - Mathf.Exp(-_positionSharpness * Time.deltaTime);
            transform.position = Vector3.Lerp(transform.position, desiredPosition, blend);

            Vector3 lookPoint = _target.position + Vector3.up * _lookHeight;
            Vector3 direction = lookPoint - transform.position;
            if (direction.sqrMagnitude > 0.001f)
            {
                Quaternion desiredRotation = Quaternion.LookRotation(direction.normalized, Vector3.up);
                transform.rotation = Quaternion.Slerp(transform.rotation, desiredRotation, blend);
            }
        }

        public void SetTarget(Transform target)
        {
            _target = target;
        }
    }
}