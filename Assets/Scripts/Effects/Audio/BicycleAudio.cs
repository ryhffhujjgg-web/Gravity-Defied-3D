using Gameplay;
using Misc;
using Pausing;
using UnityEngine;

namespace Effects.Audio
{
    public class BicycleAudio : MonoBehaviour, IPausable
    {
        [SerializeField] private AudioSource _tyresAudioSource;
        [SerializeField] private AudioSource _windAudioSource;
        [SerializeField] private AudioSource _brakesAudioSource;
        [SerializeField] private AudioSource _fallAudioSource;
        [SerializeField] private GameObject _bicycleGameobject;
        private AudioSource[] _audioSources;
        private IVehicle _vehicle;

        private void Awake()
        {
            _audioSources = transform.GetComponentsInChildren<AudioSource>();
            _vehicle = _bicycleGameobject.GetComponent<IVehicle>();
        }

        private void Start()
        {
            ServiceLocator.Player.Died += OnPlayerDied;
            _vehicle.Landed += OnPlayerLanded;
            foreach (AudioSource audioSource in _audioSources)
            {
                audioSource.volume = 0;
            }
        }

        private void Update()
        {
            if (_vehicle.IsAirborne())
            {
                _tyresAudioSource.volume = 0f;
            }
            else
            {
                _tyresAudioSource.volume = EaseFunctions.EaseInCirc(_vehicle.GetCurrentSpeed() / 20f);
            }
            _windAudioSource.volume = EaseFunctions.InOutQuad((_vehicle.GetAirtimeSeconds() / 2f).Remap(0,1,0,0.5f));
        }

        private void OnDestroy()
        {
            ServiceLocator.Player.Died -= OnPlayerDied;
            _vehicle.Landed -= OnPlayerLanded;
        }

        private void OnPlayerDied()
        {
            Destroy(gameObject);
        }
        
        private void OnPlayerLanded()
        {
            if(_vehicle.IsAirborne() 
               || _fallAudioSource.isPlaying
               || Mathf.Abs(_vehicle.GetCurrentVelocity().y) > 0.5f) return;
            _fallAudioSource.volume = 0.15f;
            _fallAudioSource.Play();
        }

        public void Pause()
        {
            foreach (AudioSource audioSource in _audioSources)
            {
                audioSource.Pause();
            }
            _tyresAudioSource.Pause();
        }

        public void Continue()
        {
            foreach (AudioSource audioSource in _audioSources)
            {
                audioSource.Play();
            }
        }
    }
}