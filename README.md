# iD24 Bridge

[简体中文](README.zh-CN.md) · [MIT](LICENSE)

Use a microphone plugged into an Audient iD24 with Mac apps that expect a stereo input. Pick analogue input 1 or 2 in the menu bar. The bridge copies it to both channels of **Steam Streaming Microphone** at 48 kHz, leaving your interface outputs alone.

<p align="center"><img src="docs/panel.png" width="344" alt="iD24 Bridge panel showing input 2, a live peak meter and the virtual microphone destination. The controls are in Chinese."></p>

The panel is in Simplified Chinese. The image uses a simulated level.

## What you need

- macOS 14 or later and Xcode command line tools. The hardware path was tested on macOS 27.2 with Xcode 27.2.
- One Audient iD24 exposing 12 interleaved float input channels at **48 kHz**.
- The **Steam Streaming Microphone** virtual audio device already installed and available to Core Audio. Check Audio MIDI Setup first. The driver is distributed separately by Valve. This repository does not include it.

The bridge targets this specific pair of devices. Other interfaces and virtual drivers are not supported in this version.

## Build and run

```sh
git clone https://github.com/djfireny-netizen/id24-bridge.git
cd id24-bridge
./build.sh
open "build/iD24 Bridge.app"
```

The script builds and ad hoc signs a local app with Apple frameworks. There is no package manager step. To keep it, quit the app and copy it to your Applications folder. A new build may prompt for microphone permission again.

1. Click the microphone icon in the menu bar. Its number identifies the selected input. Choose **1 号口** or **2 号口** to match the physical socket. The first launch defaults to input 2.
2. Turn on the switch and allow microphone access. Speak and check the **实时电平** meter. Select the system default input or Steam Streaming Microphone in your voice app.
3. Close the panel to keep audio flowing. Right-click the menu bar icon to toggle routing. Click **停止并退出** to stop and quit.

## What changes on your Mac

While routing, the bridge selects Steam Streaming Microphone as the system default input and sets it to 48 kHz. **Other apps using that input can hear the microphone too.** The bridge itself does not record audio to disk or send it over the network. It remembers the channel and always launches with routing off.

Stopping normally restores the input and virtual device rate if the bridge changed them and they have not since been changed manually. If Steam was already the default input, it stays selected. The bridge does not change the iD24 sample rate or system output. After a forced quit, check Sound settings and Audio MIDI Setup.

## Troubleshooting

- **No signal** — Check the selected socket, microphone gain and system microphone permission for iD24 Bridge. The front instrument jack overrides rear input 1 on this interface.
- **Routing stopped** — Check the USB connection, device selection and 48 kHz setting. Manually start routing again after sleep, a device change or an interrupted stream.
- **Only the virtual mic is silent** — Check that the microphone driver is present, that the bridge is on and that the destination app has its own permission. Keep system output on your speakers, headphones or iD24.

## Development

Run `./test.sh` on a Mac in a graphical login session. It checks channel isolation, dual-mono output, buffer wrap, underflow and recovery, then renders panel previews and tests device selection and rollback with a simulated audio system. It does not open a microphone.

`Tests/Hardware.m` is a separate opt-in smoke test. It opens input 2 and can change the default input temporarily. Quit other bridge instances before deliberately running it.

Independent project. Audient and Valve are not affiliated with this project. The [MIT license](LICENSE) covers the code in this repository. Third-party drivers retain their own licenses.
