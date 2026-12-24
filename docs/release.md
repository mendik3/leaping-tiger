# Releasing Leaping Tiger

How to build the game for macOS, Windows and Linux, upload it to itch.io, and what to put on the itch.io page.

## What a release is

One Godot project gives four builds (presets in `export_presets.cfg`):

| Build | Preset | itch.io channel | What it is |
|---|---|---|---|
| `macos` | macOS | `mac` | `Leaping Tiger.app`, universal (Apple silicon and Intel), ad-hoc signed |
| `windows` | Windows | `windows` | `LeapingTiger.exe` (64-bit) |
| `linux` | Linux | `linux` | `LeapingTiger.x86_64` (64-bit) |
| `server` | Linux Server | `linux-server` | `LeapingTigerServer.x86_64` (the same game, exported with the `dedicated_server` feature and always started `--headless`) and `start_server.sh` |

Players do not need the dedicated server: any player can host a Room in their own game. The server is for a VPS that keeps Rooms open for everyone (ADR 0002, ADR 0011).

The presets leave out `tests/`, `tools/`, `docs/` and `build/`.

## Steps

1. **Set the version.** Edit `config/version` under `[application]` in `project.godot` (for example `0.2.0`). The main menu shows it in the corner, the builds are named after it and itch.io gets it as the build's version.
2. **Check the game.**
   ```sh
   godot --headless --path . --import
   godot --headless --path . --script res://tests/test_rules.gd   # ALL TESTS PASSED
   tests/smoke.sh                                                 # PASS
   ```
3. **Build.**
   ```sh
   tools/release/build.sh            # all four; or: tools/release/build.sh macos windows
   ```
   The builds land in `build/release/<version>/`: a folder per build (`macos/`, `windows/`, `linux/`, `server/`) and a zip of each (`LeapingTiger-<version>-macos.zip` and so on). `build/` is not in git.
4. **Try a build** before uploading. On the Mac, the smoke test can play matches with the exported game itself (headless, it must also quit with exit code 0):
   ```sh
   GAME_BIN="build/release/<version>/macos/Leaping Tiger.app/Contents/MacOS/Leaping Tiger" tests/smoke.sh
   open "build/release/<version>/macos/Leaping Tiger.app"
   ```
   and play a quick match in the opened game. The others need a Windows or Linux machine (or a friend).
5. **Upload** (you, from your own terminal; see below).
   ```sh
   ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh
   ```
6. **Tag the release**: `git tag v<version>` on the commit you built.

### Export templates

`build.sh` needs Godot 4.7.2 and its export templates, in `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` on a Mac (`~/.local/share/godot/export_templates/4.7.2.stable/` on Linux). If they are missing, install them from the editor (Editor > Manage Export Templates > Download and Install), or:

```sh
curl -L -o /tmp/godot_templates.tpz https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
unzip -q /tmp/godot_templates.tpz -d /tmp/godot_templates
mkdir -p "$HOME/Library/Application Support/Godot/export_templates"
mv /tmp/godot_templates/templates "$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
```

The templates must match the editor's version exactly.

### The app icon

`assets/icons/app_icon.png` (the logo emblem on a paper tile) is the macOS and Windows icon. It is made from `assets/icons/logo_emblem.svg`; after changing the emblem, run:

```sh
godot --headless --path . --script res://tools/release/make_icon.gd
```

### Signed Windows builds

