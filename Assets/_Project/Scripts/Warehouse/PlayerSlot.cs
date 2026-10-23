using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.Warehouse
{
    public enum SlotKind { KeyboardWasd, Arrows, Gamepad }

    /// <summary>
    /// Ein moeglicher Spielplatz: welche Geraete und welche Tastengruppe aus CartControls ein
    /// Spieler benutzt. Reihenfolge: Tastatur (WASD), alle Controller, zuletzt Pfeiltasten -
    /// maximal vier. Ohne Controller spielen also zwei Leute an einer Tastatur.
    /// </summary>
    public class PlayerSlot
    {
        public SlotKind Kind;
        public Gamepad Pad;
        public int PadNumber;

        public string Group => Kind == SlotKind.Gamepad ? "Gamepad" : Kind == SlotKind.Arrows ? "Arrows" : "Keyboard";

        public InputDevice[] Devices
        {
            get
            {
                switch (Kind)
                {
                    case SlotKind.Gamepad:
                        return new InputDevice[] { Pad };
                    case SlotKind.KeyboardWasd:
                        // Die Maus gehoert zum WASD-Spieler (Umsehen).
                        return Mouse.current != null
                            ? new InputDevice[] { Keyboard.current, Mouse.current }
                            : new InputDevice[] { Keyboard.current };
                    default:
                        return new InputDevice[] { Keyboard.current };
                }
            }
        }

        public string Label
        {
            get
            {
                switch (Kind)
                {
                    case SlotKind.Gamepad: return "Controller " + PadNumber;
                    case SlotKind.Arrows: return "Pfeiltasten";
                    default: return "Tastatur WASD";
                }
            }
        }

        public string Help
        {
            get
            {
                switch (Kind)
                {
                    case SlotKind.Gamepad: return "Trigger fahren, linker Stick lenken, A springen, Y Kamera";
                    case SlotKind.Arrows: return "Pfeile fahren und lenken, Rechte Umschalt springen, Rechte Strg Kamera";
                    default: return "W A S D fahren und lenken, Leertaste springen, C Kamera, Maus umsehen";
                }
            }
        }

        /// <summary>Nur fuer automatische Tests: mindestens so viele Plaetze vortaeuschen (ohne echte Controller).</summary>
        public static int DebugMinimumSlots;

        public static List<PlayerSlot> Detect(int max = 4)
        {
            var slots = new List<PlayerSlot>();

            if (Keyboard.current != null)
                slots.Add(new PlayerSlot { Kind = SlotKind.KeyboardWasd });

            int number = 1;
            foreach (var pad in Gamepad.all)
            {
                if (slots.Count >= max) break;
                slots.Add(new PlayerSlot { Kind = SlotKind.Gamepad, Pad = pad, PadNumber = number++ });
            }

            if (Keyboard.current != null && slots.Count < max)
                slots.Add(new PlayerSlot { Kind = SlotKind.Arrows });

            while (slots.Count < DebugMinimumSlots && slots.Count < max)
                slots.Add(new PlayerSlot { Kind = SlotKind.Arrows });

            return slots;
        }
    }
}
