# JoyBridge

<img src="Resources/AppIcon.svg" width="128" alt="The JoyBridge icon: a cream gamepad standing in water as a bridge, its grips the piers and cables running to both sides.">

JoyBridge is a Mac menu bar app that connects Nintendo Switch 2 Joy-Cons over
Bluetooth. macOS can't do this alone, because Joy-Con 2 controllers use
Nintendo's own Bluetooth protocol.

The Joy-Cons act as a keyboard and mouse. A build signed with a permission from
Apple can present them as a gamepad (see [Gamepad output](#gamepad-output)).

<img src="docs/controls.webp" width="825" alt="The JoyBridge window: both Joy-Cons with a line from every button to what it does. The pressed ones are green, and the bottom line says what they send.">

**Status:** on 25 and 26 December 2026 a pair of Joy-Cons connected to a MacBook
Pro. They worked as a mouse, as a gamepad with rumble, as two gamepads, and aimed
by gyro. The player lights, the Joy-Cons' own colors, Pause, Swap Players, the
battery level and reconnecting without SYNC work too, and so does **Turn Off Now**
since 30 December. Matching the gyro to a game and turning off by themselves after
15 minutes haven't been tried on real ones, and no battery has run low enough for a
warning.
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

After a rebuild, macOS may ignore the Accessibility switch. Remove JoyBridge
from that list and add it again.

## The window

The menu has what changes often. **Open JoyBridge…** opens the window, which has
the rest.

<img src="docs/menu.webp" width="390" alt="The JoyBridge menu: the status of each Joy-Con, the profile, what the Joy-Cons act as, Gyro Aiming, Pause, Open JoyBridge and Quit.">

- **Controls** shows the Joy-Cons in their own colors, the buttons as you press
  them and what each one does. Click a button to change it. **Sensors** shows the
  sticks, the gyro and the mouse sensor in numbers.
- **Gyro** and **Pointer** have the speeds, with a preview that moves the way
  the pointer would.
- **General** has the connection, permissions, Start at login, updates and the
  log. **Appearance** there makes the window light or dark. **System** follows the
  Mac.

<img src="docs/light.webp" width="660" alt="The Controls page in the light appearance.">

**Pause** stops the Joy-Cons from doing anything on the Mac, and the window still
shows every press. A gamepad stays connected while paused, so games don't lose it.

## Profiles

A profile keeps its own output, buttons, speeds, Mouse Mode and Gyro Aiming. Make
one per game with **Profile > New Profile…** in the window. It starts as a copy
of the one in use. Switch in the window or the menu.

<img src="docs/general.webp" width="660" alt="The General page: both Joy-Cons, low battery notifications, Turn off when not used and permissions on the left, and Start at login, Appearance and the profile with Add App, Export, Import and Restore Defaults on the right.">

**General** has the rest for the profile in use:

- **Add App** makes the profile come on whenever that app comes to the front. An
  app belongs to one profile. Other apps leave the profile as it is, so a game
  keeps its gamepad while you look something up. A game that runs in a browser
  needs the browser added.
- **Export…** and **Import…** move a profile to another Mac or person as a file.
  An imported one gets a new name if its own is taken.
- **Restore Defaults…** resets its buttons, speeds and gyro settings.

Profiles are kept in `~/Library/Application Support/JoyBridge/profiles.json`,
which JoyBridge reads when it starts. Version 0.1.6 and earlier used
`keymap.json`. Its settings become the first profile, and the file stays as it
was.

## Player lights

The lights show the player, counted from the left the way Nintendo does: one for
player 1, two for player 2. A pair that acts as one controller is player 1. With
two gamepads, the left Joy-Con is player 1 and the right one player 2. A game can
number them another way: Chrome once listed the right one first. **Swap Players**
fixes that.

## Turning off

Joy-Cons that nobody uses for 15 minutes turn off, to save their batteries.
**Turn off when not used** under **General** changes the time or stops that.
Buttons, sticks, aiming by gyro and moving a Joy-Con as a mouse count as use.
Turning one in the air without aiming doesn't. The two count together, so using one keeps the other on. **Turn Off
Now** does it at once.

Press a button to get them back if they are paired with this Mac (see **Reconnect
Without SYNC…**). Otherwise hold SYNC. If pressing a button does nothing, wait
five seconds and try again: a Joy-Con may call the Mac by itself right after it
is turned off, and JoyBridge doesn't answer until that stops.

## Start at login

Turn on **Start at login** under **General**. macOS lists JoyBridge under System
Settings > General > Login Items, where you can turn it off again.

## Updates

Every change to the app that reaches `main` becomes a
[release](https://github.com/mikejmckinney/joybridge/releases), built and signed
by GitHub. A copy installed from a release checks for new ones every hour. It
installs them by itself once no Joy-Con is connected. **Check for Updates…**
under **General** does it right away.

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

Home, Capture, C, SL and SR do nothing until you give them a key.

## Change a button

Click it under **Controls**. To find it by pressing it, pause first (a gamepad
doesn't need that), press it on the Joy-Con and click **Change…** at the top left.

<img src="docs/editor.webp" width="560" alt="The editor of one button: Record Key, four keys to hold with it, and every key it can press.">

- **Record Key** takes the next key or combination you type, such as ⌘C. macOS
  keeps some for itself, such as ⌘Tab. For those, turn on the ⌘ in the editor and
  choose Tab.
- As a gamepad, a button can be any button of an Xbox controller. Two gamepads
  have their own set.
- If another button already does the same, JoyBridge asks whether to swap them or
  keep both.
- **Reset** in the editor brings back the default of that button, and the arrow
  beside a speed does the same for the speed. **⌘Z** takes back the last change,
  including a deleted profile.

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

Set the speeds under **Pointer**. A Joy-Con sends about 33 reports a second
to a Mac, so it won't feel as sharp as a gaming mouse.

**Natural scrolling** makes the page follow the stick, the way it follows two
fingers on a trackpad. **Invert up and down** is for a stick that moves the pointer.

## Gyro aiming

Turn on **Gyro Aiming**, hold ZL and turn the right Joy-Con to aim. As a keyboard
and mouse it moves the pointer. As a gamepad it turns the view with the right
stick, because games don't read motion from an Xbox controller. The right stick
still works, so you can turn with the stick and fine-tune with the gyro. ZL is
also right click, or the left trigger, which is aim in many shooters. You can
choose another button under **Gyro**, and turn on **Invert up and down** there.
**Smoothing** steadies slow turns and makes them lag a little. Quick turns stay
direct.

<img src="docs/gyro.webp" width="660" alt="The Gyro page: an aim preview on the left, and on the right the button to hold and the speeds for games.">

### Match the gyro to a game

Games turn at different speeds for the same stick tilt. **Match Gyro to Game…**
measures yours, so that turning the Joy-Con 90 degrees turns the view 90 degrees.
It takes about half a minute, and the button under **Gyro** explains the steps. Do it again
for another game, or after changing the stick sensitivity in this one.

It can't be exact in every game. It measures turning sideways, and assumes that
looking up and down is as fast and that twice the tilt turns twice as fast. For
fine-tuning, change **Game view speed**.

## Two players

Choose **Two Gamepads** in the menu, and each Joy-Con becomes a
gamepad of its own. Hold it sideways with SL and SR on top. This needs the
[gamepad output](#gamepad-output). The buttons start out like this:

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

<img src="docs/two-players.webp" width="660" alt="Two players: each Joy-Con sideways, ZL and ZR at the ends, with the Xbox button of each of its own.">

**Swap Players**, in the window and the menu, gives each player the other Joy-Con
with its lights and rumble. Games keep both players. Each game shakes only the
Joy-Con of the player it means. One Joy-Con has no
second stick or D-pad, so games that need them won't suit this. Gyro aiming is off.

The game has to take two controllers. Xbox Cloud Gaming
[doesn't](https://learn.microsoft.com/en-us/answers/questions/5859343/local-co-op-in-xcloud):
it plays one person at a time.

## Reconnecting

A Joy-Con needs SYNC held each time by default, and connecting changes nothing
stored in it. **Reconnect Without SYNC…** under **General** pairs the connected Joy-Cons with this
Mac so that a button press reconnects them. That replaces their pairing with
the Switch 2; attaching them to the console restores it.

JoyBridge ignores a Joy-Con that is calling for a console, so it won't take one
from a Switch 2 in the same room.

## Gamepad output

This makes the Joy-Cons one Xbox Series controller that games can find, with
rumble. Buttons start out matched by position, so B on the Joy-Con is A on the Xbox
layout, and you can [change them](#change-a-button). The buttons and rumble worked in Palworld on play.xbox.com in a browser.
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

The signed app opens only on Macs listed in the profile, and the profile lasts a
year. See [Renew the profile](#renew-the-profile).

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

### Renew the profile

**The profile and certificate in this repo's releases expire on 25 December 2027.**
Install a renewed build before that day. An app with an expired profile probably
won't open, and then it can't update itself either. Apple
[says so](https://developer.apple.com/support/developer-id/) for Developer ID
profiles and doesn't mention development ones.

Renewing is free, but it needs a paid membership that is still active. Without one,
Apple [closes](https://developer.apple.com/support/renewal/) the pages used here.

1. In [Certificates](https://developer.apple.com/account/resources/certificates/list),
   create a new certificate of the same type. For the releases that is Mac
   Development, with a request made from the key they already use:

   ```sh
   openssl req -new -key key.pem -subj "/CN=JoyBridge GitHub" -out renew.certSigningRequest
   ```

2. In [Profiles](https://developer.apple.com/account/resources/profiles/list), edit
   the profile, choose the new certificate, save it and download it.
3. For your own build, [build](#build-with-it) with the new certificate and profile.
   You are done.
4. For the releases, put `key.pem`, the old `sparkle.key` and the new profile, renamed
   to `JoyBridge.provisionprofile`, in one folder and replace the secret. Both keys
   are in the old secret, but GitHub doesn't show it, so keep a copy somewhere safe.

   ```sh
   tar -cz key.pem JoyBridge.provisionprofile sparkle.key | base64 |
     gh secret set RELEASE_KIT --env release --repo mikejmckinney/joybridge
   ```

5. Merge a change to the app. That builds a release, and installed copies update to
   it. macOS may ask for Accessibility again.

## Rumble

**Test rumble** in the window shakes one Joy-Con and works in any build.
Games can only send rumble to a gamepad, so it needs the gamepad output. The
**Rumble** slider sets the strength and turns it off. Its 100% is 44% of what the
Joy-Con accepts, the limit SDL uses to protect the motor.

## Not included

NFC, more than one pair of Joy-Cons, and passing motion to games. The gamepad output acts as an Xbox controller, which has no gyro. Mouse mode
works only with the keyboard and mouse output.

## Troubleshooting

**Controls** shows what reaches JoyBridge. **Sensors > Open Gamepad Test Page…**
opens [hardwaretester.com](https://hardwaretester.com/gamepad), which shows what
games get. If a press shows in JoyBridge but not on that page, check that
JoyBridge isn't paused, that it acts as a gamepad, and that it is on under
Accessibility.

**Show Log** under **General** opens `~/Library/Logs/JoyBridge.log`, which lists each connection step.

- *"hold SYNC until the lights run" never changes:* the Joy-Con may still be
  talking to a nearby console. Put the console to sleep and hold SYNC again.
- *Buttons feel late:* the menu shows how many updates a second each Joy-Con
  sends. At 33, a press waits up to 30 ms for the next one. macOS chooses that
  rate, and asking it for a faster one made no difference. A game streamed from
  the internet adds its own delay, so compare with a gamepad test page.
- *The battery level differs from the Switch's:* a Joy-Con gives its level in ten
  steps. JoyBridge asks for it once, when the Joy-Con connects, and then follows
  the voltage. "About" means the voltage has moved it since, or that the level
  didn't come. The log tells: look for `gauge` and `battery scale`. **Low battery notifications** under **General** come at 20% and 10%.
- *The view or pointer drifts with nobody touching the stick:* open **Sensors**
  under **Controls** and raise that stick's **Dead zone** until its dot rests inside
  the ring.

  <img src="docs/sensors.webp" width="560" alt="The sensors of both Joy-Cons: a dial for each stick with its dead zone as a dashed ring, a slider for it, the turning speed and the mouse sensor.">

- *Home opens Games on the Mac instead of the game's menu:* macOS takes that
  button first. Under **General**, choose **Open Game Controller Settings…**. On
  macOS 27, click the controller and add the game or browser to
  [Home Button Overrides](https://support.apple.com/en-us/111099). On macOS 26,
  choose **Controller Shortcuts** and turn off **Enable controller shortcuts**.
- *Connected, but no key presses or gamepad:* check the Accessibility switch
  above, and that JoyBridge isn't paused. If the switch is on already, remove JoyBridge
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

## License

JoyBridge's own code is under the [MIT license](LICENSE). Two things aren't covered
by it:

- [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.11.1/LICENSE), the
  updater inside the app, has its own license. The app includes a copy of each.
- The short pieces of a recorded Joy-Con session in
  [`FakeJoyCon.swift`](Tests/JoyBridgeTests/FakeJoyCon.swift) come from
  [switch2_controller_research](https://github.com/ndeadly/switch2_controller_research),
  which has no license. Only the tests use them.
