using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>Farben der Stationen / Pakete (1-6) und der Spieler.</summary>
    public static class WarehouseColors
    {
        public const int StationCount = 8;

        private static readonly Color[] NumberColors =
        {
            new Color(0.87f, 0.20f, 0.20f), // 1 rot
            new Color(0.97f, 0.55f, 0.12f), // 2 orange
            new Color(0.95f, 0.78f, 0.12f), // 3 gelb
            new Color(0.25f, 0.72f, 0.33f), // 4 gruen
            new Color(0.22f, 0.52f, 0.92f), // 5 blau
            new Color(0.62f, 0.35f, 0.85f), // 6 lila
            new Color(0.12f, 0.72f, 0.74f), // 7 tuerkis
            new Color(0.93f, 0.42f, 0.72f), // 8 pink
        };

        /// <summary>Express-Pakete: goldener Aufkleber, zaehlen dreifach.</summary>
        public static readonly Color Gold = new Color(1f, 0.80f, 0.16f);

        /// <summary>Die acht waehlbaren Spielerfarben (Figur, Fahne, Pakete, Anzeigen). Jede nur einmal pro Runde.</summary>
        public static readonly Color[] PlayerColors =
        {
            new Color(0.40f, 0.62f, 1.00f), // 0 Blau
            new Color(0.95f, 0.27f, 0.25f), // 1 Rot
            new Color(1.00f, 0.80f, 0.20f), // 2 Gelb
            new Color(0.30f, 0.80f, 0.42f), // 3 Gruen
            new Color(1.00f, 0.52f, 0.12f), // 4 Orange
            new Color(0.60f, 0.40f, 0.24f), // 5 Braun
            new Color(0.63f, 0.42f, 0.92f), // 6 Lila
            new Color(0.95f, 0.46f, 0.78f), // 7 Pink
        };

        public static readonly string[] PlayerColorNames =
        {
            "Blau", "Rot", "Gelb", "Gruen", "Orange", "Braun", "Lila", "Pink"
        };

        public const int PlayerColorCount = 8;

        public static Color ForNumber(int number)
        {
            return NumberColors[Mathf.Clamp(number, 1, NumberColors.Length) - 1];
        }
    }

    /// <summary>
    /// Zeichnet Ziffern als Pixelschrift (5x7) in Texturen. Kein Font und keine Importe noetig:
    /// Die Texturen werden im Editor einmal erzeugt und als PNG gespeichert.
    /// </summary>
    public static class PixelDigits
    {
        // Jede Ziffer: 7 Zeilen zu je 5 Spalten, "1" = gefuellt.
        private static readonly string[] Glyphs =
        {
            "01110,10001,10011,10101,11001,10001,01110", // 0
            "00100,01100,00100,00100,00100,00100,01110", // 1
            "01110,10001,00001,00010,00100,01000,11111", // 2
            "11110,00001,00001,01110,00001,00001,11110", // 3
            "00010,00110,01010,10010,11111,00010,00010", // 4
            "11111,10000,11110,00001,00001,10001,01110", // 5
            "00110,01000,10000,11110,10001,10001,01110", // 6
            "11111,00001,00010,00100,01000,01000,01000", // 7
            "01110,10001,10001,01110,10001,10001,01110", // 8
            "01110,10001,10001,01111,00001,00010,01100", // 9
        };

        /// <summary>Karton mit farbigem Aufkleber und Zahl. Auf einem Wuerfel erscheint die Zahl auf allen Seiten.</summary>
        public static Texture2D CreatePackageTexture(int digit, Color sticker)
        {
            const int size = 64;
            var pixels = new Color[size * size];
            var carton = new Color(0.78f, 0.60f, 0.38f);
            var tape = new Color(0.66f, 0.49f, 0.28f);

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    bool tapeStripe = x >= 28 && x < 36;
                    pixels[y * size + x] = tapeStripe ? tape : carton;
                }
            }

            // Aufkleber: abgerundet wirkendes Rechteck mit dunklem Rand.
            for (int y = 7; y < size - 7; y++)
            {
                for (int x = 7; x < size - 7; x++)
                {
                    bool edge = x < 9 || x >= size - 9 || y < 9 || y >= size - 9;
                    pixels[y * size + x] = edge ? new Color(0.10f, 0.10f, 0.12f) : sticker;
                }
            }

            DrawDigit(pixels, size, digit, 4, Color.white, new Color(0.08f, 0.08f, 0.10f), 1);
            return Finish(pixels, size);
        }

        /// <summary>Richtungspfeil fuer den Boden: schmaler Pfeil mit weichem Rand (weiss, wird eingefaerbt). Spitze oben.</summary>
        public static Texture2D CreateArrowTexture()
        {
            const int size = 128;
            var pixels = new Color[size * size];
            var alphas = new float[size * size];

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float fx = (x + 0.5f - size * 0.5f) / (size * 0.5f);   // -1 .. 1
                    float fy = (y + 0.5f) / size;                          // 0 .. 1 (oben = 1)

                    // Spitze oben (fy 0.45 .. 0.98), Schaft unten (fy 0.04 .. 0.5)
                    float head = fy > 0.40f ? Mathf.Clamp01(((0.98f - fy) / 0.58f) * 0.95f - Mathf.Abs(fx) + 0.05f) : 0f;
                    float shaft = fy > 0.04f && fy < 0.52f ? Mathf.Clamp01(0.22f - Mathf.Abs(fx)) * 6f : 0f;

                    float a = Mathf.Max(Mathf.Clamp01(head * 8f), Mathf.Clamp01(shaft));

                    // Kante weich auslaufen lassen
                    a *= Mathf.Clamp01((1f - Mathf.Abs(fx)) * 3f);
                    alphas[y * size + x] = a;
                }
            }

            // Dunkler Rand um den Pfeil: so bleibt er auf jedem Boden lesbar (die Fuellfarbe kommt aus dem Einfaerben).
            const int outline = 4;
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float inner = alphas[y * size + x];
                    float wide = inner;

                    for (int dy = -outline; dy <= outline; dy++)
                    {
                        for (int dx = -outline; dx <= outline; dx++)
                        {
                            if (dx * dx + dy * dy > outline * outline) continue;
                            int nx = x + dx, ny = y + dy;
                            if (nx < 0 || ny < 0 || nx >= size || ny >= size) continue;
                            wide = Mathf.Max(wide, alphas[ny * size + nx]);
                        }
                    }

                    float shade = Mathf.Lerp(0.06f, 1f, inner);
                    pixels[y * size + x] = new Color(shade, shade, shade, Mathf.Max(wide * 0.9f, inner));
                }
            }

            return Finish(pixels, size);
        }

        /// <summary>Boost-Feld: dunkle Flaeche mit gelben Pfeilspitzen, die nach oben (= Fahrtrichtung) zeigen.</summary>
        public static Texture2D CreateBoostTexture()
        {
            const int size = 128;
            var pixels = new Color[size * size];
            var dark = new Color(0.10f, 0.11f, 0.14f);
            var yellow = new Color(1f, 0.82f, 0.10f);

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                Color c = dark;
                float dx = Mathf.Abs(x + 0.5f - size * 0.5f);

                // Zwei Pfeilspitzen: Die Spitze liegt oben, die Arme laufen nach unten.
                foreach (float tip in new[] { 52f, 100f })
                {
                    float arm = tip - dx * 0.95f;
                    if (dx < 54f && y <= arm && y > arm - 17f) c = yellow;
                }

                // Gelbe Randlinien
                if (x < 5 || x >= size - 5) c = yellow;

                pixels[y * size + x] = c;
                }
            }

            return Finish(pixels, size);
        }

        /// <summary>Grosses Schild fuer Stationen: Farbflaeche, dunkler Rahmen, weisse Zahl mit Umrandung.</summary>
        public static Texture2D CreateSignTexture(int digit, Color background)
        {
            const int size = 256;
            var pixels = new Color[size * size];

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    int edge = Mathf.Min(Mathf.Min(x, size - 1 - x), Mathf.Min(y, size - 1 - y));
                    Color c = background;
                    if (edge < 14) c = new Color(0.08f, 0.09f, 0.11f);
                    else if (edge < 22) c = Color.Lerp(background, Color.white, 0.55f);
                    pixels[y * size + x] = c;
                }
            }

            DrawDigit(pixels, size, digit, 24, Color.white, new Color(0.06f, 0.07f, 0.09f), 5);
            return Finish(pixels, size);
        }

        private static void DrawDigit(Color[] pixels, int size, int digit, int cell, Color fill, Color outline, int outlineRadius)
        {
            string[] rows = Glyphs[Mathf.Clamp(digit, 0, 9)].Split(',');
            int width = 5 * cell;
            int height = 7 * cell;
            int left = (size - width) / 2;
            int top = (size - height) / 2;

            var mask = new bool[size * size];
            for (int row = 0; row < 7; row++)
            {
                for (int col = 0; col < 5; col++)
                {
                    if (rows[row][col] != '1') continue;

                    for (int dy = 0; dy < cell; dy++)
                    {
                        for (int dx = 0; dx < cell; dx++)
                        {
                            int px = left + col * cell + dx;
                            // Textur-Zeile 0 ist unten, die Schrift beginnt oben.
                            int py = size - 1 - (top + row * cell + dy);
                            mask[py * size + px] = true;
                        }
                    }
                }
            }

            // Umrandung: jedes gesetzte Pixel faerbt seine Umgebung dunkel ein ...
            if (outlineRadius > 0)
            {
                var halo = new bool[size * size];
                for (int y = 0; y < size; y++)
                {
                    for (int x = 0; x < size; x++)
                    {
                        if (!mask[y * size + x]) continue;

                        for (int oy = -outlineRadius; oy <= outlineRadius; oy++)
                        {
                            for (int ox = -outlineRadius; ox <= outlineRadius; ox++)
                            {
                                int nx = x + ox, ny = y + oy;
                                if (nx < 0 || ny < 0 || nx >= size || ny >= size) continue;
                                halo[ny * size + nx] = true;
                            }
                        }
                    }
                }

                for (int i = 0; i < halo.Length; i++)
                    if (halo[i]) pixels[i] = outline;
            }

            // ... danach kommt die Ziffer selbst darueber.
            for (int i = 0; i < mask.Length; i++)
                if (mask[i]) pixels[i] = fill;
        }

        private static Texture2D Finish(Color[] pixels, int size)
        {
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, true)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear
            };
            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }
    }
}
