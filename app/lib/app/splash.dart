import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// The splash screen: what you see while Garden Guide starts.
//
// It appears in three places. All three look the same, so you never see a jump:
//  1. The phone's own launch screen, a still picture shown while the app loads.
//     iOS: ios/Runner/Base.lproj/LaunchScreen.storyboard.
//     Android: res/drawable/launch_background.xml, and res/values-v31/styles.xml
//     on Android 12 and newer.
//  2. SplashOverlay (below). Once the app has loaded, it plays a short intro on
//     top of the app, then fades away.
//  3. The splash page (SplashScreen in features/auth). It's shown when signing
//     in takes a while or fails.
// In all three, the leaf picture is a 168 × 168 square in the exact middle of
// the screen.
// A little native code keeps the hand-over from 1 to 2 invisible:
// android/.../MainActivity.kt and ios/Runner/GardenGuideViewController.swift.

/// The green behind the leaf: the app's leaf green. The launch screens use it
/// too (LaunchScreen.storyboard on iOS, values/colors.xml on Android).
///
/// It's the same in dark mode. The iOS launch screen uses one fixed colour
/// (LaunchScreen.storyboard says why), so a darker green at night would jump
/// at the hand-over.
const splashGreen = Color(0xFF2E7D32);

/// The white leaf. It was drawn by the same code as the app icon, in 1x, 2x
/// and 3x sizes. The sparkle next to it is drawn in code, so it can twinkle.
const splashLeaf = AssetImage('assets/splash/leaf.png');

/// The width and height of the leaf picture, in logical pixels.
const _leafSize = 168.0;

/// Gets the splash ready before the app draws its first frame.
/// Call it in main(), before runApp().
///
/// - It makes the status bar icons white, to suit the green. (The splash
///   sets them too, but that only takes effect after its first frame.)
/// - It loads [splashLeaf]. Pictures normally load in the background and pop
///   in a moment after the screen appears. But the splash's first frame has to
///   look exactly like the phone's launch screen, so the leaf must be ready.
///
/// This never fails: if the picture can't be loaded, the splash shows without it.
Future<void> prepareSplash() {
  SystemChrome.setSystemUIOverlayStyle(_whiteStatusBarIcons);

  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  final stream = splashLeaf.resolve(
    // The same pixel ratio the screen will use, so the same size gets loaded.
    ImageConfiguration(devicePixelRatio: view?.devicePixelRatio ?? 1),
  );
  final loaded = Completer<void>();
  void finish() {
    if (!loaded.isCompleted) loaded.complete();
  }

  final listener = ImageStreamListener((image, _) {
    image.dispose(); // our copy; the picture itself stays cached
    finish();
  }, onError: (_, _) => finish());
  stream.addListener(listener);
  return loaded.future.whenComplete(() => stream.removeListener(listener));
}

/// Plays the splash intro on top of the app as it starts, then fades away.
///
/// It's added in MaterialApp's `builder`, so it covers every screen. While it
/// plays, the app gets ready underneath: it checks the saved sign-in and opens
/// the first screen. Then the splash fades out and the app shows through.
/// If signing in is still going on, the screen underneath is the splash page,
/// which looks the same, plus a spinner.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.child});

  /// The app.
  final Widget child;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay>
    with SingleTickerProviderStateMixin {
  // One clock runs the whole splash. It counts from 0 to 1 in 1.7 seconds:
  //   0.00 – 0.55  the intro plays
  //   0.55 – 0.80  everything stays still, so you can read the name
  //   0.80 – 1.00  the splash fades away
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
    // When Reduce Motion is on, Flutter normally speeds animations up 20
    // times, so the splash would only flash by. Keep the full length: with
    // Reduce Motion, SplashLayout fades things in without moving them.
    animationBehavior: AnimationBehavior.preserve,
  );
  late final Animation<double> _intro = _clock.drive(
    CurveTween(curve: const Interval(0, 0.55)),
  );
  late final Animation<double> _opacity = _clock.drive(
    Tween<double>(
      begin: 1,
      end: 0,
    ).chain(CurveTween(curve: const Interval(0.8, 1, curve: Curves.easeIn))),
  );
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _clock.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _finished = true);
      }
    });
    _clock.forward();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Status bar icons for screens without a top bar, like sign-in: dark on
      // a light screen, white on a dark one. Without this, the splash's white
      // icons would stay on after the splash is gone.
      value: darkTheme ? _whiteStatusBarIcons : _darkStatusBarIcons,
      // The app stays the first child the whole time, even after the splash
      // is removed, so it never gets rebuilt from scratch.
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (!_finished)
            // Screen readers read the splash, not the app hidden underneath.
            BlockSemantics(
              child: FadeTransition(
                opacity: _opacity,
                child: SplashLayout(intro: _intro),
              ),
            ),
        ],
      ),
    );
  }
}

/// What the splash looks like: the leaf in the middle of a green screen, with
/// the app's name and tagline underneath.
///
/// [intro] plays the opening animation. At 0 it looks exactly like the phone's
/// launch screen; at 1 everything is in place. The splash page leaves it at 1.
/// [status] is shown near the bottom: a spinner, or an error with a button.
class SplashLayout extends StatelessWidget {
  const SplashLayout({
    super.key,
    this.intro = kAlwaysCompleteAnimation,
    this.status,
  });

