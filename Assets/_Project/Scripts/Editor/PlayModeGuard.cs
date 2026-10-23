using System;
using System.Reflection;
using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Verhindert, dass der Play Mode dauernd von selbst pausiert.
    ///
    /// Hintergrund: Die Console-Option "Error Pause" pausiert das Spiel, sobald ein
    /// Fehler geloggt wird. Das URP-Package dieses Unity-Builds loggt bei jedem
    /// Neuaufbau der Render-Pipeline zwei Fehler ("Host type is not matching any
    /// asset type") – und zwar immer wieder, nicht nur beim Start. Dadurch stand das
    /// Spiel praktisch permanent still: Tastendrücke kamen an, wurden aber nie
    /// verarbeitet, weil Update() pausiert nicht läuft.
    ///
    /// Deshalb wird die Pause während des gesamten Play Mode zurückgesetzt, nicht nur
    /// in den ersten Frames. Nebenwirkung: Unitys Pause-Button funktioniert in diesem
    /// Projekt nicht mehr. Wer ihn braucht, setzt <see cref="Enabled"/> auf false
    /// oder deaktiviert dieses Skript.
    /// </summary>
    [InitializeOnLoad]
    public static class PlayModeGuard
    {
        /// <summary>Zentraler Schalter, falls das Pausieren doch mal gebraucht wird.</summary>
        public static bool Enabled = true;

        static PlayModeGuard()
        {
            TryDisableErrorPause();

            EditorApplication.playModeStateChanged -= HandlePlayModeChanged;
            EditorApplication.playModeStateChanged += HandlePlayModeChanged;
        }

        private static void HandlePlayModeChanged(PlayModeStateChange change)
        {
            switch (change)
            {
                case PlayModeStateChange.EnteredPlayMode:
                    TryDisableErrorPause();
                    EditorApplication.update -= KeepRunning;
                    EditorApplication.update += KeepRunning;
                    break;

                case PlayModeStateChange.ExitingPlayMode:
                    EditorApplication.update -= KeepRunning;
                    break;
            }
        }

        private static void KeepRunning()
        {
            if (!Enabled) return;

            if (EditorApplication.isPaused)
                EditorApplication.isPaused = false;
        }

        /// <summary>
        /// Schaltet "Error Pause" ab. Die Option sitzt in UnityEditor.ConsoleWindow,
        /// das internal ist – daher der Zugriff per Reflection.
        /// </summary>
        private static void TryDisableErrorPause()
        {
            try
            {
                var consoleWindow = typeof(EditorWindow).Assembly.GetType("UnityEditor.ConsoleWindow");
                var setter = consoleWindow?.GetMethod(
                    "SetConsoleErrorPause",
                    BindingFlags.Static | BindingFlags.NonPublic | BindingFlags.Public);

                setter?.Invoke(null, new object[] { false });
            }
            catch (Exception e)
            {
                Debug.LogWarning("[PlayModeGuard] Error Pause konnte nicht abgeschaltet werden: " + e.Message);
            }
        }
    }
}
