# JoyBridge

<img src="Resources/AppIcon.svg" width="128" alt="The JoyBridge icon: a cream gamepad standing in water as a bridge, its grips the piers and cables running to both sides.">

JoyBridge is a Mac menu bar app that connects Nintendo Switch 2 Joy-Cons over
Bluetooth. macOS can't do this alone, because Joy-Con 2 controllers use
Nintendo's own Bluetooth protocol.

The Joy-Cons act as a keyboard and mouse. A build signed with a permission from
Apple can present them as a gamepad (see [Gamepad output](#gamepad-output)).

**Status:** on 25 December 2026 a pair of Joy-Cons connected to a MacBook Pro,
worked as a mouse and as a gamepad, and aimed by gyro in both. Matching the gyro
to a game and pairing without SYNC haven't been tried on real ones.
The tests replay a recorded session between a right Joy-Con 2 and a Switch 2, and
press real keys on macOS.

## Install

You need macOS 15 or later and Apple's command line tools
(`xcode-select --install`).

1. Build the app and move it to Applications:

   ```sh
   git clone https://github.com/mikejmckinney/joybridge
   cd joybridge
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
   on in System Settings > Privacy & Security > Accessibility. **Open Accessibility
   Settings…** in the menu goes there. Without it, macOS ignores the key presses
   and refuses to create a gamepad.

<img src="docs/menu.png" width="390" alt="The JoyBridge menu: a Bluetooth warning, the status of each Joy-Con, Mouse Mode, Gyro Aiming, Pause, Settings, Input Tester, Test Rumble, Reconnect Without SYNC, Forget Joy-Cons, Show Log and Quit.">

*The menu on a test Mac that has no Bluetooth, which the first line reports.*

After a rebuild, macOS may ignore the Accessibility switch. Remove JoyBridge
from that list and add it again.

## Start at login

Turn on **Start at login** in **Settings…**. macOS lists JoyBridge under System
Settings > General > Login Items, where you can turn it off again.

## Updates

Every change to the app that reaches `main` becomes a
[release](https://github.com/mikejmckinney/joybridge/releases), built and signed
by GitHub. A copy installed from a release checks for new ones every hour. It
installs them by itself once no Joy-Con is connected. **Check for Updates…** in
the menu does it right away.

These releases open only on the owner's Mac, because Apple ties the gamepad
permission to registered Macs. A copy you build yourself doesn't update itself.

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

**Settings…** in the menu changes any of these, and the pointer and gyro speeds.
Changes apply at once. Home, Capture, C, SL and SR do nothing until you give them
a key.

The settings are kept in `~/Library/Application Support/JoyBridge/keymap.json`.
JoyBridge reads that file when it starts.

<img src="docs/settings.png" width="440" alt="The JoyBridge settings window: a Start at login switch, a button for the Home button settings, and sliders for gyro aiming and pointer speeds.">

Some games read the keyboard hardware directly and won't see these presses.

## Mouse mode

Turn on **Mouse Mode** in the menu, then lay a Joy-Con on its side on a table and
slide it. Lift it and it is a controller again. Either Joy-Con works.

| Control | Right Joy-Con | Left Joy-Con |
|---|---|---|
| Left click | R | L |
| Right click | ZR | ZL |
| Middle click | Stick press | Stick press |
| Scroll | Stick | Stick |

Set the speeds under **Pointer** in **Settings…**. A Joy-Con
sends about 33 reports a second to a Mac, so it won't feel as sharp as a gaming
mouse.

## Gyro aiming

Turn on **Gyro Aiming**, hold ZL and turn the right Joy-Con to aim. As a keyboard
and mouse it moves the pointer. As a gamepad it turns the view with the right
stick, because games don't read motion from an Xbox controller. The right stick
still works, so you can turn with the stick and fine-tune with the gyro. ZL is
also right click, or the left trigger, which is aim in many shooters.

### Match the gyro to a game

Games turn at different speeds for the same stick tilt. **Match Gyro to Game…**
measures yours, so that turning the Joy-Con 90 degrees turns the view 90 degrees.
It takes about half a minute, and the menu item explains the steps. Do it again
for another game, or after changing the stick sensitivity in this one.

It can't be exact in every game. It measures turning sideways, and assumes that
looking up and down is as fast and that twice the tilt turns twice as fast. For
fine-tuning, change **Game view speed** in **Settings…**.

## Two players

Choose **Two gamepads, for two players** in the menu, and each Joy-Con becomes a
gamepad of its own. Hold it sideways with SL and SR on top. This needs the
[gamepad output](#gamepad-output).

| Xbox button | Left Joy-Con | Right Joy-Con |
|---|---|---|
| Left stick | Stick | Stick |
| A (bottom) | Left | A |
| B (right) | Down | X |
| X (left) | Up | B |
| Y (top) | Right | Y |
| LB / RB | SL / SR | SL / SR |
| LT / RT | L / ZL | R / ZR |
| Menu | Minus | Plus |
| View | Capture | C |
| Xbox | | Home |

Each game shakes only the Joy-Con of the player it means. One Joy-Con has no
second stick or D-pad, so games that need them won't suit this. Gyro aiming is off.

The game has to take two controllers. Xbox Cloud Gaming
[doesn't](https://learn.microsoft.com/en-us/answers/questions/5859343/local-co-op-in-xcloud):
it plays one person at a time.

## Reconnecting

A Joy-Con needs SYNC held each time by default, and connecting changes nothing
stored in it. **Reconnect Without SYNC…** pairs the connected Joy-Cons with this
Mac so that a button press reconnects them. That replaces their pairing with
the Switch 2; attaching them to the console restores it.

JoyBridge ignores a Joy-Con that is calling for a console, so it won't take one
from a Switch 2 in the same room.

## Gamepad output

This makes the Joy-Cons one Xbox Series controller that games can find, with
rumble. Buttons are matched by position, so B on the Joy-Con is A on the Xbox
layout. The buttons and rumble worked in Palworld on play.xbox.com in a browser.
Apple [says](https://developer.apple.com/forums/thread/812774) its Game
Controller framework has checks that skip virtual devices, so some Mac games may
not see it.

macOS lets an app create a virtual gamepad only if it is signed with the
`com.apple.developer.hid.virtual.device` entitlement. Being an administrator
doesn't help. A paid developer account can use it on its own registered Macs
right away. Apple has to approve it before you give the app to anyone else.

### Set it up for your own Mac

1. Join the [Apple Developer Program](https://developer.apple.com/programs/enroll/).
   It has a yearly fee.
2. In [Identifiers](https://developer.apple.com/account/resources/identifiers/list),
   add an App ID of type App with the explicit bundle ID
   `io.github.mikejmckinney.joybridge`. If that ID is taken, use your own and
   change it in `Resources/Info.plist` too. In its **Capabilities** tab, turn on
   **HID Virtual Device (development)** and save.
3. Create an Apple Development certificate. In Xcode, that is Settings >
   Accounts > Manage Certificates > **+**.
4. In [Devices](https://developer.apple.com/account/resources/devices/list),
   register your Mac with the ID this prints:

   ```sh
   system_profiler SPHardwareDataType | grep "Provisioning UDID"
   ```

5. In [Profiles](https://developer.apple.com/account/resources/profiles/list),
   generate a Mac app development profile with that App ID, certificate and
   Mac, and download it.

The signed app opens only on Macs listed in the profile.

### Share it with other people

This needs the full **HID Virtual Device** capability. Open the App ID, choose
**Capability Requests** and click the **+** beside it. Only the
[Account Holder](https://developer.apple.com/help/account/capabilities/capability-requests)
can do this, and one developer
[waited over two months](https://developer.apple.com/forums/thread/845599)
without an answer.

### Build with it

```sh
SIGN_IDENTITY="Apple Development: …" \
PROVISIONING_PROFILE=path/to/profile.provisionprofile \
./scripts/build-app.sh
```

`security find-identity -v -p codesigning` lists the names to use for
`SIGN_IDENTITY`.

## Rumble

**Test Rumble** in the menu shakes the connected Joy-Cons and works in any build.
Games can only send rumble to a gamepad, so it needs the gamepad output. Strength
stops at 44% of what the Joy-Con accepts, the limit SDL uses to protect the
motor.

## Not included

NFC, more than one pair of Joy-Cons, and passing motion to games. The gamepad output acts as an Xbox controller, which has no gyro. Mouse mode
works only with the keyboard and mouse output.

## Troubleshooting

**Input Tester…** in the menu shows every button, the stick, the gyro and the mouse
sensor of each Joy-Con live, and can shake them one at a time. Turn on **Pause**
there to keep test presses from doing anything on your Mac.

The tester shows what reaches JoyBridge. **Open Gamepad Test Page…** opens
[hardwaretester.com](https://hardwaretester.com/gamepad), which shows what games
get. If a press shows in the tester but not on that page, check that Pause is off,
a gamepad mode is chosen in the menu, and JoyBridge is on under Accessibility.

<img src="docs/tester.png" width="440" alt="The input tester: a dial for each stick, the buttons with the pressed ones in color, and the turning speed.">

**Show Log** opens `~/Library/Logs/JoyBridge.log`, which lists each connection step.

- *"hold SYNC until the lights run" never changes:* the Joy-Con may still be
  talking to a nearby console. Put the console to sleep and hold SYNC again.
- *Buttons feel late:* the menu shows how many updates a second each Joy-Con
  sends. At 33, a press waits up to 30 ms for the next one. macOS chooses that
  rate, and asking it for a faster one made no difference. A game streamed from
  the internet adds its own delay, so compare with a gamepad test page.
- *The battery shows volts too:* the Joy-Con hasn't given its own battery level,
  so the percentage is a rough guess from the voltage. The log says why.
- *Home opens Games on the Mac instead of the game's menu:* macOS takes that
  button first. In **Settings…**, choose **Open Game Controller Settings…**. On
  macOS 27, click the controller and add the game or browser to
  [Home Button Overrides](https://support.apple.com/en-us/111099). On macOS 26,
  choose **Controller Shortcuts** and turn off **Enable controller shortcuts**.
- *Connected, but no key presses or gamepad:* check the Accessibility switch
  above, and that **Pause** is off. If the switch is on already, remove JoyBridge
  from the list and add it again.

## Development

`swift test` runs the tests. The ones that press keys need the Accessibility
permission for your terminal and are skipped without it.

`Resources/AppIcon.svg` is the icon's source. `AppIcon.icns` holds it from 32 to
1024 pixels, without the thin upright cables at 32.

`Sources/JoyConKit` holds the protocol and mapping with no Mac frameworks.
`Sources/JoyBridge` connects it to CoreBluetooth and to the outputs.

[`release.yml`](.github/workflows/release.yml) runs `scripts/release.sh` on `main`.
Its keys are in the `RELEASE_KIT` secret of the `release` environment, which only
`main` can use. [Sparkle](https://sparkle-project.org) installs the updates.

## Credits

The protocol was worked out by others:
[ndeadly/switch2_controller_research](https://github.com/ndeadly/switch2_controller_research)
(layouts and the recording the tests use),
[SDL](https://github.com/libsdl-org/SDL) (stick calibration, vibration packets, Xbox report layout, gyro axes),
[Nadeflore/switch2-controllers](https://github.com/Nadeflore/switch2-controllers)
and [OZORDI/JoyCon2Mac](https://github.com/OZORDI/JoyCon2Mac) (mouse sensor and
gyro behavior). The gyro math is the "player space" method from
[GyroWiki](http://gyrowiki.jibbsmart.com).
Nintendo, Joy-Con and Nintendo Switch are Nintendo's trademarks. This project
isn't affiliated with Nintendo.
