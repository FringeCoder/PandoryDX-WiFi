# PandoryDX-WiFi

WiFi for a Pandora Box DX arcade cabinet that runs PandoryDX.

Copy games to the box from your browser instead of carrying the USB stick back and forth.

- **WiFi starts by itself** about a minute after you switch the box on.
- **A web page on the box** to add and delete games, to choose settings for each Amiga game and to restart the box.
- **SSH** for those who want it, with a key file only.
- **It looks after itself.** The box checks the connection every 10 seconds and repairs it. A WiFi stick that hangs is restarted.
- **An improved driver** for the AIC8800D80 chip, because the maker's own could crash the box. See [The improved driver](#the-improved-driver).
- **Nothing is installed on the SD card.** Everything is on the USB stick. Delete one folder to stop it.

This is a young project, made for and tested on **one** cabinet. Make a backup of your USB stick first.

## Will it work with my hardware?

### The box

| Box | Status |
|---|---|
| Pandora Box **DX 3A** (blue) with PandoryDX | Works |
| Other Pandora Box DX models with PandoryDX | Unknown. It can only work if the box has Linux kernel **4.4.159** |
| Boxes without PandoryDX | No, it needs PandoryDX to run scripts |

The driver is made for that one kernel version. On a box with another version it stops with `did not load` in the log, and the rest of the box keeps working.

### The WiFi stick

Best choice: a USB stick with the **AIC8800D80** chip. It is the only chip tested on a real box. The brand on the box says little: makers use different chips under the same name.

**Check your stick in Windows:** plug it in and open *Device Manager > Network adapters > your stick > Properties > Details > Hardware Ids*. `VID_368B&PID_8D85` means `368B:8D85`.

| WiFi stick | USB number | Status |
|---|---|---|
| UGREEN AX900 WiFi 6 (AIC version) | `368B:8D85` | **Works**, tested |
| Other sticks with the AIC8800D80 chip | `A69C:8D80`, `A69C:8D81`, `A69C:8D83`, `368B:8D83`, `368B:8D84`, `368B:8D88` | Should work, not tested |
| Some TP-Link, Mercury, Fast and Tenda sticks | `2357:014E`, `2357:014B`, `2357:014F`, `2604:001F` | In the driver's list, not tested |

#### Other chips: UNTESTED

Drivers for these chips are included, but **nobody has tried them on a real box yet**. The drivers load in an emulated copy of the box's kernel. If they really give WiFi is unknown.

| Chip | USB number, for example | WiFi | Status |
|---|---|---|---|
| MediaTek MT7601U | `148F:7601` | 2.4 GHz | **Untested** |
| Ralink RT5370, RT3070, RT3072, RT2870 | `148F:5370`, `148F:3070`, `148F:3072`, `148F:2870` | 2.4 GHz | **Untested** |
| Ralink RT5572 | `148F:5572` | 2.4 and 5 GHz | **Untested** |
| Realtek RTL8188CUS, RTL8192CU | `0BDA:8176`, `0BDA:8178` | 2.4 GHz | **Untested** |
| Realtek RTL8188EU, RTL8188EUS | `0BDA:8179` | 2.4 GHz | **Untested** |
| Realtek RTL8811AU, RTL8821AU | `0BDA:A811`, `0BDA:0811`, `0BDA:0821` | 2.4 and 5 GHz | **Untested** |
| Realtek RTL8812AU | `0BDA:8812` | 2.4 and 5 GHz | **Untested** |
| Realtek RTL8811CU, RTL8821CU | `0BDA:C811`, `0BDA:C820`, `0BDA:1A2B` at first | 2.4 and 5 GHz | **Untested** |
| Realtek RTL8812BU, RTL8822BU | `0BDA:B812`, `0BDA:B82C` | 2.4 and 5 GHz | **Untested** |

These need no firmware download: skip step 2. The full list of USB numbers is in [`sticks.txt`](stick/pandory_config/wifi/other/sticks.txt).

**Did you try one?** Please open an issue with the USB number and whether it worked. Add `wifi-log.txt`, but remove your network name first.

#### Not supported

All other chips, including RTL8814AU, RTL8188FU, RTL8188GU and other WiFi 6 chips. Some UGREEN AX900 sticks have a Realtek chip instead of the AIC chip.

### The USB hub

The game stick and the WiFi stick both need a USB port. If you have only one free, use a USB hub.

- A small hub without its own power supply is used in the test cabinet. It works, but the box's USB loses a message now and then. Whether power is the cause is not known.
- WiFi sticks can need a lot of power for a moment. If the log says `the wifi stick disappeared`, use a hub **with** its own power supply.

### Your network

WPA2, or WPA2/WPA3 mixed. A network with only WPA3 does not work.

## Set it up

You need a Windows, Mac or Linux computer and the FAT32 USB stick with your games.

### 1. Copy the files

1. Click **Code > Download ZIP** at the top of this page and unpack it.
2. Copy everything **inside** the `stick` folder to the root of your USB stick. You should then have `pandory`, `pandory_config` and `roms_pandory` there.

