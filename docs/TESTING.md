# Device test notes

## Camera Torch 0.1.0, 2026-12-28

The standalone app built with Xcode 27.0 SDK and an SDK 27.1 load-command
stamp. Its final one-button UI installed and launched on iPhone18,2/24B156
and iPhone19,4/24B91034.

After a fresh reboot, XCUITest selected **None** in iOS Camera Control
settings, tapped **Activate Camera Torch**, and sent two Camera Control
events unlocked and two locked on iPhone18,2/24B156. The alert confirmed
activation. SpringBoard logged native flashlight ON, OFF, ON, OFF at
02:22:03, 02:22:09, 02:22:19 and 02:22:26. XCTest passed in 84.606 seconds.
Camera, Shortcuts and TorchTap remained not running. The light ended off.

On iPhone19,4/24B91034, the Duo's USB connection returned after the reboot
delay. The final Camera Torch build was installed. Two XCUITest runner starts
timed out while enabling automation, before reaching the app or Terminus.
After Camera Torch was brought to the foreground, the runner started and
the one-shot activation succeeded. The same test sent two unlocked and two
locked Camera Control events. SpringBoard logged native flashlight ON, OFF,
ON, OFF at 02:35:58, 02:36:04, 02:36:14 and 02:36:21. XCTest passed in
128.003 seconds. The light ended off and the device remained connected.
XCTest also reported Camera, Shortcuts and TorchTap not running after the
unlocked presses.

The iPhone17 Pro Max test used the XCUITest source in the local TorchTap test
harness, `DirectFlashlightUITests.testEActivateCameraTorch`. A candidate new
build should repeat that test only after a fresh reboot, keeping the one-shot
attempt marker and recovery rules intact.

After the source-name cleanup, the Release build passed and the rebuilt app
installed on both phones. It launched on the 17 Pro Max. On the Duo, iOS
accepted the install but refused a foreground launch because the screen was
locked. No new Terminus activation was attempted; the end-to-end results
above apply to the preceding build with the same RemoteCall sequence.
