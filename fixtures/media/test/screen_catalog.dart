import 'package:flutter/material.dart';
import 'package:catalog_media_fixture/main.dart';
import 'package:screen_catalog/screen_catalog.dart';

void main() => runScreenCatalog(ScreenCatalog(
      screens: [Screen.widget('media', (context) => const MediaScreen())],
      devices: const [
        Device('phone',
            width: 400,
            height: 600,
            pixelRatio: 1,
            platform: TargetPlatform.android)
      ],
    ));
