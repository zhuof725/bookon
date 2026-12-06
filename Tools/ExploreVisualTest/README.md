# Explore visual test

Native iPhone Simulator fixture for the Explore modules. The harness compiles the production atom, shelf, editorial, board, and book model sources plus `BookCoverLocation`; only the artwork loader and detail destination are substituted. It uses synthetic covers and makes no network requests. Run it locally or dispatch the **Explore visual test** workflow.

On a Mac with Xcode, an iOS 17+ iPhone simulator (390 pt or wider), and XcodeGen, run from the repo root after the parallel Explore source files are present:

```sh
cd Tools/ExploreVisualTest
xcodegen generate
xcrun simctl list devices available
# Substitute the UUID of an available iPhone simulator (e.g. iPhone 16).
SIMULATOR_ID='YOUR-SIMULATOR-UUID'
xcodebuild test -project ExploreVisual.xcodeproj -scheme ExploreVisual \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO -resultBundlePath "./Explore-$(date +%s).xcresult"
```

Open the `.xcresult` in Xcode and expand the test attachments. The fixture recreates the editorial composition using `ExploreRail` with production call-site arguments; it does not host or test `ExploreBlocks`, data loading, navigation, or the whole Explore screen. Geometry is measured in points, not inferred from screenshot pixels. At width 390 the bento card should start at x=288, leaving a 102 pt initial peek; the standalone bento panel exposes the remaining artwork. Light and dark screenshots are review evidence, not pixel-golden assertions. Apple SDK execution is not available in the Linux authoring environment.
