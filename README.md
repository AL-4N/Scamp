# Scamp

A small menu bar app for macOS that lets you design your own mouse pointer, and leaves trails and bursts behind it. It changes the real pointer, so every app gets it and there's no lag.

![Six of the ready-made looks: Fire, Neon, Candy, Gold, Berry and Ice](docs/scamp.gif)

![Choosing a look, and designing a pointer](docs/app.png)

## What it does

- **Design the arrow, the link hand and the text beam separately.** Pick from 22 shapes, 6 kinds of fill and 7 ways of moving, then set the colours, outline, glow, shadow, size and tilt. Add a sticker if you like.
- **Use your own picture.** Any image or GIF works, and so do `.cur` and `.ani` pointers made for Windows. Any emoji works too. Drag a dot to say where it clicks.
- **15 trails and 15 click effects,** each with its own colours, size, amount and more.
- **20 ready-made looks,** a button that makes up a new one, undo, and room to save your own.
- **Stays out of games.** Trails hide by themselves while a game or a full-screen app is in front, and you can add other apps to avoid.

![All 15 trails and clicks](docs/effects.png)

## Install

You need an Apple silicon Mac on macOS 14.2 or later, and Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/AL-4N/Scamp.git
cd Scamp
./build.sh install
open ~/Applications/Scamp.app
```

Scamp lives in the menu bar and needs no permissions. **⌃⌥⌘P** turns everything off or back on from any app.

## Good to know

- **If you still see the Mac's own pointer,** you may have pointer colours switched on in System Settings → Accessibility → Display. macOS draws those over any other pointer. Scamp notices and offers a button to the right place, where **Reset Colors** fixes it.
- **It uses calls Apple doesn't document.** There's no public way to change the system pointer, so Scamp asks the window server directly. If a future macOS stops allowing that, the pointer stays as it was and trails still work.
- **It cleans up after itself.** Quitting puts the Mac's own pointers back. If it ever crashes, logging out does the same, and so does opening Scamp again and quitting it.
- **The spinning wait pointer is left alone,** because macOS wouldn't take the original back afterwards. Some games and apps draw their own pointer, which Scamp doesn't touch.

## How it works

It's written in Swift with AppKit and Core Animation, and uses no third-party libraries.

| Part | Files |
|---|---|
| Drawing a pointer from its settings, frame by frame | `PointerArt.swift`, `Draw.swift`, `Design.swift` |
| Handing it to macOS, and putting the original back | `RealPointer.swift`, `MacColours.swift` |
| Trails and clicks | `Spray.swift`, `Bits.swift`, `Follow.swift` |
| Reading images, GIFs, `.cur` and `.ani` files | `Pictures.swift` |
| The panel and its controls | `Options.swift`, `Pad.swift`, `Mixer.swift`, `Controls.swift` |

A few things that took some care:

- **It doesn't listen to every mouse movement.** A gaming mouse can report its place up to a thousand times a second, and only hearing all of that used to cost more than drawing the trail. Now the first movement wakes Scamp up, it looks for itself 60 times a second, and it goes back to sleep when the pointer rests. In a game it doesn't listen at all.
- **Each particle is given its whole life when it's born.** Core Animation plays it from there, so no code runs for every frame.
- **It never steals the keyboard.** The panel only takes keys while you're typing in it.

Scamp keeps its settings on your Mac and never goes online.
