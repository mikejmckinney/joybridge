# joycon2-mac

JoyBridge is a Mac menu bar app that connects Nintendo Switch 2 Joy-Cons over
Bluetooth. macOS can't do this alone, because Joy-Con 2 controllers use
Nintendo's own Bluetooth protocol.

The Joy-Cons act as a keyboard and mouse. A build signed with a permission from
Apple can present them as a gamepad (see [Gamepad output](#gamepad-output)).

**Status:** not yet tried with physical Joy-Cons. The tests replay a recorded
session between a right Joy-Con 2 and a Switch 2, and press real keys on macOS.

## Install

You need macOS 15 or later and Apple's command line tools
(`xcode-select --install`).

1. Build the app and move it to Applications:

   ```sh
   git clone https://github.com/mikejmckinney/joycon2-mac
   cd joycon2-mac
   ./scripts/build-app.sh
   mv build/JoyBridge.app /Applications/
   open /Applications/JoyBridge.app
   ```

2. Allow **Bluetooth** when macOS asks.
3. Take the Joy-Cons off the console. Hold the SYNC button on each one until its
   lights run. The menu bar icon fills in once a Joy-Con is connected.
4. JoyBridge asks before a new Joy-Con can control the Mac. Allow it if the one
   in your hand just clicked twice. It is remembered until you choose **Forget
   Joy-Cons**.
5. The first time you allow one, macOS asks for **Accessibility**. Turn JoyBridge
   on in System Settings > Privacy & Security > Accessibility. Without it, macOS
   ignores the key presses.

<img src="docs/menu.png" width="390" alt="The JoyBridge menu: a Bluetooth warning, the status of each Joy-Con, Pause, Edit Key Map, Reload Key Map, Reconnect Without SYNC, Forget Joy-Cons, Show Log and Quit.">

*The menu on a test Mac that has no Bluetooth, which the first line reports.*

After a rebuild, macOS may ignore the Accessibility switch. Remove JoyBridge
from that list and add it again.

## Default keys

| Joy-Con | Mac | Joy-Con | Mac |
|---|---|---|---|
| Left stick | W A S D | Right stick | Pointer |
| D-pad | Arrow keys | ZR / ZL | Left / right click |
| B | Space | A | Return |
| Y | E | X | R |
| L | Q | R | F |
| Left stick press | Shift | Right stick press | C |
| Plus | Escape | Minus | Tab |

**Edit Key Map…** in the menu opens `keymap.json`. Save it, then choose **Reload
Key Map**. A misspelled button, key or setting shows up in the menu by name. Home,
Capture, C, SL and SR have no default key but can be mapped: `home`, `capture`,
`c`, `leftSL`, `leftSR`, `rightSL`, `rightSR`.

Some games read the keyboard hardware directly and won't see these presses.

## Reconnecting

A Joy-Con needs SYNC held each time by default, and connecting changes nothing
stored in it. **Reconnect Without SYNC…** pairs the connected Joy-Cons with this
Mac so that a button press reconnects them. That replaces their pairing with
the Switch 2; attaching them to the console restores it.

JoyBridge ignores a Joy-Con that is calling for a console, so it won't take one
from a Switch 2 in the same room.

## Gamepad output

macOS lets an app create a virtual gamepad only if it is signed with the
`com.apple.developer.hid.virtual.device` entitlement. Apple grants that to
members of its paid developer program who
[request it](https://developer.apple.com/forums/thread/764540), and there is
[no development version](https://developer.apple.com/forums/thread/820708) of
it. Being an administrator doesn't help.

With the entitlement on a provisioning profile for
`io.github.mikejmckinney.joybridge`:

```sh
SIGN_IDENTITY="Apple Development: …" \
PROVISIONING_PROFILE=path/to/profile.provisionprofile \
./scripts/build-app.sh
```

The gamepad then appears as an Xbox Series controller, with buttons matched by
position (B on the Joy-Con is A on the Xbox layout). Nobody has run this output
yet. Apple [says](https://developer.apple.com/forums/thread/812774) its Game
Controller framework has checks that skip virtual devices, so some Mac games
may not see it.

## Not included

Rumble, motion, the mouse sensor, NFC, and using each Joy-Con sideways as its
own controller.

## Troubleshooting

**Show Log** in the menu opens `~/Library/Logs/JoyBridge.log`, which lists each
connection step.

- *"hold SYNC until the lights run" never changes:* the Joy-Con may still be
  talking to a nearby console. Put the console to sleep and hold SYNC again.
- *Connected, but no key presses:* check the Accessibility switch above, and
  that **Pause** is off.

## Development

`swift test` runs the tests. The ones that press keys need the Accessibility
permission for your terminal and are skipped without it.

`Sources/JoyConKit` holds the protocol and mapping with no Mac frameworks.
`Sources/JoyBridge` connects it to CoreBluetooth and to the outputs.

## Credits

The protocol was worked out by others:
[ndeadly/switch2_controller_research](https://github.com/ndeadly/switch2_controller_research)
(layouts and the recording the tests use),
[SDL](https://github.com/libsdl-org/SDL) (stick calibration, Xbox report layout)
and [Nadeflore/switch2-controllers](https://github.com/Nadeflore/switch2-controllers).
Nintendo, Joy-Con and Nintendo Switch are Nintendo's trademarks. This project
isn't affiliated with Nintendo.
