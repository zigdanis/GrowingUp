# Photo grid benchmark

Measures how smoothly the photo picker grid opens and scrolls on a large library. The simulator reports no hitch
metrics, so a small probe loaded into the app logs every frame and `analyze.py` turns the frames into hitch time.

The benchmark uses the simulator's own people and photo library: it starts a new person only to reach the grid and
cancels it at the end. Fill the library first, for example with 5,000 generated JPEGs through `xcrun simctl addmedia`,
grant photo access, and put the library back afterwards (the `simulator-queue` skill covers shared devices).

```sh
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun clang -arch arm64 -isysroot "$SDK" -mios-simulator-version-min=18.0 -dynamiclib -fobjc-arc \
  -framework Foundation -framework QuartzCore scripts/photo-grid-benchmark/frame-probe.m -o "$OUT/probe.dylib"
xcodebuild build-for-testing -project GrowingUp.xcodeproj -scheme GrowingUpUI -destination "id=$DEVICE" \
  -derivedDataPath "$OUT/build"
mkdir -p "$OUT/A-1"
TEST_RUNNER_GROWINGUP_PHOTO_BENCHMARK=1 TEST_RUNNER_GU_PROBE="$OUT/probe.dylib" TEST_RUNNER_GU_OUT="$OUT/A-1" \
  xcodebuild test-without-building -xctestrun "$OUT"/build/Build/Products/GrowingUpUI_*.xctestrun \
  -destination "id=$DEVICE" -only-testing:GrowingUpUITests/PhotoGridScrollBenchmarkTests
scripts/photo-grid-benchmark/analyze.py "$OUT"/A-*
```

Name each run directory `<variant>-<run>`, run variants in turns rather than in blocks, and check the screenshots in
the result bundle to confirm the grid showed the library and moved between flings. A busy Mac inflates every number,
so compare only runs taken while its load stayed low.