> **Does your USB stick already have a `pandory` folder?** Then PandoryDX itself runs from your stick. Don't overwrite that folder: leave out the `pandory` folder from this project and start WiFi by hand with **wifi-on**.

### 2. Get the firmware

Only for sticks with the AIC8800D80 chip. For the untested chips the firmware is already included.

The WiFi stick needs firmware from its maker. It is not included, because it comes without a clear licence to share it.

1. Open [saarp/CM762_Driver](https://github.com/saarp/CM762_Driver) and click **Code > Download ZIP**.
2. In that zip, go to `Linux/aic8800_linux_driver/fw/aic8800D80`.
3. Copy the **9 files** in it to `pandory_config/wifi/fw` on your USB stick. Not the folder, only the files.

To check them, compare with `SHA256SUMS.txt` in the `fw` folder.

### 3. Fill in your WiFi

Open `pandory_config/wifi.txt` on the USB stick in Notepad:

```
name=MyNetwork
password=my wifi password
web_password=something new
country=NL
```

- `name`: exactly as your phone shows it. Capitals matter.
- `web_password`: make one up, at least 4 characters. Don't reuse another password.
- `country`: two capitals.

### 4. Start it

1. Put the game stick and the WiFi stick in the box and switch it on.
2. Wait until the menu is there and run **wifi-on**. It is near the end of the game list.
3. After about a minute the screen shows the address, for example `http://192.168.1.50`. Write it down.

From the next start on, WiFi comes on by itself. You only need **wifi-on** to see the address again.

> **Are your USB games missing from the list?** The WiFi stick first shows itself as a small disk, and the box may take it for your game stick. Switch the box off, swap the two sticks and try again.

**Tip:** give the box a fixed address in your router (*DHCP reservation* or *static lease*). It is listed there as `pandora`.

## Add games

1. Open the address in your browser, with `http://` in front.
2. Log in with user name **`box`** and your `web_password`.
3. Choose a folder and drop your games on the page. Wait for **done**.
4. Click **Restart the box**. New games are at the end of the list.

`http://pandora.local` may work too, but not in every network.

### Amiga games

These need [PandoryDX-Amiga](https://github.com/FringeCoder/PandoryDX-Amiga) on the box.

- **No zipping needed.** Drop an `.lha`, `.hdf` or `.adf` on the page as you downloaded it. The page makes the zip, and puts the disks of one game together.
- **Settings for each game.** In an Amiga folder, every game has a **Settings** button next to *Delete*. There you choose the emulator, the Amiga model, the look of the screen (scanlines) and how often the picture is drawn. They work the next time you start the game. More settings are in the game itself: hold **D + E**.

## SSH (optional)

SSH is off until you add a key. There are no password logins.

1. Put your **public** key (the line that starts with `ssh-ed25519` or `ssh-rsa`) in a new file `pandory_config/wifi/ssh-keys.txt`. One key on each line.
2. Restart the box, or run **wifi-on**.
3. `ssh root@192.168.1.50`

Copy files with `scp -O`, with a capital O:

```
scp -O game.zip root@192.168.1.50:/media/usb0/roms_pandory/
```

You are `root`, so you can delete anything on the stick and the SD card.

## If it doesn't work

The screen shows why. The same text is in `pandory_config/wifi-log.txt` (last run) and `wifi-history.txt` (all runs) on the USB stick. After a crash there can be a `last-crash.txt` too.

| Message | What to do |
|---|---|
| `wifi stick not found` | Check the USB number of your stick, try another port or a powered hub |
| `no wifi device appeared` | With an untested chip: the driver probably does not work with your stick. Please open an issue |
| `the firmware files are missing` | See step 2 |
| `... did not load` | The box probably has another kernel version |
| `the wifi stick did not accept its program` | Compare the firmware files with `SHA256SUMS.txt`. Switch the power off for 10 seconds |
| `the wifi stick is stuck`, `does not answer`, `the driver is stuck` | Switch the power off for 10 seconds, so the WiFi stick loses its power |
| `... has an unknown chip` | The stick left its disk mode, but there is no driver for its chip |
| `the wifi stick disappeared` | Use a hub with its own power supply |
| `the router does not answer` (in the history) | Often the box is just busy. After about 3 minutes WiFi is started again |
| `network not found` | Check `name=` in `wifi.txt` |
| `login refused` | Check `password=`, or the signal is weak |
| `the router gave no address` | Restart your router, or check that it still has free addresses |

The logs don't contain your WiFi password, but they can show your network name. Remove that before you post a log. Logs from before 26 December 2026 can also have lines with `key:` in them. Those are temporary keys; remove these lines too.

## Update from an older version

Copy these from the `stick` folder over the ones on your USB stick, and restart the box:

- `pandory_config/wifi` (your firmware, SSH keys and logs in it stay, if you choose *merge* and not *replace the folder*)
- `roms_pandory/scripts/wifi-on.sh`

**Don't copy `pandory_config/wifi.txt`**, or you have to fill in your WiFi again.

## Stop or remove it

- **Stop the automatic start:** delete the folder `pandory` from the USB stick.
- **Remove everything:** also delete `pandory_config/wifi`, `pandory_config/wifi.txt` and `roms_pandory/scripts/wifi-on.sh`.

## Safety

- Use this only on a home network you trust. Never open it to the internet.
- The web page has a password but no encryption (`http`).
- Your WiFi password is on the USB stick as readable text. Remember that when you lend out or copy the stick.
- The web page can only reach the game folders and the settings of the Amiga games, not the scripts.

## How it works

| File | What it does |
|---|---|
| `pandory/pandory` | PandoryDX looks for this file on the stick at start-up. It puts the real Pandory from the SD card in place and starts WiFi in the background |
| `roms_pandory/scripts/wifi-on.sh` | Switches the stick to WiFi mode, loads the driver, logs in, starts the web page and SSH |
| `wifi-watch.sh` | Checks and repairs the connection |
| `cfg80211.ko`, `aic_load_fw.ko`, `aic8800_fdrv.ko` | WiFi for kernel 4.4.159, with the maker's own driver |
| `new/` | The improved driver, which is tried first |
| `other/` | Untested: drivers and firmware for other chips, and `sticks.txt` that says which USB number needs which driver |
| `wpa_supplicant`, `dropbear` | WiFi login and SSH |
| `boxweb`, `boxshow`, `boxtool` | Web page, text on the screen, small helper |

### The improved driver

On the test cabinet the USB sometimes loses a message between the box and the WiFi stick (`reason is unknown` in the kernel log). The maker's driver could not deal with that. Depending on the moment, WiFi did not start, stopped, or the whole box restarted. The improved driver (`src/aic8800-box.patch`):

- sends a lost piece of the firmware again, instead of giving up;
- drops damaged and unknown messages, instead of crashing on them;
- keeps listening after a USB error, instead of acting as if the stick was pulled out;
- can always be stopped and started again, also after a crash.

It was tested with an imitation WiFi stick that loses and damages messages on purpose, and since 27 December 2026 it is used on one real cabinet. That is still short. So **wifi-on** goes back to the maker's driver by itself at the third attempt, or when the last run was cut off. The log says `driver: improved` or `driver: first`. To always use the maker's driver, delete the folder `pandory_config/wifi/new`.

The box's kernel restarts the box when any program hangs for 2 minutes. **wifi-on** switches that off until the next start, so a hanging driver no longer resets your game.

### Build it yourself

On Ubuntu 24.04:

- `src/build-driver.sh` builds the drivers, both the maker's and the improved one. `src/kernel-4.4.159-dx3a.config` is the kernel configuration of the test box. For another kernel version, change `KERNEL` in the script and use the configuration of that box (`/proc/config.gz`).
- `src/build-tools.sh` builds the programs.

## Credits and licences

This project is under the GNU GPL version 2, see [LICENSE](LICENSE). It includes programs by others, under their own licences (see [licenses](licenses)):

- [Linux kernel for Rockchip](https://github.com/rockchip-linux/kernel), commit `8f3cd5ef`: `cfg80211.ko` and the MediaTek, Ralink and RTL8192CU drivers in `other/`, GPL version 2.
- Realtek's drivers, marked by their maker as GPL, with the firmware inside: [8821au](https://github.com/morrownr/8821au-20210708), [8812au](https://github.com/morrownr/8812au-20210820), [8821cu](https://github.com/morrownr/8821cu-20210916) and [88x2bu](https://github.com/morrownr/88x2bu-20210702), kept up to date by morrownr and others, and [8188eus](https://github.com/aircrack-ng/rtl8188eus) by aircrack-ng. The exact versions, and one small change in the last, are in `src/build-driver.sh`.
- Firmware in `other/fw`, unchanged from [linux-firmware](https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git): `rt2870.bin` and `mt7601u.bin` by Ralink/MediaTek, `rtl8192cufw*.bin` by Realtek. Not GPL, but free to share under the makers' terms, see the `LICENCE.*` files in [licenses](licenses).
- AIC8800 driver by AICSemi, from [saarp/CM762_Driver](https://github.com/saarp/CM762_Driver), commit `c04c75d`: marked by its maker as GPL. Built with `src/compat-4.4.h`. The one in `new/` is changed with `src/aic8800-box.patch`.
- [wpa_supplicant](https://w1.fi/wpa_supplicant/) 2.10, BSD licence.
- [Dropbear](https://matt.ucc.asn.au/dropbear/dropbear.html) 2026.95, MIT-style licence, changed with `src/dropbear-box.patch`.
- [libnl](https://www.infradead.org/~tgr/libnl/) 3.7.0, LGPL version 2.1, inside `wpa_supplicant`.
- The letters in `src/font.h` come from the default bitmap font in [Pillow](https://github.com/python-pillow/Pillow).
- [Poligraf/pandorydx-binaries](https://github.com/Poligraf/pandorydx-binaries) showed that extra kernel modules work on this box.

See also [PandoryDX-Amiga](https://github.com/FringeCoder/PandoryDX-Amiga), for Amiga games on the same box.

This is an unofficial hobby project, not connected to Team Pandory, 3A, UGREEN, AICSemi, Ralink, MediaTek or Realtek. Use it at your own risk.
