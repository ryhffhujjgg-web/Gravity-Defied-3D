# Gravity Defied 3D

Android-focused 3D motorcycle trial game project, currently based on the open-source BikeGame Unity project while its gameplay and vehicle systems are being adapted.

## Current foundation

- Unity 2021.3.5f1
- Universal Render Pipeline 12.1.7
- Android build target configured for ARM64 and landscape
- Existing career/menu/garage/level flow and checkpoint-based gameplay
- Existing virtual joystick steering and acceleration input
- Runtime touch buttons for brake and boost on Android/iOS

## Mobile controls

During gameplay, steering and acceleration use the existing on-screen joystick. Two additional hold controls are created at runtime:

- **BRAKE**: holds the brake action while the finger is on the control.
- **BOOST**: holds the sprint action while the finger is on the control.

The touch buttons are attached to the existing gameplay controls CanvasGroup, so they fade and disable with the rest of the gameplay controls. Pointer-up, pointer-exit, and component disable all release the held action to prevent stuck input.

## Build

The GitHub Actions workflow is at `.github/workflows/android-apk.yml`. It uses GameCI with Unity 2021.3.5f1 and produces `Build/Android/GravityDefied3D.apk`.

Repository Actions secrets required by GameCI:

- `UNITY_LICENSE`: Unity Personal .ulf license contents
- `UNITY_EMAIL`: Unity account email
- `UNITY_PASSWORD`: Unity account password

Do not commit credentials or send them in chat. The Unity license must be activated through Unity Hub on a supported desktop device before the cloud build can run.

## Known adaptation work

The current source game is a bicycle trial game, not yet a motorcycle game. Vehicle physics, rider animation, vehicle models, camera tuning, level art, and mobile performance still need dedicated adaptation and in-device testing. Some FBX files from the third-party Skybox Extended Demo folder were absent from the source import; their references must be checked before those assets are reused.

## License

See [LICENSE](LICENSE). Third-party assets may have separate license terms; check their individual notices before redistribution.
