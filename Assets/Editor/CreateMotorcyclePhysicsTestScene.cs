using Gameplay.Motorcycle;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

public static class CreateMotorcyclePhysicsTestScene
{
    [MenuItem("Gravity Defied 3D/Create Motorcycle Physics Test Scene")]
    public static void Create()
    {
        Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

        GameObject ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
        ground.name = "Test Ground";
        ground.transform.position = Vector3.zero;
        ground.transform.localScale = new Vector3(8f, 1f, 8f);

        GameObject ramp = GameObject.CreatePrimitive(PrimitiveType.Cube);
        ramp.name = "Low Test Ramp";
        ramp.transform.position = new Vector3(0f, 0.22f, 8f);
        ramp.transform.localScale = new Vector3(3.5f, 0.35f, 5f);
        ramp.transform.rotation = Quaternion.Euler(-9f, 0f, 0f);

        GameObject chassis = new GameObject("Motorcycle Prototype");
        chassis.transform.position = new Vector3(0f, 1.15f, 0f);

        Rigidbody body = chassis.AddComponent<Rigidbody>();
        body.mass = 180f;
        body.drag = 0.02f;
        body.angularDrag = 0.8f;
        body.interpolation = RigidbodyInterpolation.Interpolate;
        body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;

        GameObject frame = GameObject.CreatePrimitive(PrimitiveType.Cube);
        frame.name = "Chassis Visual";
        frame.transform.SetParent(chassis.transform, false);
        frame.transform.localPosition = new Vector3(0f, 0.05f, 0f);
        frame.transform.localScale = new Vector3(0.34f, 0.34f, 1.25f);
        Object.DestroyImmediate(frame.GetComponent<Collider>());

        BoxCollider chassisCollider = chassis.AddComponent<BoxCollider>();
        chassisCollider.center = new Vector3(0f, 0.02f, 0f);
        chassisCollider.size = new Vector3(0.42f, 0.42f, 1.35f);

        CreateMotorcycleVisuals(chassis.transform);

        WheelCollider frontWheel = CreateWheelCollider(chassis.transform, "Front WheelCollider", new Vector3(0f, -0.48f, 1.05f));
        WheelCollider rearWheel = CreateWheelCollider(chassis.transform, "Rear WheelCollider", new Vector3(0f, -0.48f, -1.05f));
        Transform frontVisual = CreateWheelVisual(chassis.transform, "Front Wheel Visual", new Vector3(0f, -0.48f, 1.05f));
        Transform rearVisual = CreateWheelVisual(chassis.transform, "Rear Wheel Visual", new Vector3(0f, -0.48f, -1.05f));

        MotorcycleWheelVisuals wheelVisuals = chassis.AddComponent<MotorcycleWheelVisuals>();
        Set(wheelVisuals, "_frontCollider", frontWheel);
        Set(wheelVisuals, "_frontVisual", frontVisual);
        Set(wheelVisuals, "_rearCollider", rearWheel);
        Set(wheelVisuals, "_rearVisual", rearVisual);
        Set(wheelVisuals, "_visualRotationOffset", new Vector3(0f, 0f, 90f));

        MotorcycleDrive drive = chassis.AddComponent<MotorcycleDrive>();
        MotorcycleBrakes brakes = chassis.AddComponent<MotorcycleBrakes>();
        MotorcycleSteering steering = chassis.AddComponent<MotorcycleSteering>();
        MotorcycleBalance balance = chassis.AddComponent<MotorcycleBalance>();
        MotorcycleAirControl airControl = chassis.AddComponent<MotorcycleAirControl>();
        MotorcycleSuspension suspension = chassis.AddComponent<MotorcycleSuspension>();
        MotorcyclePrototypeInputProvider input = chassis.AddComponent<MotorcyclePrototypeInputProvider>();
        MotorcycleController controller = chassis.AddComponent<MotorcycleController>();

        Set(drive, "_rearWheel", rearWheel);
        Set(brakes, "_frontWheel", frontWheel);
        Set(brakes, "_rearWheel", rearWheel);
        Set(steering, "_frontWheel", frontWheel);
        Set(balance, "_body", body);
        Set(airControl, "_body", body);
        Set(controller, "_airControl", airControl);
        Set(suspension, "_frontWheel", frontWheel);
        Set(suspension, "_rearWheel", rearWheel);
        Set(controller, "_frontWheel", frontWheel);
        Set(controller, "_rearWheel", rearWheel);
        Set(controller, "_drive", drive);
        Set(controller, "_brakes", brakes);
        Set(controller, "_steering", steering);
        Set(controller, "_balance", balance);
        Set(controller, "_inputProviderComponent", input);

        GameObject cameraObject = new GameObject("Test Camera");
        Camera camera = cameraObject.AddComponent<Camera>();
        cameraObject.tag = "MainCamera";
        cameraObject.transform.position = new Vector3(7f, 5f, -8f);
        cameraObject.transform.rotation = Quaternion.LookRotation(new Vector3(0f, 0.8f, 1f));
        camera.fieldOfView = 60f;
        MotorcycleTestCamera followCamera = cameraObject.AddComponent<MotorcycleTestCamera>();
        Set(followCamera, "_target", chassis.transform);

        GameObject lightObject = new GameObject("Directional Light");
        Light light = lightObject.AddComponent<Light>();
        light.type = LightType.Directional;
        light.intensity = 1.2f;
        lightObject.transform.rotation = Quaternion.Euler(50f, -30f, 0f);

        string path = "Assets/Scenes/MotorcyclePhysicsTest.unity";
        EditorSceneManager.SaveScene(scene, path);
        AssetDatabase.SaveAssets();
        Debug.Log("Created Motorcycle Physics Test Scene at " + path +
                  ". Play with W/S, A/D, Space (brake), Left Shift (boost).");
    }


