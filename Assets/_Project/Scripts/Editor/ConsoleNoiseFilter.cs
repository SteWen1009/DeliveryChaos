using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Blendet eine bekannte, harmlose Fehlermeldung des URP-Pakets aus der Konsole aus:
    ///   "Host type is not matching any asset type at Path Packages/com.unity.render-pipelines..."
    /// Sie stammt aus dem Paket (Unity 6.3 / URP 17.3), tritt schon bei einem leeren Projekt auf,
    /// betrifft nur zwei Paket-Dateien (AutodeskInteractive.shadergraph, TraceVirtualOffset.urtshader)
    /// und hat keine Auswirkung auf das Spiel. Alle anderen Meldungen laufen unveraendert durch.
    ///
    /// Zum Abschalten: diese Datei loeschen.
    /// </summary>
    [InitializeOnLoad]
    public static class ConsoleNoiseFilter
    {
        private const string Noise = "Host type is not matching any asset type at Path Packages/com.unity.render-pipelines";

        static ConsoleNoiseFilter()
        {
            // Nach jedem Domain Reload neu einhaengen, aber nicht doppelt.
            if (Debug.unityLogger.logHandler is FilteringHandler) return;
            Debug.unityLogger.logHandler = new FilteringHandler(Debug.unityLogger.logHandler);
        }

        private class FilteringHandler : ILogHandler
        {
            private readonly ILogHandler _inner;

            public FilteringHandler(ILogHandler inner)
            {
                _inner = inner;
            }

            public void LogFormat(LogType logType, Object context, string format, params object[] args)
            {
                if (logType == LogType.Error && IsNoise(format, args)) return;
                _inner.LogFormat(logType, context, format, args);
            }

            public void LogException(System.Exception exception, Object context)
            {
                _inner.LogException(exception, context);
            }

            private static bool IsNoise(string format, object[] args)
            {
                // Debug.LogError(text) kommt als Format "{0}" mit dem Text als erstem Argument an.
                if (args != null && args.Length > 0 && args[0] is string text)
                    return text.StartsWith(Noise, System.StringComparison.Ordinal);

                return format != null && format.StartsWith(Noise, System.StringComparison.Ordinal);
            }
        }
    }
}