  final Animation<double> intro;
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    // With Reduce Motion (iOS) or Remove animations (Android) turned on,
    // things still fade in, but nothing moves.
    final move = !MediaQuery.disableAnimationsOf(context);
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    // When each part plays, as a slice of the intro (0 → 1).
    Animation<double> part(
      double start,
      double end, [
      Curve curve = Curves.linear,
    ]) => intro.drive(CurveTween(curve: Interval(start, end, curve: curve)));
    final glow = part(0, 0.6, Curves.easeOut);
    final sway = part(0, 0.75);
    final twinkle = part(0.05, 0.6);
    final name = part(0.25, 0.8, Curves.easeOutCubic);
    final tagline = part(0.45, 1, Curves.easeOutCubic);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _whiteStatusBarIcons,
      child: Material(
        color: splashGreen,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(opacity: glow, child: const _Glow()),
            Column(
              children: [
                // The same amount of space above and below the leaf keeps it in
                // the exact middle of the screen, like on the launch screen.
                const Spacer(),
                SizedBox.square(
                  dimension: _leafSize,
                  child: Stack(
                    children: [
                      _SwayingLeaf(sway: sway, move: move),
                      CustomPaint(
                        size: const Size.square(_leafSize),
                        painter: _SparklePainter(move ? twinkle : null),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, space) => SingleChildScrollView(
                      child: ConstrainedBox(
                        // At least as tall as the space, so the status can sit
                        // at the bottom. Scrolls if it doesn't fit (huge text).
                        constraints: BoxConstraints(minHeight: space.maxHeight),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            0,
                            24,
                            24 + bottomInset,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                children: [
                                  _RiseIn(
                                    animation: name,
                                    move: move,
                                    child: Text(
                                      'Garden Guide',
                                      textAlign: TextAlign.center,
                                      style: textTheme.headlineLarge?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _RiseIn(
                                    animation: tagline,
                                    move: move,
                                    child: Text(
                                      'Grow happy plants, one photo at a time',
                                      textAlign: TextAlign.center,
                                      style: textTheme.bodyLarge?.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (status != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 24),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 420,
                                    ),
                                    child: status,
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
          ],
        ),
      ),
    );
  }
}

/// The leaf picture, swaying a little like a leaf in a breeze: about 3° one
/// way, a little way back, then still. It turns around its stem.
class _SwayingLeaf extends StatelessWidget {
  const _SwayingLeaf({required this.sway, required this.move});

  final Animation<double> sway;
  final bool move;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sway,
      builder: (context, leaf) {
        final t = sway.value;
        // A swing that gets smaller as t goes from 0 to 1, and is 0 at both ends.
        final angle = -0.055 * math.sin(2 * math.pi * t) * (1 - t);
        return Transform.rotate(
          angle: move ? angle : 0,
          // The stem: a quarter of the way in from the left, three quarters down.
          alignment: const Alignment(-0.48, 0.5),
          child: leaf,
        );
      },
      child: const Image(
        image: splashLeaf,
        width: _leafSize,
        height: _leafSize,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// The four-point sparkle at the leaf's tip. It's the same shape and in the
/// same place as in the app icon. While [twinkle] runs from 0 to 1, it grows,
/// shrinks back and makes a quarter turn (which ends looking the same as at the
/// start). With no [twinkle], it stays still.
class _SparklePainter extends CustomPainter {
  _SparklePainter(this.twinkle) : super(repaint: twinkle);

  final Animation<double>? twinkle;

  @override
  void paint(Canvas canvas, Size size) {
    // Same numbers as the app icon: the centre is 79.5% across and 20% down,
    // and each point reaches 6.4% of the square from the centre.
    final center = Offset(size.width * 0.795, size.height * 0.20);
    final reach = size.width * 0.064;
    final waist = reach * 0.24; // how thin the star is between its points

    final t = twinkle?.value ?? 0;
    final grow = 1 + 0.45 * math.sin(math.pi * t); // 1 → 1.45 → 1
    final turn = math.pi / 2 * Curves.easeInOut.transform(t);

    // Each side of the star is a curve from one point to the next, pulled
    // in towards the middle.
    final star = Path()
      ..moveTo(0, -reach)
      ..quadraticBezierTo(waist, -waist, reach, 0)
      ..quadraticBezierTo(waist, waist, 0, reach)
      ..quadraticBezierTo(-waist, waist, -reach, 0)
      ..quadraticBezierTo(-waist, -waist, 0, -reach)
      ..close();

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn)
      ..scale(grow)
      ..drawPath(star, Paint()..color = Colors.white)
      ..restore();
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) =>
      oldDelegate.twinkle != twinkle;
}

/// A soft circle of lighter green behind the leaf (the light green from the
/// app icon).
class _Glow extends StatelessWidget {
  const _Glow();

  @override
  Widget build(BuildContext context) {
    const iconLightGreen = Color(0xFF66C36C);
    return Center(
      child: SizedBox.square(
        dimension: 340,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: [
                iconLightGreen.withValues(alpha: 0.5),
                iconLightGreen.withValues(alpha: 0.18),
                iconLightGreen.withValues(alpha: 0),
              ],
              stops: const [0, 0.5, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades [child] in as [animation] goes from 0 to 1. It also rises 16 pixels
/// into place, unless [move] is false.
class _RiseIn extends StatelessWidget {
  const _RiseIn({
    required this.animation,
    required this.move,
    required this.child,
  });

  final Animation<double> animation;
  final bool move;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      // Screen readers can read the words even before they've faded in.
      alwaysIncludeSemantics: true,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, move ? 16 * (1 - animation.value) : 0),
          child: child,
        ),
        child: child,
      ),
    );
  }
}

// Status bar styles. Only the status bar is changed; the navigation bar at the
// bottom of Android phones is left alone.
// The bar itself is see-through, so the screen shows behind it. Android 15 and
// newer always do that; older versions would put a dark band over the green.
const _whiteStatusBarIcons = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light, // Android: white icons
  statusBarBrightness: Brightness.dark, // iOS: "the bar is on something dark"
);
const _darkStatusBarIcons = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);
