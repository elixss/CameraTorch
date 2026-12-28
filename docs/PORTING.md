# Porting to another device/build

Camera Torch enables only exact `hw.machine` and `kern.osversion` pairs that
passed a complete Camera Control test on hardware. A Terminus profile or a
working SpringBoard RemoteCall alone is not enough. There are four layers to
validate for each new target:

1. **ANE/KRW profile** — `Vendor/terminus/krw/target_profile.m` and its
   KASLR/patchfinder dependencies. Record the exact kernelcache identity and
   structural evidence.
2. **SpringBoard RemoteCall** —
   `Vendor/terminus/remote/offsets_24a94425.h` and `duo_milestone.m`. Validate
   PAC, exception, thread and return-path assumptions against the exact
   build before admitting a call.
3. **Flashlight receiver** —
   `Vendor/terminus/remote/camera_flashlight.inc` resolves classes, selectors
   and ivars inside SpringBoard. Confirm the notification and native manager
   semantics in the matching SpringBoard binary.
4. **App admission** — `Sources/Access/camera_torch_bridge.m` admits only the
   two tested machine/build pairs and spends a boot-scoped attempt marker
   before starting KRW. Update the gate only after the other layers and the
   device test pass.

## Evidence expected in a contribution

- Exact machine identifier, OS build, kernelcache and dyld cache UUIDs.
- Offset table with source location, instruction or structure proof, and a
  read-only validation for each value.
- Proof that RemoteCall restores temporary state, drains its worker and
  handles a failed or quarantined run without another attempt this boot.
- Hardware proof that one Camera Control down event produces one native
  flashlight toggle, both locked and unlocked, without Camera or Shortcuts.
- Reproducible build commands, logs and a test result on that device/build.

The upstream [Terminus repository](https://github.com/Revealer-team/Terminus)
contains its own device profiles and research. Camera Torch does not import a
profile or widen its allowlist from a PR without the complete test above.
