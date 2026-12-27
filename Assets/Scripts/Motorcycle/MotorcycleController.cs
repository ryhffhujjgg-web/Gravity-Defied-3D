using System;
using Inputs;
using UnityEngine;

namespace Gameplay.Motorcycle
{
    [DisallowMultipleComponent]
    [RequireComponent(typeof(Rigidbody))]
    public sealed class MotorcycleController : MonoBehaviour, IVehicle
    {
        [Header("Wheels")]
        [SerializeField] private WheelCollider _frontWheel;
        [SerializeField] private WheelCollider _rearWheel;

        [Header("Physics modules")]
        [SerializeField] private MotorcycleDrive _drive;
        [SerializeField] private MotorcycleBrakes _brakes;
        [SerializeField] private MotorcycleSteering _steering;
        [SerializeField] private MotorcycleBalance _balance;
        [SerializeField] private MotorcycleAirControl _airControl;
        [SerializeField] private Vector3 _centerOfMassOffset = new Vector3(0f, -0.35f, 0f);

        [Header("Input")]
        [Tooltip("Optional local provider for isolated test scenes. If empty, the game ServiceLocator provider is used.")]
        [SerializeField] private MonoBehaviour _inputProviderComponent;

        private Rigidbody _body;
        private IBikeInputProvider _inputProvider;
        private VehicleInputCommand _input;
        private bool _interactable = true;
        private bool _wasGrounded;
        private float _airtime;
        private float _acceleration;
        private float _lastForwardSpeed;

        public event Action Landed;

        private void Awake()
        {
            _body = GetComponent<Rigidbody>();
            _body.maxAngularVelocity = 12f;
            _body.centerOfMass += _centerOfMassOffset;

            if (_drive == null) _drive = GetComponent<MotorcycleDrive>();
            if (_brakes == null) _brakes = GetComponent<MotorcycleBrakes>();
            if (_steering == null) _steering = GetComponent<MotorcycleSteering>();
            if (_balance == null) _balance = GetComponent<MotorcycleBalance>();
            if (_airControl == null) _airControl = GetComponent<MotorcycleAirControl>();

            if (_inputProviderComponent != null)
                _inputProvider = _inputProviderComponent as IBikeInputProvider;

            if (_inputProvider == null && ServiceLocator.Singletron != null)
                _inputProvider = ServiceLocator.InputProvider;

            if (_inputProvider == null)
                Debug.LogError("MotorcycleController: no IBikeInputProvider assigned and no active ServiceLocator.", this);

            _wasGrounded = IsGrounded();
        }

        private void Update()
        {
            if (!_interactable || _inputProvider == null) return;

            InputValues legacy = _inputProvider.GetCurrentInput(transform);
            _input = VehicleInputCommand.FromBikeInput(legacy);

            bool grounded = IsGrounded();
            if (grounded)
            {
                if (!_wasGrounded) Landed?.Invoke();
                _airtime = 0f;
            }
            else
            {
                _airtime += Time.deltaTime;
            }

            _wasGrounded = grounded;
        }

        private void FixedUpdate()
        {
            if (!_interactable)
            {
                _drive?.Apply(0f, false);
                _brakes?.Release();
                return;
            }

            float speedKph = _body.velocity.magnitude * 3.6f;
            bool grounded = IsGrounded();

            _drive?.Apply(_input.Throttle * (1f - _input.Brake), _input.Boost && _input.Brake < 0.01f);
            _brakes?.Apply(_input.Brake);
            _steering?.Apply(_input.Steer, speedKph);
            _balance?.Apply(_input.Steer, speedKph, grounded);
            _airControl?.Apply(_input, grounded);

            float forwardSpeed = Vector3.Dot(_body.velocity, transform.forward);
            _acceleration = (forwardSpeed - _lastForwardSpeed) / Time.fixedDeltaTime;
            _lastForwardSpeed = forwardSpeed;
        }

        private bool IsGrounded()
        {
            return (_frontWheel != null && _frontWheel.isGrounded)
                || (_rearWheel != null && _rearWheel.isGrounded);
        }

        public float GetCurrentSpeed() => _body != null ? _body.velocity.magnitude : 0f;
        public float GetAcceleration() => _acceleration;
        public float GetTorqueY() => _drive != null ? _drive.GetTorque() : 0f;
        public void SetInteractable(bool enabled) => _interactable = enabled;
        public bool IsAirborne() => !IsGrounded();
        public float GetAirtimeSeconds() => _airtime;
        public Vector3 GetCurrentVelocity() => _body != null ? _body.velocity : Vector3.zero;
    }
}