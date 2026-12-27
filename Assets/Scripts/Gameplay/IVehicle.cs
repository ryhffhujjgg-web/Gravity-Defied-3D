using System;
using UnityEngine;

namespace Gameplay
{
    /// <summary>
    /// Vehicle-neutral runtime contract consumed by HUD, audio and gameplay systems.
    /// Implementations may represent a bicycle, motorcycle or another rideable vehicle.
    /// </summary>
    public interface IVehicle
    {
        event Action Landed;

        float GetCurrentSpeed();
        float GetAcceleration();
        float GetTorqueY();
        void SetInteractable(bool enabled);
        bool IsAirborne();
        float GetAirtimeSeconds();
        Vector3 GetCurrentVelocity();
    }
}