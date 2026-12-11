import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Concept 3: Cybernetic AI Boot Splash Screen
/// Sci-Fi HUD, laser scanline, animated terminal diagnostic logs, glitch hologram logo reveal.
class SplashScreenCyberneticBoot extends StatefulWidget {
  final VoidCallback onFinished;
  final Duration duration;

  const SplashScreenCyberneticBoot({
    super.key,
    required this.onFinished,
    this.duration = const Duration(milliseconds: 2400),
  });

  @override
  State<SplashScreenCyberneticBoot> createState() => _SplashScreenCyberneticBootState();
}

class _SplashScreenCyberneticBootState extends State<SplashScreenCyberneticBoot>
    with TickerProviderStateMixin {
  late AnimationController _mainController;
  late AnimationController _scanController;

  final List<String> _allLogs = [
    'PROBE: Hardware VideoToolbox H.264/HEVC ... [OK]',
    'AUDIO: Demucs MLX Stem Separator Engine ... [OK]',
    'VISION: Apple Vision OCR Subtitle Neural ... [OK]',
    'SPEECH: Whisper MLX Speech-to-Text ... [OK]',
    'SYNC: Neural Sub-Locked TTS Parity ... [READY]',
  ];

  final List<String> _activeLogs = [];

  @override
  void initState() {
    super.initState();

    _mainController = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _mainController.addListener(() {
      final val = _mainController.value;
      final step = (val * (_allLogs.length + 1)).floor();
      if (step > 0 && step <= _allLogs.length) {
        if (_activeLogs.length < step) {
          setState(() {
            _activeLogs.add(_allLogs[_activeLogs.length]);
          });
        }
      }
    });

    _mainController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onFinished();
      }
    });

    _mainController.forward();
  }

  @override
  void dispose() {
    _mainController.dispose();
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Scaffold(
      backgroundColor: c.bg,
      body: AnimatedBuilder(
        animation: Listenable.merge([_mainController, _scanController]),
        builder: (context, child) {
          final exitVal = (_mainController.value > 0.88)
              ? (1.0 - (_mainController.value - 0.88) / 0.12).clamp(0.0, 1.0)
              : 1.0;

          return Opacity(
            opacity: exitVal,
            child: Stack(
              children: [
                // 1. Cybernetic Grid Mesh & Laser Scanline
                Positioned.fill(
                  child: CustomPaint(
                    painter: _CyberGridPainter(
                      scanProgress: _scanController.value,
                      gridColor: c.success,
                    ),
                  ),
                ),

                // 2. Top HUD Status Bar
                Positioned(
                  top: AppSpace.xl,
                  left: AppSpace.xl,
                  right: AppSpace.xl,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildHudText(c, t, 'SYS_ID: SUB_VID_AI // CORE_V2.6'),
                      _buildHudText(c, t, 'TARGET: DARWIN_ARM64 [METAL_ACCEL]'),
                      _buildHudText(c, t, 'DSP_ENGINE: SYNCED [60_FPS]'),
                    ],
                  ),
                ),

                // 3. Center Content: Holographic Logo & Terminal Logs
                Center(
                  child: Container(
                    width: 540,
                    padding: const EdgeInsets.all(AppSpace.xl),
                    decoration: BoxDecoration(
                      color: c.surface.withOpacity(0.9),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(
                        color: c.success.tint(0.28),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.success.tint(),
                          blurRadius: 30,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Hologram Logo
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 100,
                              height: 100,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: c.accent.withOpacity(0.4),
                                    blurRadius: 32,
                                    spreadRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            Image.asset(
                              'assets/images/logo.png',
                              width: 90,
                              height: 90,
                              fit: BoxFit.contain,
                            ),
                          ],
                        ),

                        const SizedBox(height: AppSpace.lg),

                        Text(
                          'SUB-VIDEO AI // NEURAL WORKSPACE',
                          style: t.mono(
                            size: 16,
                            weight: FontWeight.w600,
                            color: c.success,
                          ).copyWith(letterSpacing: 3.0),
                        ),

                        const SizedBox(height: AppSpace.xl),

                        // Terminal Diagnostic Box
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
                          decoration: BoxDecoration(
                            color: c.inset,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(color: c.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final log in _activeLogs)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                                  child: Row(
                                    children: [
                                      Text(
                                        '⚡ ',
                                        style: t.caption,
                                      ),
                                      Expanded(
                                        child: Text(
                                          log,
                                          style: t.mono(
                                            size: 11,
                                            weight: FontWeight.w600,
                                            color: log.contains('[READY]') ? c.success : c.accentText,
                                          ).copyWith(letterSpacing: 0.5),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (_activeLogs.length < _allLogs.length)
                                Text(
                                  '▶ Running diagnostics ...',
                                  style: t.mono(size: 10, color: c.textMuted),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(height: AppSpace.xl),

                        // Cyberpunk Progress Bar
                        LinearProgressIndicator(
                          value: _mainController.value.clamp(0.0, 1.0),
                          backgroundColor: c.border,
                          color: c.success,
                          minHeight: 3,
                        ),
                      ],
                    ),
                  ),
                ),

                // 4. Bottom Corner Tech Accents
                Positioned(
                  bottom: AppSpace.lg,
                  left: AppSpace.xl,
                  child: _buildHudText(c, t, 'SYS_MEMORY: DUAL_BUFFER // OK'),
                ),
                Positioned(
                  bottom: AppSpace.lg,
                  right: AppSpace.xl,
                  child: _buildHudText(c, t, 'ALL AI SUBSYSTEMS ARMED'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHudText(AppThemeColors c, AppText t, String text) {
    return Text(
      text,
      style: t.mono(
        size: 10,
        weight: FontWeight.w600,
        color: c.success.withOpacity(0.5),
      ).copyWith(letterSpacing: 1.2),
    );
  }
}

/// Custom Painter for Cyber Grid & Laser Scanline
class _CyberGridPainter extends CustomPainter {
  final double scanProgress;
  final Color gridColor;

  _CyberGridPainter({required this.scanProgress, required this.gridColor});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withOpacity(0.03)
      ..strokeWidth = 1.0;

    const step = 40.0;

    // Vertical Lines
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // Horizontal Lines
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Laser Horizontal Scanline
    final scanY = scanProgress * size.height;
    final scanPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          gridColor.withOpacity(0.35),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, scanY - 1, size.width, 2))
      ..strokeWidth = 2.0;

    canvas.drawLine(Offset(0, scanY), Offset(size.width, scanY), scanPaint);
  }

  @override
  bool shouldRepaint(covariant _CyberGridPainter oldDelegate) =>
      oldDelegate.scanProgress != scanProgress;
}