Windows builds are signed for free by [SignPath Foundation](https://signpath.org), which signs open-source projects (the game is MIT, see `LICENSE`). Windows then names **SignPath Foundation** as the publisher. Signing happens only in CI: `.github/workflows/windows-release.yml` builds on a GitHub-hosted runner, uploads the unsigned build, sends a signing request to SignPath and waits up to an hour for an Approver to confirm it there. Without the `SIGNPATH_API_TOKEN` secret it uploads the unsigned build only.

SignPath's conditions ([terms](https://signpath.org/terms)) in short: everything in the repository is under an OSI-approved license (no proprietary parts, assets included); the people who sign are the people who own and maintain the repository; everyone on the team uses two-factor authentication on GitHub and SignPath; each release is approved by hand; and the download pages say "Code signing policy" and link to one.

Once, by the repository owner:

1. **Publish the code signing policy page** before applying. It is at [leapingtiger.koretz.space/code-signing](https://leapingtiger.koretz.space/code-signing) (a static Vercel site, kept outside this repository), linked as "Code signing policy" from the home page and from the itch.io page. SignPath requires on it: the line "Free code signing provided by SignPath.io, certificate by SignPath Foundation"; the team roles with their members (committers and reviewers, approvers); and a privacy statement ("This program will not transfer any information to other networked systems unless specifically requested by the user or the person installing or operating it." The game only connects to the Host a player chooses). Update the roles there when the team changes.
2. **Apply** at [signpath.org/apply](https://signpath.org/apply) with the repository, the itch.io page and the code signing policy page.
3. When approved, in SignPath:
   - install the SignPath GitHub App on the repository, and add the predefined **GitHub.com** trusted build system to the organization;
   - create the project `leaping-tiger`, link it to the GitHub.com build system and this repository;
   - add the artifact configuration `windows-zip`:
     ```xml
     <?xml version="1.0" encoding="utf-8"?>
     <artifact-configuration xmlns="http://signpath.io/artifact-configuration/v1">
       <zip-file>
         <pe-file path="LeapingTiger.exe" product-name="Leaping Tiger">
           <authenticode-sign/>
         </pe-file>
       </zip-file>
     </artifact-configuration>
     ```
   - use the signing policy `release-signing` (manual approval);
   - create a CI user with an API token, with Submitter rights on that policy.
4. In GitHub: Settings > Secrets and variables > Actions, add the secret `SIGNPATH_API_TOKEN` and the variable `SIGNPATH_ORGANIZATION_ID`. Other slugs default to the names above; set `SIGNPATH_PROJECT_SLUG`, `SIGNPATH_SIGNING_POLICY_SLUG` or `SIGNPATH_ARTIFACT_CONFIGURATION_SLUG` if yours differ.

For every release, push the tag (it must be `v` plus `config/version`, or the workflow stops), open the signing request in SignPath (the workflow log links it) and approve it. The signed zip is attached to the GitHub release.

**Upload the signed build, not a local one.** `tools/release/build.sh` on your machine makes an unsigned `.exe`; pushing that to itch.io would replace the signed one. Put the signed build in the folder `itch_push.sh` uploads, then push only that channel:

```sh
VERSION=0.2.1   # the release
rm -rf "build/release/$VERSION/windows" && mkdir -p "build/release/$VERSION/windows"
gh release download "v$VERSION" -R mendik3/leaping-tiger -p "LeapingTiger-$VERSION-windows.zip" -O /tmp/lt-windows.zip
unzip -q /tmp/lt-windows.zip -d "build/release/$VERSION/windows"
ITCH_TARGET=mendik3/leaping-tiger tools/release/itch_push.sh windows
```

For the other channels, build those targets locally (`tools/release/build.sh macos linux server`), not `windows`.

The `.exe` carries its product name, company and version (`application/product_name`, `application/company_name` in the Windows preset; the version is `config/version`), which SignPath checks.

### Uploading to itch.io

Once, by hand:

1. Make an itch.io account and a new project (Kind: Downloadable). Its address gives the target: `https://yourname.itch.io/leaping-tiger` is `yourname/leaping-tiger`.
2. Install [butler](https://itch.io/docs/butler/) and run `butler login`.

For every release:

```sh
DRY_RUN=1 ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh   # shows what would go where
ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh             # asks, then uploads
ITCH_TARGET=yourname/leaping-tiger tools/release/itch_push.sh macos       # one build only
```

It pushes each build folder to its channel with the version from `project.godot`. For a signed Windows release, first put the CI-signed build in the `windows` folder (see Signed Windows builds), or leave `windows` out. butler uploads only what changed since the last push. On the project's Edit page, tick the right platform for each upload the first time and mark `linux-server` as "Other" or hide it if you would rather not offer it.

### Known limits of these builds

- **macOS: not notarized.** The app is ad-hoc signed, so a Mac that downloaded it in a browser refuses to open it at first. The player opens it once, then allows it in System Settings > Privacy & Security > Open Anyway (or runs `xattr -dr com.apple.quarantine "Leaping Tiger.app"`). Installing through the itch.io app avoids this. To remove the warning, join the Apple Developer Program and turn on notarization in the macOS preset.
- **Windows: not signed.** SmartScreen shows "Windows protected your PC"; the player picks More info > Run anyway.
- **macOS bundle identifier** is `games.leapingtiger.game` (macOS preset, `application/bundle_identifier`). Change it to a domain you own before the first public release; changing it later moves where macOS keeps the app's permissions.
- **Linux** builds are x86_64 only. A VPS on ARM needs `binary_format/architecture="arm64"` in the Linux Server preset.
- Only the macOS build can be run on the Mac that builds it. Try the Windows and Linux builds on their own systems before a public release.

## Running the dedicated server

Unzip `LeapingTiger-<version>-server.zip` on a Linux machine and run:

```sh
./start_server.sh              # UDP port 7777
PORT=7800 ./start_server.sh    # another port
```

Open that UDP port in the firewall. A small VPS (1 vCPU, 512 MB) is enough. Players pick Play > Join and type the server's address and the Room's 4-letter code. The Docker image in the repository's `Dockerfile` does the same from the source.

## Draft itch.io page

**Title:** Leaping Tiger

**Short description / tagline:**
Kung fu animals knock each other off floating arenas. A fast online party brawler for 2 to 4 friends.

**Classification:** Game, Downloadable. Genre: Action / Fighting. Tags: multiplayer, online, party-game, brawler, animals, kung-fu, local-bots, 3d. Platforms: Windows, macOS, Linux.

**Body:**

> **Prove your worth.**
>
> Leaping Tiger is a party brawler where kung fu animals fight on small floating arenas. Nobody has a health bar. Every hit wears down your Balance and sends you sliding, and the lower your Balance, the further you fly. The last fighter still on the arena takes the round. First to three rounds wins the match.
>
> Charge a swing and let go at the right moment. Roll out of the way. Tap a parry just before a hit lands and send the attacker flying instead. Then use your animal's signature move when it counts.
>
> **Features**
>
> - **Twelve fighters**, each with its own club, trait and signature move: Master Bao the panda rolls into a growing dumpling, Captain Salmon the bear hooks you with a fishing line, Jade Rabbit burrows under the arena and comes up with a power chord, Auntie Yaya the duck glides back from a ring-out under her umbrella.
> - **Online for 2 to 4 players.** One player hosts, friends join by address. Rollback netcode keeps your own moves instant.
> - **Play alone against bots**, or add bots to fill an online Room.
> - **Eight arenas**, from a plain dojo to arenas that fight back: a zen garden, a frozen pond, a bamboo grove, a tea house roof, a hot spring, a volcano rim and a lantern raft, each with its own hazard and its own music.
> - **Twists**: falling coconuts, a little Nian dragging a firecracker string across the arena, an earthquake that throws everyone about, a golden peach and a gong that makes every hit harder. Turn them off for a pure duel.
> - **Teams**: two against two.
> - **Sudden death**: when a round runs long, the arena shrinks.
> - An original soundtrack in a Chinese pentatonic style, one track per arena.
> - The music is AI-generated (Google Lyria 3), and so are the referee's and the Giant AI's voices (OpenAI gpt-audio); the sound effects are synthesised in code.
> - The fighters and arenas you play with are built in code. The arena pictures in the menus, and this page's cover and key art, are AI-generated (Google Nano Banana 3) from renders of the game's own models.
>
> **Controls** (keyboard and mouse)
>
> | | |
> |---|---|
> | WASD | Move |
> | Hold left mouse, release | Charge a swing and hit toward the cursor. Fully charged, it spins and hits all round |
> | Space | Dodge |
> | Space with a full charge | Flash Cut: a slicing dash along your aim |
> | Shift or right mouse | Parry: tap just before a hit lands |
> | E, Q or middle mouse | Signature move |
> | Esc | Match menu |
>
> **How to host and join**
>
> - **Host:** Play > Host match. Your game hosts the Room. Give your friends your IP address. Over the internet, forward UDP port 7777 on your router to your computer (or use a VPN such as Tailscale or ZeroTier and give them that address).
> - **Join:** Play > Join, type the host's address and press Join.
> - **Alone:** Play > Quick match, choose how many bots.
> - In the Room everyone picks a fighter; the host picks the arena and presses Start match once 2 to 4 fighters are in.
> - A dedicated server for Linux is included as a separate download for anyone who wants to keep Rooms open on a VPS. Players join it with its address and the Room's 4-letter code.
>
> **Opening the game the first time**
>
> - **macOS:** the app is not notarized by Apple. Open it once, then go to System Settings > Privacy & Security and press Open Anyway. The itch.io app does this for you.
> - **Windows:** if SmartScreen appears, choose More info > Run anyway.
> - **Linux:** make the file executable (`chmod +x LeapingTiger.x86_64`) and run it.
>
> Made by the Leaping Tiger friends. [Code signing policy](https://leapingtiger.koretz.space/code-signing): free code signing provided by SignPath.io, certificate by SignPath Foundation.

**Before publishing:** read the feature list against the version you upload and remove any line that is not true of it. Keep the AI-music, AI-voice and AI-art lines, and answer yes to itch.io's AI generation disclosure (Edit game page) for both graphics and audio: the music is made with Lyria 3 ([ADR 0019](adr/0019-music-through-openrouter.md)), the spoken lines with gpt-audio (see [audio.md](audio.md#voice)), the menu portraits, Arena splashes and the page art with Nano Banana 3. **Page art:** `tools/art/promo/itch_cover.jpg` (630 x 500) is the cover image, `key_art.jpg` (1920 x 1080, logo top left) the banner or first screenshot, `capsule.jpg` (616 x 353) for anywhere a wide capsule is asked for; the `_clean` versions have no logo. Remake them with `python3 tools/art/make_images.py`. Training and the tutorial are left out because they are not in the game yet. Gamepads work (controls are rebindable in Settings > Controls); add a line for them if you like. Add screenshots and the trailer (`tools/trailer/`).
