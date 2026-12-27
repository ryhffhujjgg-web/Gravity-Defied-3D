using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

public static class GravityDefiedAndroidBuild
{
    private const string OutputPath = "Build/Android/GravityDefied3D.apk";

    public static void PerformAndroidBuild()
    {
        Debug.Log("[GravityDefied3D] Preparing Android build.");

        var scenes = EditorBuildSettings.scenes
            .Where(scene => scene.enabled)
            .Select(scene => scene.path)
            .ToArray();

        if (scenes.Length == 0)
            throw new Exception("No enabled scenes are configured in Build Settings.");

        foreach (var scene in scenes)
        {
            if (!File.Exists(scene))
                throw new FileNotFoundException("Build scene is missing: " + scene);
        }

        EditorUserBuildSettings.SwitchActiveBuildTarget(
            BuildTargetGroup.Android, BuildTarget.Android);

        PlayerSettings.companyName = "Gravity Defied 3D";
        PlayerSettings.productName = "Gravity Defied 3D";
        PlayerSettings.SetApplicationIdentifier(
            BuildTargetGroup.Android, "com.gravitydefied.game");
        PlayerSettings.defaultScreenOrientation = UIOrientation.LandscapeLeft;

        // A CI runner has no access to the original developer keystore.
        // Use Unity's debug signing for this installable test build.
        PlayerSettings.Android.useCustomKeystore = false;
        PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel26;
        PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
        PlayerSettings.SetScriptingBackend(
            BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);

        Directory.CreateDirectory(Path.GetDirectoryName(OutputPath));

        var options = new BuildPlayerOptions
        {
            scenes = scenes,
            locationPathName = OutputPath,
            target = BuildTarget.Android,
            options = BuildOptions.None
        };

        BuildReport report = BuildPipeline.BuildPlayer(options);
        if (report.summary.result != BuildResult.Succeeded)
        {
            throw new Exception(
                "Android build failed: " + report.summary.result +
                ", errors: " + report.summary.totalErrors);
        }

        Debug.Log("[GravityDefied3D] APK created: " + OutputPath +
                  " (" + report.summary.totalSize + " bytes)");
    }
}
