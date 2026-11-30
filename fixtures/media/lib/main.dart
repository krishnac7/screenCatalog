import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:latlong2/latlong.dart';
import 'package:lottie/lottie.dart' show Lottie;

void main() => runApp(const MaterialApp(home: MediaScreen()));

class CameraPosition {
  const CameraPosition({required this.target, required this.zoom});
  final LatLng target;
  final double zoom;
}

class MapMarker {
  const MapMarker(this.position);
  final LatLng position;
}

// Deliberately mirrors plugin shape, without claiming a native Google map.
class GoogleMap extends StatelessWidget {
  const GoogleMap(
      {super.key, required this.initialCameraPosition, required this.markers});
  final CameraPosition initialCameraPosition;
  final Set<MapMarker> markers;
  @override
  Widget build(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.iOS
          ? const UiKitView(viewType: 'plugins.flutter.io/google_maps')
          : const AndroidView(viewType: 'plugins.flutter.io/google_maps');
}

class MediaScreen extends StatelessWidget {
  const MediaScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Stack(children: [
          Positioned(
              left: 20,
              top: 20,
              width: 160,
              height: 100,
              child: Image.network('https://media.example/landscape.png',
                  fit: BoxFit.cover)),
          Positioned(
              left: 220,
              top: 20,
              width: 160,
              height: 100,
              child: CachedNetworkImage(
                  imageUrl: 'https://media.example/cached.png',
                  fit: BoxFit.cover)),
          Positioned(
              left: 20,
              top: 140,
              width: 160,
              height: 80,
              child: SvgPicture.asset('assets/sample.svg', fit: BoxFit.fill)),
          Positioned(
              left: 220,
              top: 140,
              width: 160,
              height: 80,
              child: SvgPicture.network('https://media.example/shape.svg',
                  fit: BoxFit.fill)),
          Positioned(
              left: 20,
              top: 240,
              width: 160,
              height: 160,
              child: FlutterMap(
                  options: const MapOptions(
                      initialCenter: LatLng(0, 0), initialZoom: 3),
                  children: [
                    TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png'),
                    const MarkerLayer(markers: [
                      Marker(
                          point: LatLng(0, 0),
                          width: 30,
                          height: 30,
                          child: Icon(Icons.location_on, color: Colors.red))
                    ]),
                  ])),
          const Positioned(
              left: 220,
              top: 240,
              width: 160,
              height: 160,
              child: GoogleMap(
                  initialCameraPosition:
                      CameraPosition(target: LatLng(0, 0), zoom: 14),
                  markers: {
                    MapMarker(LatLng(0, 0)),
                    MapMarker(LatLng(0, .002))
                  })),
          const Positioned(
              left: 20,
              top: 420,
              width: 80,
              height: 80,
              child: CircleAvatar(
                  backgroundImage:
                      NetworkImage('https://media.example/avatar/7'))),
          Positioned(
              left: 110,
              top: 420,
              width: 80,
              height: 80,
              child: Lottie.asset('assets/pulse.json')),
          Positioned(
              left: 220,
              top: 420,
              width: 160,
              height: 80,
              child: Stack(children: [
                Row(
                    children: List.generate(
                        16,
                        (i) => Expanded(
                            child: ColoredBox(
                                color: i.isEven ? Colors.black : Colors.white,
                                child: const SizedBox.expand())))),
                Positioned(
                    left: 0,
                    top: 0,
                    width: 80,
                    height: 80,
                    child: ClipRect(
                        child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                            child: const SizedBox.expand()))),
              ])),
          const Positioned(
              left: 20,
              top: 530,
              child: Text('Media fixture',
                  style: TextStyle(fontFamily: 'CatalogText', fontSize: 24))),
          const Positioned(
              left: 220,
              top: 530,
              child:
                  Icon(IconData(0xe88a, fontFamily: 'CatalogIcons'), size: 32)),
        ]),
      );
}
