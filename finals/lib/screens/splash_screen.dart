import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../store/auth_store.dart';
import 'login_screen.dart';
import '../main.dart';
import '../constants/app_colors.dart';
import 'package:google_fonts/google_fonts.dart';


class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _arcController;
  late AnimationController _rabbitController;
  late AnimationController _textController;
  late AnimationController _fadeOutController;

  late Animation<double> _arcScale;
  late Animation<double> _rabbitSlide;
  late Animation<double> _textFade;
  late Animation<double> _fadeOut;

  @override
  void initState() {
    super.initState();

    // Arc/white bubble scales up
    _arcController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _arcScale = CurvedAnimation(parent: _arcController, curve: Curves.easeOutBack);

    // Rabbit bounces up from bottom
    _rabbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _rabbitSlide = CurvedAnimation(parent: _rabbitController, curve: Curves.easeOutBack);

    // Text fades in
    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _textFade = CurvedAnimation(parent: _textController, curve: Curves.easeIn);

    // Whole screen fades out before navigation
    _fadeOutController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeOut = CurvedAnimation(parent: _fadeOutController, curve: Curves.easeIn);

    _runSequence();
  }

Future<void> _runSequence() async {
    await Future.delayed(const Duration(milliseconds: 200));
    _arcController.forward();
    await Future.delayed(const Duration(milliseconds: 300));
    _rabbitController.forward();
    await Future.delayed(const Duration(milliseconds: 400));
    _textController.forward();
    await Future.delayed(const Duration(milliseconds: 1800));
    await _fadeOutController.forward().orCancel.catchError((_) {});
    debugPrint('mounted: $mounted, isLoggedIn: ${AuthStore.instance.isLoggedIn}');
    if (mounted) {
      if (!AuthStore.instance.isLoggedIn) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (_, __, ___) => const LoginScreen(),
            transitionDuration: Duration.zero,
          ),
        );
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainScaffold()),
          (route) => false,
        );
      }
    }
  }

  @override
  void dispose() {
    _arcController.dispose();
    _rabbitController.dispose();
    _textController.dispose();
    _fadeOutController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return AnimatedBuilder(
      animation: _fadeOutController,
      builder: (context, child) => Opacity(
        opacity: 1.0 - _fadeOut.value,
        child: child,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Stack(
          children: [
            // ── White arc bubble (bottom half) ──────────────
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _arcScale,
                builder: (_, __) => Transform.scale(
                  scale: _arcScale.value,
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: size.height * 0.57,
                    child: CustomPaint(
                      painter: _ArcPainter(heightFactor: 0.0),
                      size: Size(size.width, size.height * 0.55),
                    ),
                  ),
                ),
              ),
            ),

            // ── Nibble text + subtitle ───────────────────────
            Positioned(
            bottom: size.height * 0.52,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _textFade,
              builder: (_, __) => Opacity(
                opacity: _textFade.value,
                child: Column(
                  children: [
                    Text(
                      'Nibble',
                      style: GoogleFonts.poppins(
                        fontSize: 56,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accent,
                        letterSpacing: 1.5,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'A student life management app.',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.icon,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

            // ── Big rabbit (bottom) ──────────────────────────
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _rabbitSlide,
                builder: (_, __) {
                  final slideOffset = (1 - _rabbitSlide.value) * size.height * 0.4;
                  return Transform.translate(
                    offset: Offset(0, slideOffset),
                    child: SizedBox(
                      height: size.height * 0.48,
                      child: Image.asset(
                        'assets/images/main.png',
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── White arch background ──────────────────────────────────────
class _ArcPainter extends CustomPainter {
  final double heightFactor;

  _ArcPainter({this.heightFactor = 0.4});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.lightFill;

    final baseY = size.height * heightFactor;

    final path = Path();

    path.moveTo(0, baseY);

    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * (heightFactor - 0.28),
      size.width,
      baseY,
    );

    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter oldDelegate) {
    return oldDelegate.heightFactor != heightFactor;
  }
}