# MiniDesk

**English** · [简体中文](README.zh-CN.md)

MiniDesk is a macOS menu bar app for using an iPad as a Mac display. Press **Control + Option + Command + I** to reconnect a nearby iPad over Sidecar. Before you leave home, use the Remote tab to check whether the Mac is ready for a remote desktop session.

| Sidecar at your desk | Remote access checks |
| --- | --- |
| ![A saved iPad mirroring the Mac desktop](docs/sidecar.en.png) | ![Tailscale, Screen Sharing and sleep checks](docs/remote.en.png) |

## Build and open

You need an Apple silicon Mac running macOS 14 or later, an iPad compatible with [Apple Sidecar](https://support.apple.com/en-us/102597), and Apple’s Command Line Tools or Xcode. If you need the compiler, run `xcode-select --install` first.

```sh
git clone https://github.com/Jemmy-Chen18/MiniDesk.git
cd MiniDesk
./build.command
open build/MiniDesk.app
```

If you downloaded the source ZIP, extract it and run `zsh build.command` from the extracted folder. The script compiles Swift and Objective-C, creates the app icon and verifies a local ad hoc signature. The app is not notarized. No third-party packages are required to build it.

MiniDesk follows your preferred supported language. Use **简体中文** or **English** at the bottom left to switch immediately. The **Guide** button opens the matching offline guide. Close the window to leave MiniDesk running in the menu bar.

## Connect a nearby iPad

1. Sign in on both devices with the same Apple Account and enable two-factor authentication. For a wired connection, unlock the iPad, use a USB data cable and tap **Trust**. For wireless use, enable Wi-Fi, Bluetooth and Handoff.
2. Click Refresh on the **Sidecar** tab. Select the iPad, choose **Mirror** or **Extend**, and click **Connect iPad**. To change an existing session, click **Apply layout**.
3. A star marks the saved iPad. The shortcut targets that device. If none is saved, a single available iPad is required. Pressing the shortcut again keeps an existing session connected.

For optional login startup, move the app to Applications before enabling **Open at login**. The separate **Connect to saved iPad at launch** switch looks for your device for about a minute.

**Keep a backup display available.** Sidecar depends on a logged-in session. Do not rely on it for first setup, cold boots or FileVault unlock. One-click control uses the undocumented SidecarCore framework and can break after an OS update. Use **System Settings → Displays → + → Mirror or extend to** as a fallback. MiniDesk changes layouts only when it can identify the iPad in a two-display setup.

## Prepare for remote access

macOS Screen Sharing serves the desktop. MiniDesk checks local readiness and can prevent idle sleep for 2, 8, 24 or 72 hours. You control installation, access permissions and sign-in.

1. Join the Mac and iPad to the same trusted [Tailscale network](https://tailscale.com/download). Install [Screens 5](https://apps.apple.com/app/id1663047912) on the iPad. Screens offers in-app purchases.
2. In **System Settings → General → Sharing**, review [Screen Sharing permissions](https://support.apple.com/guide/mac-help/mh11848/mac). Allow only your Mac account. Keep legacy VNC password access disabled. Avoid forwarding port 5900 on the router. Screen Sharing can also be reachable on the LAN.
3. Refresh **Remote**. When Tailscale reports an online private IPv4 address and the local Screen Sharing service responds, scan the connection QR code or paste the link into [Screens Quick Connect](https://help.edovia.com/en/screens-5/features/url-schemes). If this iPad is the only screen, note the host and username, disconnect Sidecar, then enter them manually using **Mac User** authentication.
4. Test from a phone hotspot before leaving. Lock the Mac, reconnect and verify you can control it. Keep the Mac online and logged in. The [macOS Tailscale app depends on a user session](https://tailscale.com/docs/how-to/run-unattended). A local check cannot verify the full remote path.

For setup, a travel checklist and troubleshooting, open [Guide.en.html](docs/Guide.en.html) locally in a browser or use **Guide** in the app.

## Privacy and maintenance

- Device preferences stay on the Mac. MiniDesk generates QR codes locally. Connection links contain the username, private IP and port. They never include a password.
- MiniDesk reads Tailscale status, the local Screen Sharing greeting on `127.0.0.1:5900` and power settings. It does not run a remote server. Quitting stops the wake timer. To revoke access, turn off Screen Sharing and review Tailscale devices separately.
- Run `./test.command` from a macOS desktop session. Tests cover device selection, display identification, sleep settings, tunnel status, URL encoding, QR decoding and both translations. They use simulated inputs. Hardware and off-network tests are separate.
- The main app is in [Sources](Sources). [Sidecar.m](Sources/Sidecar.m) isolates the private framework in a helper process. The language files live in [Resources](Resources). When reporting issues, include macOS and iPadOS versions and remove device identifiers, account names, addresses and QR codes.

## License

[MIT](LICENSE) © 2026 Jemmy-Chen18. MiniDesk is an independent project. Apple, Tailscale and Screens are separate products with their own terms.
