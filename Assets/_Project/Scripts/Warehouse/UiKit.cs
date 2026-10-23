using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Gemeinsame Stile und Zeichenhelfer fuer die Lagerhallen-Oberflaeche (OnGUI): abgerundete
    /// Buttons, Karten, Schatten-Text, Pfeil. Texturen werden einmalig im Code erzeugt.
    /// </summary>
    public static class UiKit
    {
        public static readonly Color Accent = new Color(0.45f, 0.82f, 1f);
        public static readonly Color Navy = new Color(0.04f, 0.06f, 0.10f);
        public static readonly Color Gold = new Color(1f, 0.82f, 0.25f);

        public static GUIStyle Title, Big, Heading, Body, BodyCenter, Small, Button, ButtonSelected, Chip, Panel, Number;
        public static Texture2D Vignette, Arrow, RoundDark, RoundAccent, RoundPanel, RoundChip;

        private static bool _ready;

        public static void Ensure()
        {
            if (_ready && Title != null) return;
            _ready = true;

            RoundDark = RoundedRect(new Color(0.07f, 0.10f, 0.15f, 0.84f), new Color(1f, 1f, 1f, 0.16f));
            RoundAccent = RoundedRect(Accent, new Color(1f, 1f, 1f, 0.55f));
            RoundPanel = RoundedRect(new Color(0.05f, 0.07f, 0.11f, 0.82f), new Color(1f, 1f, 1f, 0.12f));
            RoundChip = RoundedRect(new Color(1f, 1f, 1f, 0.14f), new Color(1f, 1f, 1f, 0.24f), 32, 8);
            Vignette = CreateVignette();
            Arrow = CreateArrow();

            Title = Label(104, FontStyle.Bold, TextAnchor.MiddleCenter);
            Big = Label(34, FontStyle.Bold, TextAnchor.MiddleCenter);
            Heading = Label(22, FontStyle.Bold, TextAnchor.MiddleLeft);
            Body = Label(20, FontStyle.Normal, TextAnchor.MiddleLeft);
            BodyCenter = Label(21, FontStyle.Normal, TextAnchor.MiddleCenter);
            Small = Label(15, FontStyle.Normal, TextAnchor.MiddleCenter);
            Number = Label(40, FontStyle.Bold, TextAnchor.MiddleCenter);

            Chip = new GUIStyle(GUI.skin.label)
            {
                fontSize = 17,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter,
                wordWrap = false,
                border = new RectOffset(10, 10, 10, 10)
            };
            Chip.normal.background = RoundChip;
            Chip.normal.textColor = Color.white;

            Panel = new GUIStyle { border = new RectOffset(16, 16, 16, 16) };
            Panel.normal.background = RoundPanel;

            Button = MakeButton(RoundDark, Color.white);
            ButtonSelected = MakeButton(RoundAccent, new Color(0.04f, 0.08f, 0.14f));
        }

        private static GUIStyle Label(int size, FontStyle fontStyle, TextAnchor anchor)
        {
            var style = new GUIStyle(GUI.skin.label)
            {
                fontSize = size,
                fontStyle = fontStyle,
                alignment = anchor,
                wordWrap = false
            };
            style.normal.textColor = Color.white;
            return style;
        }

        private static GUIStyle MakeButton(Texture2D background, Color text)
        {
            var style = new GUIStyle(GUI.skin.button)
            {
                fontSize = 25,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter,
                border = new RectOffset(16, 16, 16, 16)
            };

            style.normal.background = background;
            style.hover.background = background;
            style.active.background = background;
            style.focused.background = background;
            style.normal.textColor = text;
            style.hover.textColor = text;
            style.active.textColor = text;
            style.focused.textColor = text;
            return style;
        }

        // --- Zeichenhelfer ---

        /// <summary>Hellere Variante einer Farbe - dunkle Farben (Rot, Blau) sind auf dunklem Grund schlecht lesbar.</summary>
        public static Color Light(Color color)
        {
            return Color.Lerp(color, Color.white, 0.42f);
        }

        public static void Tint(Color color, float fade = 1f)
        {
            GUI.color = new Color(color.r, color.g, color.b, color.a * fade);
        }

        public static void Fill(Rect rect, Color color)
        {
            Color previous = GUI.color;
            GUI.color = color;
            GUI.DrawTexture(rect, Texture2D.whiteTexture);
            GUI.color = previous;
        }

        public static void Shadowed(Rect rect, string text, GUIStyle style, Color color, float fade = 1f)
        {
            Tint(new Color(0f, 0f, 0f, 0.6f), fade);
            GUI.Label(new Rect(rect.x + 3f, rect.y + 4f, rect.width, rect.height), text, style);
            Tint(color, fade);
            GUI.Label(rect, text, style);
        }

        public static void Card(Rect rect, float fade = 1f)
        {
            Tint(Color.white, fade);
            GUI.Box(rect, GUIContent.none, Panel);
        }

        public static bool DrawButton(Rect rect, string text, bool selected, float fade = 1f)
        {
            Tint(Color.white, fade);
            return GUI.Button(rect, text, selected ? ButtonSelected : Button);
        }

        // --- Texturen ---

        private static Texture2D RoundedRect(Color fill, Color border, int size = 48, int radius = 16)
        {
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            float half = size * 0.5f;

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float dx = Mathf.Abs(x + 0.5f - half) - (half - radius);
                    float dy = Mathf.Abs(y + 0.5f - half) - (half - radius);
                    float outside = new Vector2(Mathf.Max(dx, 0f), Mathf.Max(dy, 0f)).magnitude;
                    float distance = outside + Mathf.Min(Mathf.Max(dx, dy), 0f) - radius;

                    float coverage = Mathf.Clamp01(0.5f - distance);
                    float edge = Mathf.Clamp01(1.6f + distance);

                    Color c = Color.Lerp(fill, border, edge * border.a);
                    c.a = Mathf.Lerp(fill.a, Mathf.Max(fill.a, border.a), edge) * coverage;
                    pixels[y * size + x] = c;
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        private static Texture2D CreateVignette()
        {
            const int size = 128;
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float nx = (x + 0.5f) / size * 2f - 1f;
                    float ny = (y + 0.5f) / size * 2f - 1f;
                    float d = Mathf.Sqrt(nx * nx + ny * ny) / 1.41f;
                    pixels[y * size + x] = new Color(Navy.r, Navy.g, Navy.b, Mathf.SmoothStep(0.25f, 1f, d) * 0.7f);
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        /// <summary>Weisser Pfeil nach oben (wird per GUI.color eingefaerbt und per Matrix gedreht).</summary>
        private static Texture2D CreateArrow()
        {
            const int size = 64;
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    // y wird von unten gezaehlt: Spitze oben bei y = 60.
                    float fx = x + 0.5f;
                    float fy = y + 0.5f;
                    bool head = fy > 30f && fy < 61f && Mathf.Abs(fx - 32f) < (61f - fy) * 0.9f + 0.5f;
                    bool shaft = fy >= 4f && fy <= 32f && Mathf.Abs(fx - 32f) < 7f;
                    pixels[y * size + x] = head || shaft ? Color.white : Color.clear;
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }
    }
}