    private static void CreateMotorcycleVisuals(Transform root)
    {
        CreatePart(root, "Fuel Tank", PrimitiveType.Sphere, new Vector3(0f, 0.28f, 0.28f), new Vector3(0.42f, 0.34f, 0.62f), new Color(0.78f, 0.12f, 0.08f));
        CreatePart(root, "Seat", PrimitiveType.Cube, new Vector3(0f, 0.29f, -0.38f), new Vector3(0.34f, 0.12f, 0.62f), new Color(0.08f, 0.08f, 0.09f));
        CreatePart(root, "Engine", PrimitiveType.Cube, new Vector3(0f, -0.12f, -0.05f), new Vector3(0.42f, 0.42f, 0.48f), new Color(0.22f, 0.23f, 0.25f));
        CreatePart(root, "Front Fork Left", PrimitiveType.Cylinder, new Vector3(-0.12f, -0.16f, 0.78f), new Vector3(0.055f, 0.52f, 0.055f), new Color(0.72f, 0.72f, 0.74f), Quaternion.Euler(12f, 0f, 0f));
        CreatePart(root, "Front Fork Right", PrimitiveType.Cylinder, new Vector3(0.12f, -0.16f, 0.78f), new Vector3(0.055f, 0.52f, 0.055f), new Color(0.72f, 0.72f, 0.74f), Quaternion.Euler(12f, 0f, 0f));
        CreatePart(root, "Rear Swingarm Left", PrimitiveType.Cube, new Vector3(-0.16f, -0.31f, -0.57f), new Vector3(0.07f, 0.09f, 0.92f), new Color(0.16f, 0.17f, 0.19f), Quaternion.Euler(-7f, 0f, 0f));
        CreatePart(root, "Rear Swingarm Right", PrimitiveType.Cube, new Vector3(0.16f, -0.31f, -0.57f), new Vector3(0.07f, 0.09f, 0.92f), new Color(0.16f, 0.17f, 0.19f), Quaternion.Euler(-7f, 0f, 0f));
        CreatePart(root, "Exhaust", PrimitiveType.Cylinder, new Vector3(0.24f, -0.08f, -0.38f), new Vector3(0.075f, 0.42f, 0.075f), new Color(0.42f, 0.43f, 0.45f), Quaternion.Euler(78f, 0f, 0f));
        CreatePart(root, "Handlebar", PrimitiveType.Cylinder, new Vector3(0f, 0.43f, 0.72f), new Vector3(0.045f, 0.48f, 0.045f), new Color(0.12f, 0.12f, 0.13f), Quaternion.Euler(0f, 0f, 90f));
        CreatePart(root, "Rider Torso", PrimitiveType.Capsule, new Vector3(0f, 0.63f, -0.12f), new Vector3(0.28f, 0.48f, 0.24f), new Color(0.08f, 0.18f, 0.32f), Quaternion.Euler(-22f, 0f, 0f));
        CreatePart(root, "Rider Helmet", PrimitiveType.Sphere, new Vector3(0f, 0.91f, 0.34f), new Vector3(0.28f, 0.28f, 0.28f), new Color(0.92f, 0.58f, 0.06f));
        CreatePart(root, "Rider Left Arm", PrimitiveType.Capsule, new Vector3(-0.2f, 0.49f, 0.34f), new Vector3(0.11f, 0.34f, 0.11f), new Color(0.08f, 0.18f, 0.32f), Quaternion.Euler(-48f, 0f, -24f));
        CreatePart(root, "Rider Right Arm", PrimitiveType.Capsule, new Vector3(0.2f, 0.49f, 0.34f), new Vector3(0.11f, 0.34f, 0.11f), new Color(0.08f, 0.18f, 0.32f), Quaternion.Euler(-48f, 0f, 24f));
    }

