import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';

/// Shows the app inside a realistic Android phone on wide web windows
/// (desktop and tablet browsers), like a device preview.
///
/// Nothing inside the app changes: [child] is the whole app (router,
/// dialogs, sheets and snackbars included). It is laid out at a fixed
/// Pixel-sized screen (412 × 915 logical pixels), exactly as on a phone, and
/// the finished phone is then scaled down as a whole to fit the window, so
/// the UI is never stretched, cropped or re-flowed.
///
/// On the Android app itself, and in browser windows narrower than
/// [minWindowWidth] (a phone's own browser), the app fills the screen as
/// before: the device is already a phone.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child, this.enabled});

  final Widget child;

  /// Defaults to web builds only ([debugForceEnabled] for tests).
  final bool? enabled;

  /// Tests set this to see the frame outside a browser.
  @visibleForTesting
  static bool? debugForceEnabled;

  /// Narrower windows show the app full-screen.
  static const minWindowWidth = 600.0;

  /// The phone's screen in logical pixels (a modern Pixel).
  static const screenSize = Size(412, 915);

  static const _bezel = 11.0;
  static const _bodyRadius = 52.0;
  static const _screenRadius = _bodyRadius - _bezel;

  /// Room the side buttons stick out by.
  static const _buttonDepth = 3.0;

  static const bodySize = Size(412 + 2 * _bezel, 915 + 2 * _bezel);

  /// Space the system bars take on the phone; the app's SafeAreas keep
  /// content clear of the camera and the gesture bar, as on a device.
  static const _statusBar = 36.0;
  static const _navBar = 20.0;

  @override
  Widget build(BuildContext context) {
    if (!(enabled ?? debugForceEnabled ?? kIsWeb)) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < minWindowWidth) return child;
        return DecoratedBox(
          key: const Key('phone-frame'),
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.1,
              colors: [Color(0xFF2A303B), Color(0xFF12151B)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: _device(context)),
            ),
          ),
        );
      },
    );
  }

  Widget _device(BuildContext context) {
    final outer = MediaQuery.of(context);
    final screen = outer.copyWith(
      size: screenSize,
      padding: const EdgeInsets.only(top: _statusBar, bottom: _navBar),
      viewPadding: const EdgeInsets.only(top: _statusBar, bottom: _navBar),
      viewInsets: EdgeInsets.zero,
      systemGestureInsets: EdgeInsets.zero,
    );

    return SizedBox(
      width: bodySize.width + 2 * _buttonDepth,
      height: bodySize.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Side buttons (right edge): power, then the volume rocker.
          _sideButton(top: 196, height: 64),
          _sideButton(top: 292, height: 118),
          // Body: graphite with a thin metal rim and a soft shadow.
          Positioned(
            left: _buttonDepth,
            top: 0,
            width: bodySize.width,
            height: bodySize.height,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_bodyRadius),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF3A3D43),
                    Color(0xFF16181C),
                    Color(0xFF2B2E33),
                  ],
                ),
                border: Border.all(color: const Color(0xFF4A4E55), width: 1.2),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x80000000),
                    blurRadius: 60,
                    spreadRadius: 4,
                    offset: Offset(0, 30),
                  ),
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              // Rim (1.2) + this + glass edge (1.2) = the bezel.
              padding: const EdgeInsets.all(_bezel - 2.4),
              child: Container(
                // The black glass edge between the body and the display.
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(_screenRadius + 1.2),
                ),
                padding: const EdgeInsets.all(1.2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_screenRadius),
                  child: SizedBox.fromSize(
                    size: screenSize,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: MediaQuery(
                            key: const Key('phone-screen'),
                            data: screen,
                            child: child,
                          ),
                        ),
                        // Punch-hole camera, top centre.
                        const Positioned(
                          top: 11,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(child: Center(child: _Camera())),
                        ),
                        // Android gesture bar.
                        Positioned(
                          bottom: 7,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                width: 110,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: const Color(0x66808080),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideButton({required double top, required double height}) =>
      Positioned(
        right: 0,
        top: top,
        width: _buttonDepth + 4,
        height: height,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            gradient: const LinearGradient(
              colors: [Color(0xFF6B7078), Color(0xFF3C4046)],
            ),
          ),
        ),
      );
}

class _Camera extends StatelessWidget {
  const _Camera();

  @override
  Widget build(BuildContext context) => Container(
    width: 13,
    height: 13,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF050608),
      border: Border.all(color: const Color(0xFF1E2126), width: 1.5),
    ),
    alignment: Alignment.center,
    child: Container(
      width: 4,
      height: 4,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFF1B2640),
      ),
    ),
  );
}
