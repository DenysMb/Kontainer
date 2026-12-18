<div align="center">
  <img src="src/assets/io.github.DenysMb.Kontainer.svg" width="128" height="128" alt="Kontainer Icon"/>
  
  # Kontainer
  
  **Graphical user interface for Distrobox container management**
  
  A native KDE application for managing Distrobox containers with ease
  
</div>

---

## About

Kontainer is a native KDE application that provides a user-friendly graphical interface for managing Distrobox and Kapsule containers. Built specifically for the KDE Plasma desktop environment, it integrates seamlessly with your workflow and makes container management simple and intuitive.

### Features

- **Container management** - Create, delete, clone, start, stop, and reboot containers with ease
- **Terminal integration** - Open terminal sessions inside containers using your preferred terminal emulator
- **Package management** - Install package files directly into containers with automatic package manager detection
- **Desktop integration** - Export and unexport applications from containers to your host desktop
- **Advanced creation options** - Custom images, additional arguments, custom home directories, and volume mounting
- **Assemble support** - Import container configurations from distrobox.ini manifest files
- **Native KDE integration** - Built with Qt/QML and Kirigami for seamless Plasma desktop experience
- **Visual clarity** - Color-coded container listing based on distribution with optional container icons
- **Kapsule support** - List, create, start, stop, remove and enter Kapsule containers (Incus-based, used by KDE Linux). Options come from the Kapsule daemon itself, so new daemon options appear automatically

## Installation

### Flathub (Recommended)

The easiest way to install Kontainer is through Flathub:

[![Download on Flathub](https://flathub.org/api/badge?svg)](https://flathub.org/apps/io.github.DenysMb.Kontainer)

Or via command line:
```bash
flatpak install flathub io.github.DenysMb.Kontainer
```

### Building from Source

For build instructions, see [BUILD.md](BUILD.md).

## Requirements

At least one container backend must be available; Kontainer shows both when both are installed.

**Distrobox backend**
- Distrobox
- Podman or Docker

**Kapsule backend**
- A running `kapsule-daemon` (`systemctl status kapsule-daemon`)
- The `kapsule` command-line tool on the host

**Always required**
- A terminal emulator

Both backends are detected at runtime. Run as a Flatpak, Kontainer reaches the Kapsule daemon through the host session bus, which the manifest allows with `--system-talk-name=org.kde.kapsule`.

## Screenshots

<img width="830" height="658" alt="Screenshot_20251102_123101" src="https://github.com/user-attachments/assets/1399b1e2-1c95-42d0-8d2d-c9aeb8159dca" />
<img width="830" height="658" alt="Screenshot_20251102_123136" src="https://github.com/user-attachments/assets/93cbf483-4b48-4f63-a6e5-efad71416799" />
<img width="830" height="658" alt="Screenshot_20251102_123220" src="https://github.com/user-attachments/assets/827aa8af-976e-43b2-8653-c096d694cf20" />
<img width="830" height="658" alt="Screenshot_20251102_124023" src="https://github.com/user-attachments/assets/4ac20850-79ab-4226-bb92-9383691163fa" />
<img width="730" height="558" alt="Screenshot_20251102_123338" src="https://github.com/user-attachments/assets/799dc5e4-a92a-4f30-ad1e-c98cd719018d" />

## License

This project is licensed under the GPL-3.0-or-later License - see the LICENSE file for details.

## Credits

- Icon by [@Micro856](https://github.com/Micro856) - Thank you for the contribution!
