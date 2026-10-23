using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Erzeugt die Ersatz-Geraeusche aus reinem Rechnen - kein Download, keine Dateien.
    /// Sie sind bewusst schlicht und werden von GameAudio nur benutzt, wenn in
    /// Resources/Audio keine eigene Datei mit dem passenden Namen liegt.
    /// </summary>
    public static class ProceduralSounds
    {
        private const int SampleRate = 44100;

        private static AudioClip Create(string name, float[] samples, bool loop = false)
        {
            var clip = AudioClip.Create(name, samples.Length, 1, SampleRate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        /// <summary>Rauschen, das sich ohne Naht wiederholt: viele Sinuswellen mit ganzzahliger Frequenz.</summary>
        private static float[] LoopingNoise(float seconds, float lowHz, float highHz, int parts, float rolloff, int seed)
        {
            int length = Mathf.RoundToInt(seconds * SampleRate);
            var data = new float[length];
            var rng = new System.Random(seed);

            for (int p = 0; p < parts; p++)
            {
                // Ganzzahlige Frequenz bezogen auf die Dauer: nach 'seconds' schliesst sich die Welle genau.
                float hz = Mathf.Round((lowHz + (float)rng.NextDouble() * (highHz - lowHz)) * seconds) / seconds;
                float phase = (float)rng.NextDouble() * Mathf.PI * 2f;
                float amp = 1f / Mathf.Pow(Mathf.Max(1f, hz / lowHz), rolloff);
                float step = Mathf.PI * 2f * hz / SampleRate;

                for (int i = 0; i < length; i++)
                    data[i] += Mathf.Sin(phase + step * i) * amp;
            }

            Normalize(data, 0.8f);
            return data;
        }

        private static void Normalize(float[] data, float peak)
        {
            float max = 0.0001f;
            for (int i = 0; i < data.Length; i++) max = Mathf.Max(max, Mathf.Abs(data[i]));
            float k = peak / max;
            for (int i = 0; i < data.Length; i++) data[i] *= k;
        }

        /// <summary>Tiefes Rollen der Raeder.</summary>
        public static AudioClip Roll()
        {
            return Create("CartRoll(auto)", LoopingNoise(2f, 40f, 520f, 90, 0.9f, 11), true);
        }

        /// <summary>Scheppern des Drahtgitters: unregelmaessige, kurze Metall-Klicks.</summary>
        public static AudioClip Rattle()
        {
            const float seconds = 2f;
            int length = Mathf.RoundToInt(seconds * SampleRate);
            var data = new float[length];
            var rng = new System.Random(23);

            int clicks = 46;
            for (int c = 0; c < clicks; c++)
            {
                int start = rng.Next(0, length);
                float hz = 1800f + (float)rng.NextDouble() * 2600f;
                float amp = 0.25f + (float)rng.NextDouble() * 0.75f;
                int tail = Mathf.RoundToInt(0.035f * SampleRate);

                for (int i = 0; i < tail; i++)
                {
                    float env = Mathf.Exp(-i / (SampleRate * 0.007f));
                    // Modulo: der Ausklang laeuft am Ende in den Anfang hinein, so bleibt die Schleife nahtlos.
                    data[(start + i) % length] += Mathf.Sin(Mathf.PI * 2f * hz * i / SampleRate) * env * amp;
                }
            }

            Normalize(data, 0.7f);
            return Create("CartRattle(auto)", data, true);
        }

        /// <summary>Leises Zischen der brennenden Zuendschnur.</summary>
        public static AudioClip Fuse()
        {
            return Create("Fuse(auto)", LoopingNoise(1.5f, 2500f, 9000f, 120, 0.0f, 5), true);
        }

        /// <summary>Kurzer, dumpfer Schlag.</summary>
        public static AudioClip Bump()
        {
            int length = Mathf.RoundToInt(0.35f * SampleRate);
            var data = new float[length];
            var rng = new System.Random(3);

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float thud = Mathf.Sin(Mathf.PI * 2f * (95f - 40f * t) * t) * Mathf.Exp(-t * 14f);
                float click = ((float)rng.NextDouble() * 2f - 1f) * Mathf.Exp(-t * 90f) * 0.6f;
                data[i] = thud + click;
            }

            Normalize(data, 0.9f);
            return Create("Bump(auto)", data);
        }

        /// <summary>Kurzes, aufsteigendes Federgeraeusch fuer den Sprung.</summary>
        public static AudioClip Jump()
        {
            int length = Mathf.RoundToInt(0.28f * SampleRate);
            var data = new float[length];
            float phase = 0f;

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float hz = 180f + 520f * (t / 0.28f);
                phase += Mathf.PI * 2f * hz / SampleRate;
                data[i] = Mathf.Sin(phase) * Mathf.Exp(-t * 9f) * Mathf.Min(1f, t * 300f);
            }

            Normalize(data, 0.6f);
            return Create("Jump(auto)", data);
        }

        /// <summary>Rauschen, das nach oben "aufgeht": Boost-Feld.</summary>
        public static AudioClip Boost()
        {
            const float seconds = 0.45f;
            int length = Mathf.RoundToInt(seconds * SampleRate);
            var data = new float[length];
            var rng = new System.Random(13);
            float low = 0f;

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float noise = (float)rng.NextDouble() * 2f - 1f;
                low += (noise - low) * Mathf.Lerp(0.04f, 0.45f, t / seconds);
                float env = Mathf.Pow(Mathf.Sin(Mathf.PI * Mathf.Clamp01(t / seconds)), 1.4f);
                data[i] = low * env;
            }

            Normalize(data, 0.7f);
            return Create("Boost(auto)", data);
        }

        /// <summary>Kurzes "Pop" beim Aufheben eines Pakets.</summary>
        public static AudioClip Pickup()
        {
            int length = Mathf.RoundToInt(0.14f * SampleRate);
            var data = new float[length];
            float phase = 0f;

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float hz = 520f + 900f * (t / 0.14f);
                phase += Mathf.PI * 2f * hz / SampleRate;
                data[i] = Mathf.Sin(phase) * Mathf.Exp(-t * 22f) * Mathf.Min(1f, t * 500f);
            }

            Normalize(data, 0.6f);
            return Create("Pickup(auto)", data);
        }

        /// <summary>Dumpfer Summer: falsche Station oder Paket verloren.</summary>
        public static AudioClip Wrong()
        {
            int length = Mathf.RoundToInt(0.32f * SampleRate);
            var data = new float[length];

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float square = Mathf.Sign(Mathf.Sin(Mathf.PI * 2f * 110f * t));
                data[i] = square * Mathf.Exp(-t * 7f) * Mathf.Min(1f, t * 400f);
            }

            Normalize(data, 0.45f);
            return Create("Wrong(auto)", data);
        }

        /// <summary>Drei steigende Glockentoene.</summary>
        public static AudioClip Delivery()
        {
            float[] notes = { 784f, 988f, 1319f };
            int length = Mathf.RoundToInt(1.1f * SampleRate);
            var data = new float[length];

            for (int n = 0; n < notes.Length; n++)
            {
                int start = Mathf.RoundToInt(n * 0.11f * SampleRate);

                for (int i = start; i < length; i++)
                {
                    float t = (float)(i - start) / SampleRate;
                    float env = Mathf.Exp(-t * 4.5f) * Mathf.Min(1f, t * 400f);
                    float tone = Mathf.Sin(Mathf.PI * 2f * notes[n] * t)
                                 + 0.35f * Mathf.Sin(Mathf.PI * 4f * notes[n] * t);
                    data[i] += tone * env;
                }
            }

            Normalize(data, 0.7f);
            return Create("Delivery(auto)", data);
        }

        /// <summary>Kurze Siegerfanfare: aufsteigender Dreiklang, dann ein heller Schlussakkord.</summary>
        public static AudioClip Fanfare()
        {
            float[] run = { 523.25f, 659.25f, 783.99f };
            float[] chord = { 1046.5f, 783.99f, 659.25f };
            int length = Mathf.RoundToInt(2.4f * SampleRate);
            var data = new float[length];

            // Die drei Anlauftoene: kurz und schmetternd.
            for (int n = 0; n < run.Length; n++)
                AddBrassNote(data, run[n], n * 0.15f, 7f);

            // Der Schlussakkord klingt lange aus.
            foreach (float hz in chord)
                AddBrassNote(data, hz, run.Length * 0.15f, 1.5f);

            Normalize(data, 0.7f);
            return Create("Fanfare(auto)", data);
        }

        private static void AddBrassNote(float[] data, float hz, float startSeconds, float decay)
        {
            int start = Mathf.RoundToInt(startSeconds * SampleRate);

            for (int i = start; i < data.Length; i++)
            {
                float t = (float)(i - start) / SampleRate;
                float env = Mathf.Min(1f, t * 200f) * Mathf.Exp(-t * decay);
                float tone = Mathf.Sin(Mathf.PI * 2f * hz * t)
                             + 0.5f * Mathf.Sin(Mathf.PI * 4f * hz * t)
                             + 0.25f * Mathf.Sin(Mathf.PI * 6f * hz * t);
                data[i] += tone * env;
            }
        }

        /// <summary>Kurzes, trockenes Ticken.</summary>
        public static AudioClip Tick()
        {
            int length = Mathf.RoundToInt(0.06f * SampleRate);
            var data = new float[length];

            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                data[i] = Mathf.Sin(Mathf.PI * 2f * 1500f * t) * Mathf.Exp(-t * 120f);
            }

            Normalize(data, 0.6f);
            return Create("BombTick(auto)", data);
        }

        /// <summary>Dumpfer Knall mit Rauschen und einem absinkenden Bass.</summary>
        public static AudioClip Explosion()
        {
            const float seconds = 3.2f;
            int length = Mathf.RoundToInt(seconds * SampleRate);
            var data = new float[length];
            var rng = new System.Random(77);

            float low = 0f; // Tiefpass, wird mit der Zeit dumpfer
            for (int i = 0; i < length; i++)
            {
                float t = (float)i / SampleRate;
                float noise = (float)rng.NextDouble() * 2f - 1f;

                float cutoff = Mathf.Lerp(0.5f, 0.02f, Mathf.Clamp01(t / 1.5f));
                low += (noise - low) * cutoff;

                float boom = Mathf.Sin(Mathf.PI * 2f * (70f * Mathf.Exp(-t * 0.9f) + 18f) * t);
                float env = Mathf.Exp(-t * 1.6f) * Mathf.Min(1f, t * 600f);

                data[i] = (low * 1.8f + boom * 0.9f) * env;
            }

            Normalize(data, 0.95f);
            return Create("Explosion(auto)", data);
        }
    }
}