    private static GameObject CreatePart(Transform parent, string name, PrimitiveType primitive, Vector3 localPosition, Vector3 localScale, Color color, Quaternion? localRotation = null)
    {
        GameObject part = GameObject.CreatePrimitive(primitive);
        part.name = name;
        part.transform.SetParent(parent, false);
        part.transform.localPosition = localPosition;
        part.transform.localScale = localScale;
        if (localRotation.HasValue) part.transform.localRotation = localRotation.Value;
        Collider collider = part.GetComponent<Collider>();
        if (collider != null) Object.DestroyImmediate(collider);
        Renderer renderer = part.GetComponent<Renderer>();
        if (renderer != null) renderer.material.color = color;
        return part;
    }

    private static WheelCollider CreateWheelCollider(Transform parent, string name, Vector3 localPosition)
    {
        GameObject wheelObject = new GameObject(name);
        wheelObject.transform.SetParent(parent, false);
        wheelObject.transform.localPosition = localPosition;
        WheelCollider wheel = wheelObject.AddComponent<WheelCollider>();
        wheel.radius = 0.36f;
        wheel.mass = 18f;
        wheel.suspensionDistance = 0.18f;
        wheel.forceAppPointDistance = 0.1f;
        wheel.wheelDampingRate = 0.35f;
        JointSpring spring = wheel.suspensionSpring;
        spring.spring = 35000f;
        spring.damper = 4500f;
        spring.targetPosition = 0.5f;
        wheel.suspensionSpring = spring;
        return wheel;
    }

    private static Transform CreateWheelVisual(Transform parent, string name, Vector3 localPosition)
    {
        GameObject wheel = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
        wheel.name = name;
        wheel.transform.SetParent(parent, false);
        wheel.transform.localPosition = localPosition;
        wheel.transform.localRotation = Quaternion.Euler(0f, 0f, 90f);
        wheel.transform.localScale = new Vector3(0.18f, 0.36f, 0.36f);
        Object.DestroyImmediate(wheel.GetComponent<Collider>());
        return wheel.transform;
    }

    private static void Set(Object target, string property, Object value)
    {
        SerializedObject serialized = new SerializedObject(target);
        serialized.FindProperty(property).objectReferenceValue = value;
        serialized.ApplyModifiedPropertiesWithoutUndo();
    }
}