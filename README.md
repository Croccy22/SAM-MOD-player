# SAM MOD player

[![build](https://github.com/stefandrissen/SAM-MOD-player/actions/workflows/ant.yml/badge.svg)](https://github.com/stefandrissen/SAM-MOD-player/actions/workflows/ant.yml)

## Structure

- boot
- loader
- burstplayer
- demo
- tracker
- example

### boot

This autoboot file will load the loading screen, all code and then start the SAM MOD player.

### loader

This is the initial front end. It provides a screen to select the output device:

- [saa1099 sound chip](https://www.worldofsam.org/products/saa1099)
- [samdac](https://www.worldofsam.org/products/samdac)
- dac
- [blue alpha sampler](https://www.worldofsam.org/products/sound-sampler)
- [quazar soundcard](https://www.worldofsam.org/products/quazar-surround)
- colour lookup table
- SAMantha, the FPGA sample engine (see below)

And the type of Amiga the mod was intended for:

- pal
- ntsc

Once these have been selected, the burst player code is generated.

The disk (or mass storage device) is then scanned for mod files, the drive can be changed or rescanned. Mass storage device records can be selected with cursor left or right, when holding shift the selection jumps 10 records, when holding symbol the selecting jumps 50 records.

When a file is selected, it is loaded and the "demo" starts.

#### multi-part mods

A mod too big for one disk or B-DOS record (about 795K) can be split into parts, which needs external memory (megabyte interface) to load. The parts are named `NAME.1`, `NAME.2` and so on up to `NAME.9`, where `NAME` is up to 8 characters.

- on mass storage, put each part in the next record: part 1 in record n, part 2 in record n+1, ...
- on floppy, put each part on its own disk; the loader asks for the next disk

Only part 1 shows in the file list, with the size of the whole mod. When moving through records with cursor left or right (also with shift or symbol), records that hold only later parts are skipped: the selection carries on in the same direction to the next record that is empty or holds anything else, or stops at the first or last record. Loading stops once the size given by the mod header has been loaded, so no end marker is needed. If a part cannot be found, or the mod will not fit in the external memory fitted, a message is shown and the loader returns to the file list.

`tools/split_mod.py` splits a mod into parts, writing one disk image per part:

```
python3 tools/split_mod.py bigsong.mod --name BIGSONG --out parts
```

`tools/test_multipart.py` runs the assembled loader code in a Z80 emulator (`pip install z80`) against the split images to check that every byte is loaded back in place.

The multi-part code lives in the top 2K of the screen page (`multi.part.base`, 0xb800), which mode 2 does not use, since the loader page is full. The loader file therefore starts at 0xb800 and is loaded there by boot.

#### ADOS

Under ADOS (Adrian Brown's DOS for FAT cards, hard drives and floppies, version 1.0 and later), boot loads one more file, `ados`, over the loader's msdos code (`src/loader/ados.s`), and the file list becomes a folder browser:

- **MODs are single files** in any folder of a FAT drive, with long names (`Space Debris (Captain).mod`), or CODE files on a SAM disk or inside a disk image. Each file is opened and its header checked, as on the other DOSes; other files aren't listed.
- **Folders and disk images** (any 800K file) are listed as `<DIR>`: RETURN goes into them, `..` goes back up (out of an image too). The path shows as the drive label.
- **Loading** reads the whole file through ADOS's stream hooks, into internal memory or, with a megabyte interface, into external memory.

To run the player from a card, copy the player's disk image to it and, under ADOS, `DIR = "MODPLAY.MGT"` then `BOOT`. The list opens outside the player's disk image: in the folder you last played a MOD from (kept in `\.samfpga\MODPLAY.CFG`, a one-line text file with the path, in the samfpga interface's hidden folder: the interface makes it, or make it once with `OPEN DIR "\.samfpga"`), or else in the folder that holds the image. Multi-part MODs aren't needed under ADOS: a MOD of any size the memory takes is one file.

How the overlay works: it lists a folder by catching what ADOS's directory hook prints (the ROM's K and S channels are pointed at a routine that stores the text in the mod page), keeps each entry's line in that listing so the full name can be found again, and sets DVAR 48 around its hooks so ADOS gives errors back instead of stopping the loader. It keeps fat.s's entry points and the variables the rest of the loader uses at the same addresses, so it is assembled with the loader's symbols (`build.xml`, or `tools/build_ados_test.sh` for a disk with no DOS on it). The loader keeps the overlay's address in its last two bytes below 0xc000 for boot.

#### Radio Station (ADOS and the samfpga board)

With the samfpga board's comms port there (its ESP32 on Wi-Fi), every FAT folder's list starts with `(RADIO) Radio Station`. Choose it and the player plays random MODs one after another. The board's ESP32 finds them on Modland and keeps three ready in `\RADIO` on the card; the player asks for each over the comms port (`AT$RADIO` commands) and loads it as a chosen MOD. The board's MOD Radio web page can drive it too: Start radio (with the player at its file list, in a folder on the card), Next tune (as N) and Stop radio (as ESC) send one byte each over the comms port (0x11, 0x10, 0x12).

- A tune stops at its end. A `B` jump back to a position already played counts as the end (`disable.pos` 2, `next.position` in `tracker.s`). It also stops after 7 minutes at most.
- While a tune plays:
  - **F** keeps it: the board moves it to `\MODS\FAVOURITES\Artist - Title.mod`;
  - **N** plays the next tune;
  - **ESC** stops the radio and goes back to the file list.
- The loader's side is `src/loader/radio.s`, in the multi-part code's 2K, with its variables (`radio.vars` in `memory.i`) shared with the demo. The demo's side is `radio.demo.start` and `radio.demo.poll`. The commands and the board's side are in samfpga's `docs/radio.md`.
- `tools/test_radio.py` tests it in a Z80 emulator, with a pretend ESP32 on the comms port: the loader's radio, the demo's keys and time limit, and the end of a tune in `next.position`.

#### The web page's keys (the samfpga board)

Every key on the board's Input tab works in the player: `src/keys.s` takes them from port 200, one a pass, and shows each as held down for that pass, so the tests of the real keyboard's rows see it too (`keys.in`, `keys.status`). `boot.s` puts it in the screen page at 0x9f40, where the loader and the demo both see it. `AT$KEYS=3` at the start and at each file list asks the board for them, `AT$KEYS=0` at the end gives them back.

### SAMantha

SAMantha is an Amiga Paula-style four-channel sample player in the Tang Nano 20K expansion, on ports 0xC0 and 0xC1 ([register layout](docs/sample-engine.md)). It reads the samples straight from the external memory it provides and mixes them itself, so MODs play at full quality instead of the burst player's 10.4 kHz.

- The device screen lists it as "SAMantha" and shows "absent" (and won't select it) unless the engine's identification register answers and external memory is fitted. When it is usable, the player skips the device and PAL/NTSC screens and starts at the file list with SAMantha and PAL; hold any key while it loads to get the screens.
- The tracker is unchanged apart from small hooks that record each channel's note starts, period, volume and sample (`se.channels` in `memory.i`, patched in by `se.patch` at init).
- For this device `burstplayer.create` still makes a screen-device burst player for its tables and helper routines, then `engine.setup` (`src/devices/engine.i`) replaces its run time: a 50 Hz frame interrupt that sets the frame palette and screen, calls the tracker, then sends the channels to the engine.
- The run time keeps ProTracker's sample start and length per channel, so sample offset (9xx) behaves as on the Amiga (it carries over to later notes without an instrument number, and an offset past the end leaves one word). Effect E0x switches the engine's Amiga filter.
- Samples are left exactly as in the file (no runways); `install.engine.low` fills in the sample table as ProTracker plays each sample.
- Stereo: every tune starts at a separation of 25% (SEPARATION 64: each channel 62.5% on its own side, 37.5% on the other, softer than the Amiga's hard left/right on headphones). Key S steps 100, 75, 60, 50, 25 and 0% (mono); the tracker screen (F4) shows it as `Sep:` in place of the volume, which this device doesn't use, and the choice is kept for later tunes until a reboot. `tools/test_stereo.py` checks it in the emulator.
- Equaliser: key E on the tracker screen (F4) steps through off, bars (to start with) and scope (`src/devices/eq.i`). It runs in the burst page where the volume tables are for other devices. The bars are the attributes' paper, coloured down the screen by three line interrupts, from SAMantha's PEAK registers; the scope is drawn in ink 7 wherever there's no text, from the sample bytes each channel is playing, about 10 times a second or more. Neither touches the text, and interrupts are never off (a lost one slows the tune): a frame interrupt in the middle of a write sends it back to look again. The board keeps the setting (`AT$RADIO=EQ`).

`tools/test_engine.py` runs the assembled player for this device in a Z80 emulator, captures the engine register writes and renders them through a model of the engine to a WAV file. `tools/solo_mod.py` and `tools/compare_audio.py` compare that, channel by channel, with OpenMPT (`openmpt123`).

### burstplayer

This generates the code for the burst player based on the output device:

- ports
- channels
- manual timing

The burst player outputs the samples from the sample buffers to the output device.

The playback rate is 10,400 Hz, this is achieved by outputting sample data 208 times a frame, this is once every 1.5 scan line.
During the border area, timing is manual.  During the screen area line interrupts are set every 3 lines, the first output is on
the line interrupt, the second is timed manually at 1.5 line, after which control is given back to the "demo" until the next line
interrupt occurs.

### demo

This shows information on the module being played via various screens:

- help (f1)
- samples short (f2)
- samples detailed (f3)
- tracker (f4) - initial
- supported effects (f5)
- sample debug info (f6)

### tracker

This is the tracker. It is called every frame.
It reads the pattern and sample information and fills the pointers for the sample playback buffers.

### example

This is a simple example that replaces the "demo".

## compiling

Ant is used to invoke [pyz80](https://github.com/simonowen/pyz80) for assembling, this can be executed from Eclipse or Visual Studio Code.

"all" will assemble loader, demo, burstplayer and tracker, the four object files are then assembling boot which produces an autoboot disk image.
SimCoupe is then started with the disk image.

The properties used to find python, pyz80 and [SimCoupe](https://www.simcoupe.org/) are at the top of the build.xml file.
