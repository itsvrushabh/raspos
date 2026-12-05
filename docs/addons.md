# RaspOS Addons (`awesome-raspberry-pi` Catalog)

Optional software packs mapped from [thibmaek/awesome-raspberry-pi](https://github.com/thibmaek/awesome-raspberry-pi) onto native **Alpine Linux `edge` (`apk`)** packages.

By default (`addons: ""` in [prompt.md](../prompt.md)), none are installed so `MIN` stays minimal in idle RAM and storage.

## Available Addon Packs

| Addon | `awesome-raspberry-pi` Inspiration | Packages |
| :--- | :--- | :--- |
| `docker` | balenaOS, HypriotOS, containerized Home Assistant, AdGuard Home, Pi-hole, NextCloudPi, OctoPi, Mainsail | `docker`, `docker-cli-compose` |
| `podman` | Daemonless OCI containers | `podman` |
| `vpn` | PiVPN, Drago, Tailscale mesh | `wireguard-tools`, `tailscale` |
| `router` | RaspAP-webgui, OpenWRT, PiFi, ndm, TorTiPi | `hostapd`, `dnsmasq`, `iptables` |
| `nas` | OpenMediaVault, nook, Ceph/storage hosts | `samba`, `nfs-utils`, `smartmontools`, `btrfs-progs` |
| `iot` | Home Assistant MQTT, RPi Motor Library, Relayboard Control, I2C/GPIO | `mosquitto`, `i2c-tools`, `libgpiod`, `python3`, `py3-pip` |
| `monitoring` | Pi Temperature Exporter, stressberry, WebStation SYSMON, RPI tempmon | `prometheus-node-exporter`, `lm-sensors`, `stress-ng` |
| `audio` | moOde, Volumio, RuneAudio, SamplerBox | `mpd`, `mpc`, `alsa-utils`, `shairport-sync` |
| `media` | LibreELEC, OSMC, RelayTV, motionEye, pi-timolo | `kodi`, `ffmpeg`, `v4l-utils` |

## Build-Time Installation

Set `addons` in [prompt.md](../prompt.md):

```markdown
- addons: docker,vpn,monitoring
```

Or pass `--addons` on the CLI:

```bash
sudo ./build.sh --profile min --addons docker,vpn
sudo ./build.sh --profile tui --addons all
```

## On-Device Installation (`raspos-apps`)

Inspired by `Pi-Apps` and `PiKISS`, `TUI` and `DESKTOP` images include `/usr/local/bin/raspos-apps` so you can keep images tiny and install packs on demand after booting:

```sh
raspos-apps list
raspos-apps info docker
doas raspos-apps install docker iot monitoring
```
