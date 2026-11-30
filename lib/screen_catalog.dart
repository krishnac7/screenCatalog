/// Render every screen of a Flutter app to PNG inside `flutter test`.
///
/// Write a catalog (or let `dart run screen_catalog` scaffold one), then call
/// [runScreenCatalog] from its `main()`.
library;

export 'src/config.dart' show RunConfig, kConfigEnv, kToolVersion;
export 'src/model.dart'
    show
        Device,
        FrameSpec,
        Screen,
        ScreenAction,
        ScreenCatalog,
        ScreenState,
        ScreenWrapper;
export 'src/render.dart' show FrameResult;
export 'src/runner.dart'
    show FramePlan, buildManifest, planFrames, runScreenCatalog;
export 'src/stores.dart' show StoreTarget;
export 'src/gallery.dart' show buildGallery;
export 'src/inspect.dart'
    show
        BaselineInspectStatus,
        attachBaselineSnapshots,
        baselineInspectStatus,
        galleryPrivacyLeak,
        inspectRecords,
        inspectRecordsJson,
        inspectVariantKey,
        parseFramebufferSize;

export 'src/media/media.dart'
    show CatalogMedia, ImageFixture, PlatformViewStandIn, PlatformViewInfo;
export 'src/steps.dart' show Target, Step, ScreenRequest, ScreenSet;
