# Generated source assets in Git LFS

The generated-asset pipelines (voices, ADR 0017; art, ADR 0018; music, ADR 0019) keep what a model delivered as the source, and the files the game loads are made from it by our scripts. Those sources are large binaries that are rarely edited and never merged: the 20 Lyria songs of the soundtrack are 76 MB, the voice takes 26 MB, and concept sheets and mesh trials add more. In plain git each version of each file stays in every clone forever. This records where such files live.

## The decision

- **Generated source files go in Git LFS**: the full songs in `tools/audio/music_takes/` (`*.mp3`), the voice takes in `tools/audio/voice_takes/` (`*.wav`), the images in `tools/art/images/`, and the concept sheets and trials in `art/concepts/` and `art/trials/` (images, `.glb` meshes and audio clips). Git keeps a small pointer per file; the content lives on GitHub's LFS storage and is fetched on checkout. The patterns are in `.gitattributes`.
- **Their manifests stay in plain git**: model, prompt, seed, cost, measured values and cut points are small text that is read and reviewed like code.
- **What the game loads stays in plain git** (`assets/`): the loops and Oggs are what a build needs, they are small (the music folder is about 24 MB), and every Godot export and CI job uses them. This moves to LFS only if `assets/` grows well beyond that.
- **Review material stays out of the repository**: comparison pages, sample videos and extracted old versions are rebuilt by the scripts (`make_music_lyria.py page`) or published elsewhere, not committed.
- **Rollout**: the music takes move with the soundtrack (PR #11), before its MP3s ever reach `main`'s history. The voice takes, the art images and the first concept sheets (PR #10's pangolin set) moved in the next change: all current files are now LFS pointers. They were already in `main`'s history, and their old versions stay there in plain git (rewriting `main` would break every open branch). The scripts that read these files (`make_voice.py`, `make_images.py`) stop with a `git lfs pull` hint when they find a pointer file.
- **Set-up**: `git lfs install` once per machine (Git LFS 3 or later). A checkout without it gets pointer files: the game still builds and runs, but `make_music_lyria.py ship` and `page` need the songs, `make_voice.py` needs the voice takes for any render, and `make_images.py` needs the images to compose.

## Constraints found

- **Quota**: GitHub Free gives each account 10 GiB of LFS storage and 10 GiB of bandwidth a month (December 2026); usage counts against the repository's owner. The soundtrack's sources are well under 1 % of that.
- **Forks**: GitHub refuses LFS uploads to a public fork until the root repository's network already holds LFS objects or the pusher can write to the root ("can not upload new objects to public fork"). So the first LFS objects have to be pushed by someone with write access to `mendik3/leaping-tiger`; after that, contributors can push LFS from their forks.

## Considered Options

- **Plain git** (as the voice takes are today): nothing to set up, but every song and every redone song is in every clone for good, and the history only grows as tracks are recut or redone.
- **Perforce Helix Core or Unity Version Control (Plastic SCM)**: what larger studios use for binaries, with file locking and partial checkouts, but a second system, server and set of accounts for a few friends, and Godot's tooling, CI and GitHub reviews all assume git.
- **A bucket keyed by content hash** (DVC, or a GitHub Release used as storage), with only the manifest in git: the most precise fit for files that are generated once and never edited, but it needs its own credentials or download step, and the files would depend on one account outside the repository.
- **Not keeping the sources at all**: rejected by ADR 0019. A model asked again gives a different song, so a loop could never be recut.
