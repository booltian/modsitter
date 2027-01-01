# Modsitter

Modsitter plays your finished Fabric mod for Minecraft 26.3 in the real game while you go on using your PC. You don't see a window, you don't hear a sound, and your mouse stays
yours. At the end it says **PASSED** or **FAILED**, and why.

Drag your mod onto `Modsitter.bat`. That's all.

```
Modsitter plays visits 1.0.0 in Minecraft 26.3 from Prism Launcher.
You won't see or hear the game. Closing this window ends it.

  ok: the game starts, up to the title screen
  ok: a new survival world, played for 10 seconds
  ok: the world is saved and closed

FAILED: the game crashed. The last thing that worked: the world is saved and closed
  Description: Exception in server tick loop
  java.lang.NumberFormatException: For input string: "1 visits"
```

*This is the example that comes with it. The mod starts fine and seems to work. It only breaks when the same world is opened a second time, and that is easy to
miss when you try a mod by hand.*

## ✨ What it does

- **Plays what every mod has to survive:** the game starts, a new survival world is made and played for a while, it is saved and closed, and it opens again
- **Takes a picture each time the world is open.** It shows what the player sees, so your mod is only in it if it changes that
- **Tells you which mods are missing**, if yours needs some
- **Runs your own tests too**, if you have any: [Fabric's client game tests](https://docs.fabricmc.net/26.3/develop/automatic-testing) or a script for [Minecheck](https://github.com/kirjorjos/Minecheck)
- **Notices when a part of the world gets lost** while it is saved or loaded. The game itself only writes that into its log
- **Watches the game from outside.** If it ever shows a window, comes to the front, moves the pointer or opens a connection to the internet, Modsitter stops it and
  tells you. It looks several times a second, and about every two seconds for connections
- **Leaves your Minecraft alone.** It only reads from your launcher's folder. Your worlds, settings and mods folder are not touched

| The new world | The same world, opened again |
|:---:|:---:|
| ![A landscape in a new survival world](docs/new-world.jpg) | ![The same landscape after the world was opened again](docs/opened-again.jpg) |

## ⚙️ What you need

- Windows 11. Windows 10 may work too, but I haven't tried it
- Minecraft Java **26.3 with [Fabric](https://fabricmc.net/use)**, from the Minecraft Launcher or [Prism Launcher](https://prismlauncher.org). Start it once up to
  the title screen, so that everything is downloaded

Nothing else. Modsitter uses the Java that came with your Minecraft. If you have both launchers, it takes the Minecraft Launcher if everything is there, and Prism if not.
I've used it with Prism. With the Minecraft Launcher I've only tried a copy of its folder so far.

1. Get Modsitter with **Code → Download ZIP**
2. Unpack the zip. It doesn't work from inside it. Choose a folder with a simple name, without `!` or `&`
3. Windows may warn you when you start it, because it doesn't know the files. Choose **More info**, then **Run anyway**, if you trust it

You can read everything it does: [`modsitter.ps1`](modsitter.ps1) starts and watches the game, and [`source`](source/src/main/java/modsitter) is the small mod inside
`modsitter.jar`.

## 🎮 Try it

1. Drag `example\visits-fixed.jar` onto `Modsitter.bat`. After about a minute it says **PASSED**
2. Drag `example\visits-broken.jar` onto it. It says **FAILED**, as above
3. Now your own mod. Select its `.jar` **together with the mods it needs**, for example Fabric API, and drag them all at once onto `Modsitter.bat`. A folder full of
   mods works too. Only one version of each mod, please

Every run gets a folder of its own in `runs`, with the pictures (`game\screenshots`), the whole log (`log.txt`) and the result (`result.txt`). A run takes about
40 MB. Delete old ones whenever you like.

**FAILED, and you don't understand why?** Look into `log.txt`. The reason is almost always near the end.

## 🔧 More

In PowerShell, in Modsitter's folder:

| Command | What it does |
|---|---|
| `.\Modsitter.bat mymod.jar fabric-api.jar` | The same as dragging them |
| `… -Seconds 60` | Plays longer in each world (10 seconds otherwise) |
| `… -Memory 6` | Gives the game 6 GB, for many mods (3 GB otherwise) |
| `… -Ports` | Your mods may open a port. Simple Voice Chat needs that, for example. Windows may ask you about its firewall then |
| `… -Minutes 20` | Waits longer before it gives up (10 minutes otherwise) |
| `… -Minecraft D:\games\.minecraft` | Use this if your launcher keeps its files in another folder |

**Your own tests**

- **Fabric's client game tests:** add the `.jar` with your tests and the one of `fabric-client-gametest-api-v1`. They are played in place of the usual check.
  A game that closes before the last test is over counts as **FAILED**
- **Minecheck:** add Minecheck's `.jar` and one `.lua` script. One expectation that doesn't come true is enough for **FAILED**

**For scripts and AIs:** call `powershell -ExecutionPolicy Bypass -File modsitter.ps1 mymod.jar …`. It doesn't wait for a key at the end, as `Modsitter.bat` does. The
exit code is 0 for passed, 1 for failed, and 2 if it could not start.

## 🔎 Good to know

- **PASSED means:** the game started, and a world could be made, saved and opened again. It doesn't know what your mod should do. For that, look at the pictures or
  write a test
- Only Fabric, only Minecraft 26.3, only Windows. Every Minecraft version opens its window a little differently, so other versions need their own Modsitter
- It is version 0.1.1 and was made and tried on one PC, with Windows 11. If it doesn't work on yours, please [say so](https://github.com/booltian/modsitter/issues).
  The `log.txt` helps, but your Windows user name can be in it
- The game has no internet, and nobody is signed in. A mod that needs either won't work here
- A path with a `&` in it doesn't work when you drag files. Windows itself cuts it off there
- Big mod packs work too. One with 171 mods took about a minute here, with `-Memory 5 -Ports`. Only the mods are played, not the pack's own settings
- Forgot `modsitter.jar` in your mods folder? It does nothing unless Modsitter started the game

**For mod makers who start a finished mod with Gradle:** does Java crash on Windows, with no message at all? Fabric Loom's `ClientProductionRunTask` leaves out a
Java switch, `-XX:StackShadowPages=32`. Minecraft's own launcher sets it, and so does Loom for its [normal runs](https://github.com/FabricMC/fabric-loom/pull/1624).
I took that task's command line and started it directly, with my own test mods: 20 of 38 starts crashed without the switch, 0 of 40 with it. It
[happens without any mods too](https://github.com/PrismLauncher/PrismLauncher/issues/6073). Modsitter sets the switch.
The gap is [reported to Fabric](https://github.com/FabricMC/fabric-loom/issues/1705).

## 🙏 Others that play mods by themselves

Looked up on 31 December 2026. One of them may fit you better:

- [Fabric's client game tests](https://docs.fabricmc.net/26.3/develop/automatic-testing): the way to write real tests for your own mod. It shows its window
- [Minecheck](https://github.com/kirjorjos/Minecheck) by kirjorjos: scripted play for many versions and loaders, hidden too. Together with Modsitter your pointer stays
  where it is
- [mc-e2e](https://github.com/yuu1111/mc-e2e) by yuu1111: scripted play on Fabric, Forge and NeoForge, hidden too (page in Japanese)
- [mc-runtime-test](https://github.com/headlesshq/mc-runtime-test) by headlesshq: starts your mod on GitHub, for many versions and loaders
- [mc-cli](https://github.com/Th0rgal/mc-cli) by Th0rgal: for steering a running, hidden game with commands

Modsitter came out of making a mod with four creatures, Cozoa, whose worlds had to be played again and again beside other work.
It was made with an AI, Claude.

## License

[MIT](LICENSE). The Gradle wrapper in `source` comes from Gradle and is under the Apache License 2.0.

*Not an official Minecraft product. Not approved by or associated with Mojang or Microsoft.*
