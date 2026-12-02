# Kapsule verification on a real host

The automated tests in `tests/` cover the backend logic and the D-Bus flow against
`tests/kapsule-mock.py`. They cannot cover the real `kapsule-daemon`, because it
needs Incus, a running daemon, and a host system bus. Run this checklist on a
machine that has Kapsule installed (for example KDE Linux) before releasing a
Kapsule-related change.

Record the result of each item as **verified** or **not verified**.

## Preconditions

```bash
systemctl is-active kapsule-daemon          # expected: active
busctl --system list | grep org.kde.kapsule # expected: org.kde.kapsule
kapsule list                                # expected: current containers or "No containers found."
```

Kapsule is version 0.2.1 on the verification host. The client was implemented
against that version's introspection data; re-check the surface if a major
version appears:

```bash
busctl --system introspect org.kde.kapsule /org/kde/kapsule
```

## Checklist

1. **Detection** — start Kontainer. The header shows the container list, not
   "No container backend available".
2. **Listing** — every container from `kapsule list` appears as a card with the
   "Kapsule" label, and its running/stopped state matches `kapsule list`.
3. **Mixed backends** — with a Distrobox container of the same name present,
   both cards exist independently. Starting one must not spin or block the other.
4. **Terminal** — "Open Terminal" on a Kapsule card opens a Konsole window inside
   the container. Konsole's container awareness indicator (OSC 777) should name
   the container.
5. **Start/Stop** — stopping a running container and starting it again both
   update the card without a manual refresh. The spinner clears on completion.
6. **Remove** — removing a container deletes it; it disappears from both the
   card list and `kapsule list`.
7. **Create** — "Create… → Kapsule Container…":
   - the option sections mirror the daemon (`GetCreateSchema`): D-Bus
     Integration, Host Mounts, and the GPU section when the host has one;
   - toggling "Session Mode" enables "D-Bus Multiplexer", which stays disabled
     otherwise;
   - adding two directories under "Additional Mounts" mounts both in the created
     container;
   - creating with an existing name is rejected before the daemon is called.
8. **Error surfacing** — create a container with an image that does not exist
   (for example `images:not-a-distro/1.0`). The daemon's message must appear in
   the error dialog, not a silent failure.
9. **No Distrobox** — on a host without Podman/Docker, only the Kapsule backend
   is offered and the Distrobox-only actions (Install Package, Manage
   Applications, Manage Binaries, Upgrade, Clone, Reboot) are hidden.
10. **Flatpak** — repeat items 1–5 with the Flatpak build. If Kapsule is not
    detected, confirm the manifest still carries `--system-talk-name=org.kde.kapsule`.

## Known upstream limitations (not Kontainer bugs)

- **Images without GNU `su`** (for example Alpine with BusyBox): `kapsule enter`
  fails because the daemon runs `su -l -w <vars>`, which BusyBox does not
  support. Kapsule reports this; Kontainer only launches `kapsule enter`.
- **No restart operation**: the daemon has no restart method, so Kontainer's
  "Reboot Container" for Kapsule stops the container and refreshes the list.
- **No resource stats**: the daemon exposes no stats endpoint, so the optional
  CPU/RAM line is hidden for Kapsule containers.
- **Shared instance list**: the verified daemon lists Incus instances without
  filtering to Kapsule-managed ones. Kapsule owns the removal path, and
  Kontainer deletes through Kapsule, which removes whatever Kapsule reports.