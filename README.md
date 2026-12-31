# Camera Torch

> [!CAUTION]
> **Camera Torch is discontinued. Please don't activate version 0.1.0 anymore:** it can freeze the iPhone, which then restarts by itself.
>
> The successor is **[CameraClick](https://github.com/elixss/CameraClick)**. It gives one, two and three clicks of Camera Control their own action, the flashlight included, and fixes the cause of that freeze.

Camera Torch gives the iPhone's **Camera Control** button one job: toggle the
native flashlight. It is a standalone, open-source iOS app with one activation
button. A double click can optionally open an app. The link lives in
SpringBoard memory and disappears after a restart; activate again each boot.

## Compatibility

| Device | iOS build | Status |
| --- | --- | --- |
| iPhone 17 Pro Max (`iPhone18,2`) | `24B156` | Camera Torch activation and two unlocked plus two locked presses tested |
| iPhone Duo (`iPhone19,4`) | `24B91034` | Camera Torch activation and two unlocked plus two locked presses tested |

All other device/build combinations fail closed before Terminus starts. The
published offsets are **not** portable by model name, chip family, or iOS
version alone. See [Porting to another build](docs/PORTING.md) and
[device test notes](docs/TESTING.md).

## Use

1. Choose a behavior in Camera Torch, then tap **Open Settings** and
   set **Camera → Camera Control** to match. iOS 27.2 does not let ordinary
   apps link to that page directly:

   | Behavior | Launch Camera | Click |
   | --- | --- | --- |
   | Flashlight only | None | Single Click |
   | Flashlight + app | the app to open on a double click | Double Click |

   iOS counts the clicks and opens the app itself. This can be changed at any
   time without activating again. With **Flashlight + app**, the flashlight
   waits 0.45 s for a second click; a double click leaves it unchanged. With
   **Single Click** it switches at once.
2. Open **Camera Torch** and tap **Activate Camera Torch**. Keep the app in the
   foreground until the result appears; this can take a few minutes.
3. Press Camera Control to switch the flashlight on or off, including on the
   Lock Screen. Repeat activation after a restart.

Terminus permits one SpringBoard RemoteCall attempt per boot. If another tool
already made such a call this boot, restart before activating Camera Torch.
An attempted run also needs a restart before retrying.
No system file or persistent SpringBoard setting is patched by this app.

## Build

Requirements: macOS, Xcode with iOS SDK 27.0 or later, and XcodeGen.

```sh
./scripts/build-ipa.sh
```

The build first runs `scripts/check-admission.py` to guard the two-build
activation allowlist.

The script makes `CameraTorch.ipa`, ad-hoc signed. Re-sign it with your own
certificate and provisioning profile before installing it on a device. For the
iPhone Duo, the script stamps the executable's SDK build version to 27.1 so
the app uses the complete display. The source and project do not contain a
personal certificate, provisioning profile, or device-specific secret.

## Sources and provenance

Camera Torch contains its build dependencies; cloning another project is not
required. Its direct upstream code base is
[Terminus](https://github.com/Revealer-team/Terminus), pinned to this
[base commit](https://github.com/Revealer-team/Terminus/commit/0d8a8480d589a60210fd8b4d599d2b688916bd49).
The exact Camera Torch ports and observer are included in this repository.
Terminus bundles the MIT libraries `libgrabkernel2` and `partial`; their
license files remain under `Vendor/terminus/third_party`.

See [third-party notices](THIRD_PARTY_NOTICES.md) for attribution and license
details.

## Source map

| File | Role |
| --- | --- |
| `Sources/App/CameraTorchView.swift` | One-button UI and boot status |
| `Sources/Access/camera_torch_bridge.m` | Boot marker, foreground guard, KRW, worker lifetime and cleanup |
| `Vendor/terminus/krw/target_profile.m` | Exact kernel exploit profiles in the vendored Terminus engine |
| `Vendor/terminus/remote/offsets_24a94425.h` | Exact SpringBoard RemoteCall layouts and device/build gate |
| `Vendor/terminus/remote/camera_flashlight.inc` | Runtime lookup, click timing and native flashlight observer |
| `tests/run-chain-probe.sh` | Mac test of that observer with local calls |

The app's bridge omits unneeded sandbox-token issuance. The tested one-shot
RemoteCall sequence and cleanup are included here. See
[third-party notices](THIRD_PARTY_NOTICES.md).

## Agent prompt: port Camera Torch to one new device/build

Copy and give this prompt to a coding agent, together with the target
device's machine identifier, exact iOS build, and legally obtained matching
kernelcache and dyld shared cache. Do not share personal signing material.

> You are porting the GPL-3.0 Camera Torch repository to **`<hw.machine>` /
> `<kern.osversion>`**. Work only on that exact combination. First read
> `README.md`, `docs/PORTING.md`, `Vendor/terminus/krw/target_profile.m`,
> `Vendor/terminus/remote/offsets_24a94425.h`,
> `Vendor/terminus/remote/camera_flashlight.inc`, and
> `Sources/Access/camera_torch_bridge.m`.
>
> Derive kernel and RemoteCall offsets from the matching binaries. Record the
> binary UUIDs, addresses, instruction or structure evidence, and provenance
> for every proposed value. Never copy offsets from a neighboring device or
> build based on similarity. Distinguish dynamic Objective-C name lookups from
> static kernel and RemoteCall layouts.
>
> Keep candidate offsets in a separate research report or disposable branch.
> Do not add a new device to Camera Torch's main source or admission gate
> until that exact device/build can run the complete test. Before any write,
> use read-only checks for target identity, candidate offsets, object types,
> PAC assumptions and expected instruction bytes. Preserve the one-attempt-
> per-boot marker, foreground requirement, worker quiescence, cleanup and
> reboot recovery. Do not write persistent system files or make an
> unverified call into SpringBoard.
>
> In the disposable branch, build the IPA and provide an evidence table for
> each offset. A fresh-boot device test must confirm one activation, two
> unlocked Camera Control presses, two locked presses, native flashlight
> ON/OFF logs and no Camera or Shortcuts launch. Only then propose a patch
> adding the exact profile and admission gate to main. If a device or proof is
> missing, submit the research report only; leave main source unchanged.

## License

GPL-3.0-only. See [LICENSE](LICENSE). Contributions that add verified device
profiles are welcome; include binary provenance and test evidence without
committing proprietary firmware or private signing material.
